"""Audit isolated Demucs vocal stems for all 17 batch-2 tracks against LRCLIB candidate timelines."""

from __future__ import annotations

import json
import pathlib
import re
import soundfile as sf
import torch

from align_lyrics_mms import build_rms_envelope, parse_synced_lrc_text


def vocal_activity_windows(rms_env: torch.Tensor, global_peak: float, hop_ms: float = 10.0) -> list[tuple[int, int]]:
    thr = max(global_peak * 0.04, 0.003)
    active = (rms_env >= thr).tolist()
    spans: list[tuple[int, int]] = []
    in_seg = False
    seg_s = 0
    quiet_run = 0
    for idx, flag in enumerate(active):
        if flag:
            if not in_seg:
                in_seg = True
                seg_s = idx
            quiet_run = 0
        elif in_seg:
            quiet_run += 1
            if quiet_run >= 60:  # >= 600ms quiet gap splits segments
                spans.append((int(seg_s * hop_ms), int((idx - quiet_run) * hop_ms)))
                in_seg = False
                quiet_run = 0
    if in_seg:
        spans.append((int(seg_s * hop_ms), int((len(active) - 1) * hop_ms)))
    return [(s, e) for s, e in spans if e - s >= 120]


def rms_at_ms(rms_env: torch.Tensor, t_ms: int, win_ms: int = 200, hop_ms: float = 10.0) -> float:
    s = max(0, int((t_ms - 50) / hop_ms))
    e = min(int(rms_env.numel()), int((t_ms + win_ms) / hop_ms))
    if e <= s:
        return 0.0
    return float(rms_env[s:e].max().item())


def main() -> int:
    lrclib_dump = json.loads(pathlib.Path("tools/review_sources/batch2_lrclib_full.json").read_text(encoding="utf-8"))
    stems_dir = pathlib.Path("tools/stems/vocals16k")

    for stem in sorted(lrclib_dump.keys()):
        wav_path = stems_dir / f"{stem}.wav"
        wav_np, sr = sf.read(str(wav_path), dtype="float32")
        if wav_np.ndim > 1:
            wav_np = wav_np.mean(axis=1)
        waveform = torch.from_numpy(wav_np).unsqueeze(0)
        dur_ms = int(round(waveform.size(1) * 1000.0 / sr))
        rms_env = build_rms_envelope(waveform)
        pk = float(rms_env.max().item()) if rms_env.numel() else 0.1
        spans = vocal_activity_windows(rms_env, pk)

        first_sp = spans[:3]
        last_sp = spans[-3:]
        print(f"\n=== {stem} | dur={dur_ms / 1000:.2f}s | peak={pk:.3f} ===")
        print("  vocal_spans HEAD(s):", [(round(s/1000, 2), round(e/1000, 2)) for s, e in first_sp])
        print("  vocal_spans TAIL(s):", [(round(s/1000, 2), round(e/1000, 2)) for s, e in last_sp])

        for entry in lrclib_dump[stem]:
            syn_raw = entry.get("syncedLyrics") or ""
            items = [it for it in parse_synced_lrc_text(syn_raw) if not it["is_cue"]]
            if not items:
                continue
            c0 = items[0]["time_ms"]
            c1 = items[1]["time_ms"] if len(items) > 1 else c0
            c_last = items[-1]["time_ms"]
            # Check how many coarse line timestamps land in silent frames
            silent = 0
            for it in items:
                if rms_at_ms(rms_env, it["time_ms"], 450) < max(pk * 0.03, 0.0025):
                    silent += 1
            # Test simple integer offset sweep [-12000..+12000 step 250] maximizing active hit ratio
            best_off = 0
            best_hits = -1
            for off in range(-12000, 12250, 250):
                hits = 0
                for it in items:
                    tm = it["time_ms"] + off
                    if 0 <= tm < dur_ms and rms_at_ms(rms_env, tm, 500) >= max(pk * 0.04, 0.003):
                        hits += 1
                if hits > best_hits or (hits == best_hits and abs(off) < abs(best_off)):
                    best_hits = hits
                    best_off = off

            print(
                f"  LRC id={entry['id']} dur={entry['duration']} n={len(items)} | "
                f"c0={c0/1000:.2f}s ({items[0]['text'][:32]}) .. c_last={c_last/1000:.2f}s ({items[-1]['text'][:28]}) | "
                f"silent@0={silent}/{len(items)} | best_off={best_off:+d}ms hits={best_hits}/{len(items)}"
            )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
