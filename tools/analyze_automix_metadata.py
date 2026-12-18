"""Offline MIR & Lyric-Phrase Analyzer for AURALIS Smart AutoMix.

Analyzes audio files in Music/ using torchaudio + numpy (with static_ffmpeg
fallback) plus companion .lrc word/line timestamps to produce
Music/automix_metadata.json.
"""

from __future__ import annotations

import json
import math
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

import numpy as np

AUDIO_EXTENSIONS = {".mp3", ".wav", ".flac", ".m4a", ".aac", ".ogg"}
TARGET_SR = 22050

# Krumhansl-Schmuckler key profiles (C..B)
KRUMHANSL_MAJOR = np.array(
    [6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88],
    dtype=np.float64,
)
KRUMHANSL_MINOR = np.array(
    [6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17],
    dtype=np.float64,
)

MAJOR_NAMES = [
    "C major", "Db major", "D major", "Eb major", "E major", "F major",
    "F# major", "G major", "Ab major", "A major", "Bb major", "B major",
]
MINOR_NAMES = [
    "C minor", "C# minor", "D minor", "Eb minor", "E minor", "F minor",
    "F# minor", "G minor", "Ab minor", "A minor", "Bb minor", "B minor",
]
CAMELOT_MAJOR = ["8B", "3B", "10B", "5B", "12B", "7B", "2B", "9B", "4B", "11B", "6B", "1B"]
CAMELOT_MINOR = ["5A", "12A", "7A", "2A", "9A", "4A", "11A", "6A", "1A", "8A", "3A", "10A"]

LINE_TS_RE = re.compile(r"\[(\d+):(\d+(?:\.\d+)?)\]")
WORD_TS_RE = re.compile(r"<(\d+):(\d+(?:\.\d+)?)>")


def find_ffmpeg_executable(project_root: Path) -> str | None:
    """Locate ffmpeg via media_common/PATH first, then static_ffmpeg fallback."""
    tools_dir = str(project_root / "tools")
    if tools_dir not in sys.path:
        sys.path.insert(0, tools_dir)
    try:
        from media_common import build_tool_env
        found, env = build_tool_env()
        ffmpeg_exe = found.get("ffmpeg") or shutil.which("ffmpeg", path=env.get("PATH"))
        if ffmpeg_exe and Path(ffmpeg_exe).exists():
            return ffmpeg_exe
    except Exception:
        pass

    candidate = (
        project_root
        / ".venv_ppt"
        / "Lib"
        / "site-packages"
        / "static_ffmpeg"
        / "bin"
        / "win32"
        / "ffmpeg.exe"
    )
    if candidate.exists():
        return str(candidate)
    return None


def decode_audio_mono_22k(filepath: Path, ffmpeg_exe: str | None) -> tuple[np.ndarray, int]:
    """Decode audio to float32 mono normalized waveform at ~22050 Hz + exact duration ms."""
    try:
        import torch
        import torchaudio

        waveform, sr = torchaudio.load(str(filepath))
        if waveform.numel() == 0:
            raise ValueError("Empty waveform")
        mono = waveform.mean(dim=0).cpu().numpy().astype(np.float32)
        dur_ms = int(round((len(mono) / float(sr)) * 1000.0))
        if sr != TARGET_SR:
            # Fast linear resampling if torchaudio.functional is overkill or ratio is simple
            resampler = torchaudio.transforms.Resample(orig_freq=sr, new_freq=TARGET_SR)
            with torch.no_grad():
                resampled = resampler(torch.from_numpy(mono).unsqueeze(0)).squeeze(0)
            mono = resampled.cpu().numpy().astype(np.float32)
        return mono, dur_ms
    except Exception:
        if not ffmpeg_exe:
            raise
        cmd = [
            ffmpeg_exe,
            "-v", "error",
            "-i", str(filepath),
            "-vn",
            "-ac", "1",
            "-ar", str(TARGET_SR),
            "-f", "f32le",
            "pipe:1",
        ]
        proc = subprocess.run(cmd, capture_output=True, check=True)
        mono = np.frombuffer(proc.stdout, dtype=np.float32).copy()
        dur_ms = int(round((len(mono) / float(TARGET_SR)) * 1000.0))
        return mono, dur_ms


def compute_rms_envelope_50ms(mono: np.ndarray, sr: int = TARGET_SR) -> tuple[np.ndarray, float]:
    """Return 50ms RMS envelope in dBFS relative to track peak, plus track peak."""
    hop = int(sr * 0.050)
    if hop <= 0 or len(mono) < hop:
        return np.array([-80.0], dtype=np.float64), 1e-6
    n_frames = len(mono) // hop
    trimmed = mono[: n_frames * hop].reshape(n_frames, hop)
    rms = np.sqrt(np.mean(trimmed.astype(np.float64) ** 2, axis=1) + 1e-12)
    peak_rms = float(np.percentile(rms, 98)) if n_frames > 10 else float(np.max(rms))
    peak_rms = max(peak_rms, 1e-6)
    rms_rel_db = 20.0 * np.log10(np.maximum(rms, 1e-9) / peak_rms)
    return rms_rel_db, peak_rms


def compute_onset_envelope(mono: np.ndarray, sr: int = TARGET_SR) -> tuple[np.ndarray, float]:
    """Compute spectral flux onset strength envelope O(t) at hop=256."""
    n_fft = 1024
    hop = 256
    if len(mono) < n_fft * 4:
        return np.zeros(16, dtype=np.float64), float(sr) / hop

    n_frames = 1 + (len(mono) - n_fft) // hop
    # Cap length at ~180s for speed while keeping plenty of structure
    max_frames = int(180 * sr / hop)
    frames_idx = np.arange(n_frames)[:max_frames]
    win = np.hanning(n_fft).astype(np.float32)

    strides = (mono.strides[0] * hop, mono.strides[0])
    shape = (len(frames_idx), n_fft)
    windowed = np.lib.stride_tricks.as_strided(mono, shape=shape, strides=strides) * win
    mag = np.abs(np.fft.rfft(windowed, axis=1)).astype(np.float64)
    log_mag = np.log1p(100.0 * mag)
    diff = np.diff(log_mag, axis=0, prepend=log_mag[:1])
    flux = np.sum(np.maximum(0.0, diff), axis=1)

    # Local mean subtraction & half-wave rectification
    kernel = 9
    pad = kernel // 2
    padded = np.pad(flux, (pad, pad), mode="edge")
    local_mean = np.convolve(padded, np.ones(kernel) / kernel, mode="valid")
    onset_env = np.maximum(0.0, flux - local_mean)
    env_rate = float(sr) / float(hop)
    return onset_env, env_rate


def estimate_bpm_and_beat_offset(
    onset_env: np.ndarray, env_rate: float, intro_in_ms: int
) -> tuple[float, int]:
    """Estimate BPM via weighted autocorrelation (68..176 BPM) and beat phase offset."""
    if len(onset_env) < 32 or float(np.max(onset_env)) <= 1e-9:
        return 120.0, 0

    centered = onset_env - np.mean(onset_env)
    n = len(centered)
    fft_len = 1 << int(math.ceil(math.log2(2 * n)))
    spec = np.fft.rfft(centered, n=fft_len)
    acf = np.fft.irfft(spec * np.conj(spec), n=fft_len)[:n]
    if acf[0] > 0:
        acf = acf / acf[0]

    min_bpm = 68.0
    max_bpm = 176.0
    min_lag = max(2, int(math.floor(60.0 * env_rate / max_bpm)))
    max_lag = min(n - 2, int(math.ceil(60.0 * env_rate / min_bpm)))
    if max_lag <= min_lag:
        return 120.0, 0

    lags = np.arange(min_lag, max_lag + 1)
    bpms = 60.0 * env_rate / lags
    # Gaussian tempo prior centered at 120 BPM (sigma = 35 BPM)
    prior = np.exp(-0.5 * ((bpms - 120.0) / 35.0) ** 2)
    scores = acf[lags] * prior
    best_idx = int(np.argmax(scores))
    best_lag = int(lags[best_idx])

    # Parabolic interpolation around best_lag for sub-frame BPM accuracy
    if 0 < best_idx < len(lags) - 1:
        y0, y1, y2 = scores[best_idx - 1], scores[best_idx], scores[best_idx + 1]
        denom = y0 - 2.0 * y1 + y2
        if abs(denom) > 1e-12:
            delta = 0.5 * (y0 - y2) / denom
            delta = max(-0.5, min(0.5, delta))
        else:
            delta = 0.0
    else:
        delta = 0.0

    bpm = round(60.0 * env_rate / max(1.0, float(best_lag) + delta), 1)
    bpm = max(min_bpm, min(max_bpm, bpm))

    # Fold tempo if strongly favors octave up/down? Keep within 68..176 naturally.
    beat_period_ms = 60000.0 / bpm
    beat_period_frames = (beat_period_ms / 1000.0) * env_rate
    start_frame = int((intro_in_ms / 1000.0) * env_rate)
    end_frame = min(len(onset_env), start_frame + int(30.0 * env_rate))
    if end_frame <= start_frame + 4:
        start_frame = 0
        end_frame = len(onset_env)

    step_ms = 10.0
    best_phase_ms = 0
    best_phase_score = -1.0
    t0_ms = (start_frame / env_rate) * 1000.0
    t1_ms = (end_frame / env_rate) * 1000.0

    num_phases = int(max(1, math.floor(beat_period_ms / step_ms)))
    for p_idx in range(num_phases):
        phase_ms = p_idx * step_ms
        # Sum onset strength along beat grid inside [introInMs, introInMs + 30s]
        first_k = math.ceil((t0_ms - phase_ms) / beat_period_ms)
        k_vals = np.arange(first_k, math.floor((t1_ms - phase_ms) / beat_period_ms) + 1)
        if len(k_vals) == 0:
            continue
        frame_indices = np.round(((phase_ms + k_vals * beat_period_ms) / 1000.0) * env_rate).astype(int)
        frame_indices = frame_indices[(frame_indices >= 0) & (frame_indices < len(onset_env))]
        if len(frame_indices) == 0:
            continue
        val = float(np.sum(onset_env[frame_indices]))
        if val > best_phase_score:
            best_phase_score = val
            best_phase_ms = int(round(phase_ms))

    return bpm, best_phase_ms


def estimate_musical_key(mono: np.ndarray, sr: int = TARGET_SR) -> tuple[str, str]:
    """Estimate musical key and Camelot wheel code using STFT chroma + Krumhansl profiles."""
    if len(mono) < sr * 2:
        return "A minor", "8A"

    # Central up-to-60 seconds for stable tonal center
    max_samples = sr * 60
    if len(mono) > max_samples:
        mid = len(mono) // 2
        half = max_samples // 2
        seg = mono[mid - half : mid + half]
    else:
        seg = mono

    n_fft = 4096
    hop = 2048
    n_frames = 1 + (len(seg) - n_fft) // hop
    if n_frames <= 0:
        return "A minor", "8A"

    win = np.hanning(n_fft).astype(np.float32)
    strides = (seg.strides[0] * hop, seg.strides[0])
    frames = np.lib.stride_tricks.as_strided(seg, shape=(n_frames, n_fft), strides=strides) * win
    power = np.abs(np.fft.rfft(frames, axis=1)).astype(np.float64) ** 2
    avg_power = np.mean(power, axis=0)

    freqs = np.fft.rfftfreq(n_fft, d=1.0 / sr)
    mask = (freqs >= 65.0) & (freqs <= 2100.0)
    valid_freqs = freqs[mask]
    valid_power = avg_power[mask]

    chroma = np.zeros(12, dtype=np.float64)
    midi = 69.0 + 12.0 * np.log2(valid_freqs / 440.0)
    pitch_classes = np.mod(np.round(midi).astype(int), 12)
    for pc in range(12):
        chroma[pc] = float(np.sum(valid_power[pitch_classes == pc]))

    norm = float(np.linalg.norm(chroma))
    if norm <= 1e-12:
        return "A minor", "8A"
    chroma_z = (chroma - np.mean(chroma)) / (np.std(chroma) + 1e-12)

    best_corr = -1e9
    best_name = "A minor"
    best_camelot = "8A"

    maj_base = (KRUMHANSL_MAJOR - np.mean(KRUMHANSL_MAJOR)) / (np.std(KRUMHANSL_MAJOR) + 1e-12)
    min_base = (KRUMHANSL_MINOR - np.mean(KRUMHANSL_MINOR)) / (np.std(KRUMHANSL_MINOR) + 1e-12)

    for root_pc in range(12):
        rot_maj = np.roll(maj_base, root_pc)
        corr_maj = float(np.dot(chroma_z, rot_maj))
        if corr_maj > best_corr:
            best_corr = corr_maj
            best_name = MAJOR_NAMES[root_pc]
            best_camelot = CAMELOT_MAJOR[root_pc]

        rot_min = np.roll(min_base, root_pc)
        corr_min = float(np.dot(chroma_z, rot_min))
        if corr_min > best_corr:
            best_corr = corr_min
            best_name = MINOR_NAMES[root_pc]
            best_camelot = CAMELOT_MINOR[root_pc]

    return best_name, best_camelot


def parse_last_vocal_ms(lrc_path: Path, dur_ms: int) -> int:
    """Parse companion .lrc (line & word timestamps) to extract last vocal tail ms."""
    if not lrc_path.exists():
        return 0
    try:
        text = lrc_path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return 0

    last_ms = 0
    for raw_line in text.splitlines():
        line = raw_line.strip()
        if not line:
            continue
        # Strip metadata lines like [ar:...], [ti:...]
        if re.match(r"^\[[a-zA-Z]+:.*\]$", line):
            continue

        line_matches = list(LINE_TS_RE.finditer(line))
        word_matches = list(WORD_TS_RE.finditer(line))

        # Check whether the line actually contains lyrics text
        stripped = WORD_TS_RE.sub("", LINE_TS_RE.sub("", line)).strip()
        if not stripped:
            continue

        for match in word_matches:
            mins = int(match.group(1))
            secs = float(match.group(2))
            ts_ms = int(round((mins * 60.0 + secs) * 1000.0))
            if ts_ms < dur_ms - 500:
                last_ms = max(last_ms, ts_ms)

        for match in line_matches:
            mins = int(match.group(1))
            secs = float(match.group(2))
            ts_ms = int(round((mins * 60.0 + secs) * 1000.0))
            if ts_ms < dur_ms - 500:
                last_ms = max(last_ms, ts_ms)

    if last_ms <= 0:
        return 0
    candidate = last_ms + 1800
    if candidate < dur_ms - 1500:
        return candidate
    return min(last_ms + 900, max(0, dur_ms - 1500))


def snap_to_beat(target_ms: float, beat_offset_ms: int, bpm: float, dur_ms: int) -> int:
    """Snap a timestamp in ms to the nearest beat grid point."""
    beat_ms = 60000.0 / max(40.0, bpm)
    k = round((target_ms - beat_offset_ms) / beat_ms)
    snapped = int(round(beat_offset_ms + k * beat_ms))
    return max(0, min(dur_ms, snapped))


def analyze_track(filepath: Path, ffmpeg_exe: str | None) -> dict[str, Any]:
    """Run full 4-pillar MIR + LRC analysis on a single track."""
    mono, dur_ms = decode_audio_mono_22k(filepath, ffmpeg_exe)
    rms_rel_db, _ = compute_rms_envelope_50ms(mono, TARGET_SR)

    # First estimate raw intro point before beat alignment
    raw_intro_ms = 0
    max_intro_frames = min(len(rms_rel_db), int(6500 / 50))
    for idx in range(max_intro_frames):
        if rms_rel_db[idx] >= -38.0:
            raw_intro_ms = idx * 50
            break

    onset_env, env_rate = compute_onset_envelope(mono, TARGET_SR)
    bpm, beat_offset_ms = estimate_bpm_and_beat_offset(onset_env, env_rate, raw_intro_ms)
    musical_key, camelot_key = estimate_musical_key(mono, TARGET_SR)

    # Snap introInMs to beat boundary (clamped 0..6500 ms)
    intro_in_ms = snap_to_beat(float(raw_intro_ms), beat_offset_ms, bpm, min(dur_ms, 6500))
    if raw_intro_ms <= 120:
        intro_in_ms = raw_intro_ms
    intro_in_ms = max(0, min(6500, intro_in_ms))

    # Acoustic outro drop in final 18 seconds
    active_frames = rms_rel_db[rms_rel_db > -30.0]
    mean_active_db = float(np.mean(active_frames)) if len(active_frames) > 0 else -6.0
    outro_window_start_frame = max(0, len(rms_rel_db) - int(18000 / 50))
    acoustic_drop_ms = max(0, dur_ms - 6500)
    for idx in range(outro_window_start_frame, len(rms_rel_db)):
        if rms_rel_db[idx] <= mean_active_db - 4.5:
            # Verify it stays lower for at least 3 frames (150ms)
            end_chk = min(len(rms_rel_db), idx + 3)
            if float(np.mean(rms_rel_db[idx:end_chk])) <= mean_active_db - 4.0:
                acoustic_drop_ms = idx * 50
                break

    # Companion .lrc vocal-end detection
    lrc_path = filepath.with_suffix(".lrc")
    last_vocal_ms = parse_last_vocal_ms(lrc_path, dur_ms)

    # Combine .lrc vocal tail with acoustic outro contour
    min_outro_ms = max(0, dur_ms - 10500)
    max_outro_ms = max(0, dur_ms - 3500)

    if last_vocal_ms > 0 and (dur_ms - 14000) <= last_vocal_ms <= (dur_ms - 3200):
        raw_outro_ms = max(last_vocal_ms, acoustic_drop_ms)
        if raw_outro_ms > max_outro_ms:
            raw_outro_ms = last_vocal_ms
    else:
        beat_ms = 60000.0 / max(40.0, bpm)
        # Try 16-beat or 8-beat phrase boundary near acoustic drop
        phrase_16 = dur_ms - 16.0 * beat_ms
        phrase_8 = dur_ms - 8.0 * beat_ms
        if min_outro_ms <= phrase_16 <= max_outro_ms:
            raw_outro_ms = int(round(phrase_16))
        elif min_outro_ms <= phrase_8 <= max_outro_ms:
            raw_outro_ms = int(round(phrase_8))
        else:
            raw_outro_ms = acoustic_drop_ms

    outro_start_ms = snap_to_beat(float(raw_outro_ms), beat_offset_ms, bpm, dur_ms)
    outro_start_ms = max(min_outro_ms, min(max_outro_ms, outro_start_ms))

    # Avoid cutting before last vocal if vocal sits in valid outro region
    if last_vocal_ms > outro_start_ms and last_vocal_ms <= dur_ms - 3200:
        outro_start_ms = min(max_outro_ms, last_vocal_ms)

    recommended_mix_sec = round(max(3.0, min(10.0, (dur_ms - outro_start_ms) / 1000.0)), 1)

    # Normalized energy score (0.0..1.0) from active RMS density + onset density
    rms_norm = max(0.0, min(1.0, (mean_active_db + 16.0) / 14.0))
    onset_density = float(np.mean(onset_env > (np.mean(onset_env) + 0.5 * np.std(onset_env))))
    onset_norm = max(0.0, min(1.0, onset_density / 0.28))
    energy_score = round(0.65 * rms_norm + 0.35 * onset_norm, 2)

    return {
        "bpm": bpm,
        "musicalKey": musical_key,
        "camelotKey": camelot_key,
        "introInMs": int(intro_in_ms),
        "outroStartMs": int(outro_start_ms),
        "lastVocalMs": int(last_vocal_ms),
        "beatOffsetMs": int(beat_offset_ms),
        "recommendedMixSec": recommended_mix_sec,
        "energyScore": energy_score,
        "durationMs": int(dur_ms),
    }


def main() -> int:
    project_root = Path(__file__).resolve().parent.parent
    music_dir = project_root / "Music"
    if not music_dir.exists():
        print(f"ERROR: Music directory not found at {music_dir}", file=sys.stderr)
        return 1

    ffmpeg_exe = find_ffmpeg_executable(project_root)
    tracks = sorted(
        p for p in music_dir.iterdir()
        if p.is_file() and p.suffix.lower() in AUDIO_EXTENSIONS
    )
    if not tracks:
        print("ERROR: No audio files found in Music/", file=sys.stderr)
        return 1

    catalog: dict[str, dict[str, Any]] = {}
    failed_tracks = 0
    for idx, track_path in enumerate(tracks, start=1):
        try:
            meta = analyze_track(track_path, ffmpeg_exe)
        except Exception as exc:
            failed_tracks += 1
            print(f"[{idx:02d}/{len(tracks):02d}] WARNING: Failed to analyze {track_path.name}: {exc}", file=sys.stderr)
            continue
        catalog[track_path.name] = meta
        print(
            f"[{idx:02d}/{len(tracks):02d}] {track_path.name} -> "
            f"{meta['bpm']} BPM | {meta['camelotKey']} ({meta['musicalKey']}) | "
            f"in={meta['introInMs']}ms out={meta['outroStartMs']}ms "
            f"vocal={meta['lastVocalMs']}ms mix={meta['recommendedMixSec']}s"
        )

    if not catalog:
        print("ERROR: Failed to analyze any tracks in Music/", file=sys.stderr)
        return 1

    out_path = music_dir / "automix_metadata.json"
    out_path.write_text(
        json.dumps(catalog, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print(f"Wrote {len(catalog)} tracks to {out_path} (skipped={failed_tracks})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
