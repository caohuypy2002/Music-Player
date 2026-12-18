"""Unified AURALIS audio mastering CLI: EBU R128 ReplayGain (-14 LUFS), HD cover embed, Demucs+MMS_FA ELRC sync & MIR catalog update."""

from __future__ import annotations

import argparse
import io
import pathlib
import re
import shutil
import subprocess
import sys
import urllib.parse
import urllib.request

TOOLS_DIR = pathlib.Path(__file__).resolve().parent
ROOT_DIR = TOOLS_DIR.parent
HEADERS = {"User-Agent": "AURALIS-Studio/2.0 (https://github.com/caohuypy2002/Music-Player)"}


def download_and_prepare_cover(urls: list[str], cache_path: pathlib.Path) -> bytes | None:
    """Download candidate artwork URLs and normalize to max 1024x1024 RGB JPEG bytes."""
    from PIL import Image

    if cache_path.exists() and cache_path.stat().st_size > 8000:
        return cache_path.read_bytes()
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    for url in urls:
        parsed = urllib.parse.urlparse(url)
        if parsed.scheme.lower() not in ("http", "https"):
            print(f"  Skipping non-HTTP(S) cover URL scheme: {url}")
            continue
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read()
            im = Image.open(io.BytesIO(raw)).convert("RGB")
            if max(im.size) > 1024:
                im.thumbnail((1024, 1024), Image.Resampling.LANCZOS)
            buf = io.BytesIO()
            im.save(buf, format="JPEG", quality=93, subsampling=0, optimize=True)
            data = buf.getvalue()
            cache_path.write_bytes(data)
            return data
        except Exception as exc:
            print(f"  Cover fallback check failed for {url}: {exc}")
    return None


def measure_ebur128(ffmpeg_exe: str, env: dict[str, str], audio_path: pathlib.Path) -> tuple[float, float]:
    """Measure integrated LUFS and true sample peak via ffmpeg ebur128 filter (-14.0 LUFS target)."""
    proc = subprocess.run(
        [ffmpeg_exe, "-hide_banner", "-nostats", "-i", str(audio_path), "-af", "ebur128=peak=true", "-f", "null", "-"],
        env=env,
        text=True,
        capture_output=True,
        check=True,
    )
    txt = proc.stderr + "\n" + proc.stdout
    lufs_m = re.findall(r"I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", txt)
    peak_m = re.findall(r"Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", txt)
    lufs = float(lufs_m[-1]) if lufs_m else -14.0
    peak_db = float(peak_m[-1]) if peak_m else 0.0
    peak_lin = min(2.0, max(0.01, 10.0 ** (peak_db / 20.0)))
    gain_db = round(-14.0 - lufs, 2)
    return gain_db, round(peak_lin, 6)


def write_clean_id3(
    audio_path: pathlib.Path,
    meta: dict[str, str],
    cover_bytes: bytes | None,
    rg_gain_db: float,
    rg_peak: float,
    lyrics_text: str,
) -> None:
    """Write clean ID3v2.3 frames (metadata, EBU R128 ReplayGain, USLT lyrics, APIC cover) without touching audio bitstream."""
    from mutagen.id3 import APIC, COMM, ID3, TALB, TCOM, TCON, TDRC, TIT2, TPE1, TRCK, TXXX, USLT

    existing_apic = None
    existing_mime = "image/jpeg"
    preserved_tags: dict[str, str] = {}
    try:
        old_tags = ID3(str(audio_path))
        for tag_id, meta_key in (("TDRC", "year"), ("TCON", "genre"), ("TCOM", "composer"), ("TRCK", "track_no")):
            frame = old_tags.get(tag_id)
            if frame and getattr(frame, "text", None):
                val = str(frame.text[0]).strip()
                if val:
                    preserved_tags[meta_key] = val
        for k in old_tags.keys():
            if k.startswith("APIC"):
                existing_apic = old_tags[k].data
                if getattr(old_tags[k], "mime", None):
                    existing_mime = str(old_tags[k].mime)
                break
    except Exception:
        pass

    year_val = meta.get("year") or preserved_tags.get("year", "")
    genre_val = meta.get("genre") or preserved_tags.get("genre", "")
    composer_val = meta.get("composer") or preserved_tags.get("composer", "")
    track_no_val = meta.get("track_no") or preserved_tags.get("track_no", "")

    new_tags = ID3()
    if meta.get("title"):
        new_tags.add(TIT2(encoding=3, text=meta["title"]))
    if meta.get("artist"):
        new_tags.add(TPE1(encoding=3, text=meta["artist"]))
    if meta.get("album"):
        new_tags.add(TALB(encoding=3, text=meta["album"]))
    if year_val:
        new_tags.add(TDRC(encoding=3, text=year_val))
    if genre_val:
        new_tags.add(TCON(encoding=3, text=genre_val))
    if composer_val:
        new_tags.add(TCOM(encoding=3, text=composer_val))
    if track_no_val:
        new_tags.add(TRCK(encoding=3, text=track_no_val))
    new_tags.add(COMM(encoding=3, lang="eng", desc="Source", text="Mastered by AURALIS Studio CLI"))
    new_tags.add(TXXX(encoding=3, desc="REPLAYGAIN_TRACK_GAIN", text=f"{rg_gain_db:+.2f} dB"))
    new_tags.add(TXXX(encoding=3, desc="REPLAYGAIN_TRACK_PEAK", text=f"{rg_peak:.6f}"))
    if lyrics_text:
        new_tags.add(USLT(encoding=3, lang="eng", desc="Lyrics", text=lyrics_text))

    if cover_bytes:
        new_tags.add(APIC(encoding=3, mime="image/jpeg", type=3, desc="Cover", data=cover_bytes))
    elif existing_apic:
        new_tags.add(APIC(encoding=3, mime=existing_mime, type=3, desc="Cover", data=existing_apic))

    new_tags.save(str(audio_path), v2_version=3)


def measure_silent_starts(stem_wav: pathlib.Path, aligned_lines: list[dict]) -> tuple[int, list[str]]:
    """Audit word-synced lines against vocal stem RMS energy to detect premature silent cues."""
    import soundfile as sf
    import torch

    sys.path.insert(0, str(TOOLS_DIR))
    from align_lyrics_mms import build_rms_envelope

    wav_np, _ = sf.read(str(stem_wav), dtype="float32")
    if wav_np.ndim > 1:
        wav_np = wav_np.mean(axis=1)
    rms_env = build_rms_envelope(torch.from_numpy(wav_np).unsqueeze(0))
    pk = float(rms_env.max().item()) if rms_env.numel() else 0.1
    thr = max(pk * 0.025, 0.0022)
    silent: list[str] = []
    for ln in aligned_lines:
        if ln.get("is_cue") or not ln.get("words"):
            continue
        t_ms = ln["time_ms"]
        s = max(0, int((t_ms - 10) / 10))
        e = min(int(rms_env.numel()), int((t_ms + 320) / 10))
        local_mx = float(rms_env[s:e].max().item()) if e > s else 0.0
        if local_mx < thr:
            silent.append(f"@{t_ms}ms '{ln['text'][:35]}' rms={local_mx:.4f}<{thr:.4f}")
    return len(silent), silent


def ensure_vocal_stem(audio_path: pathlib.Path, ffmpeg_exe: str, env: dict[str, str]) -> pathlib.Path:
    """Return existing 16 kHz mono vocal stem or isolate it via Demucs htdemucs."""
    stem_16k = TOOLS_DIR / "stems" / "vocals16k" / f"{audio_path.stem}.wav"
    if stem_16k.exists():
        return stem_16k

    import torch

    device = "cuda" if torch.cuda.is_available() else "cpu"
    raw_dir = TOOLS_DIR / "stems" / "raw"
    raw_dir.mkdir(parents=True, exist_ok=True)
    stem_16k.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        [
            sys.executable, "-m", "demucs",
            "-n", "htdemucs", "--two-stems", "vocals", "--other-method", "none",
            "-d", device, "--segment", "7", "-o", str(raw_dir), str(audio_path),
        ],
        env=env,
        check=True,
    )
    src_wav = raw_dir / "htdemucs" / audio_path.stem / "vocals.wav"
    if not src_wav.exists():
        raise FileNotFoundError(f"Expected Demucs vocal stem missing: {src_wav}")
    subprocess.run(
        [ffmpeg_exe, "-y", "-hide_banner", "-loglevel", "error", "-i", str(src_wav), "-ac", "1", "-ar", "16000", str(stem_16k)],
        env=env,
        check=True,
    )
    shutil.copy2(stem_16k, src_wav)
    return stem_16k


def master_single_track(args: argparse.Namespace) -> int:
    """Master metadata, cover art, ReplayGain, and optional word-level ELRC alignment for one track."""
    sys.path.insert(0, str(TOOLS_DIR))
    from media_common import build_tool_env

    audio_path = pathlib.Path(args.audio).resolve()
    if not audio_path.exists():
        print(f"ERROR: Audio file not found: {audio_path}", file=sys.stderr)
        return 1

    tools, env = build_tool_env()
    ffmpeg = tools.get("ffmpeg") or shutil.which("ffmpeg", path=env.get("PATH"))
    if not ffmpeg:
        print("ERROR: ffmpeg binary not found on PATH or WinGet packages.", file=sys.stderr)
        return 3

    cover_bytes = None
    if args.cover_url:
        cache_path = TOOLS_DIR / "review_sources" / "covers" / f"{audio_path.stem}.jpg"
        cover_bytes = download_and_prepare_cover(args.cover_url, cache_path)
    elif args.cover_file:
        from PIL import Image

        im = Image.open(args.cover_file).convert("RGB")
        if max(im.size) > 1024:
            im.thumbnail((1024, 1024), Image.Resampling.LANCZOS)
        buf = io.BytesIO()
        im.save(buf, format="JPEG", quality=93, subsampling=0, optimize=True)
        cover_bytes = buf.getvalue()

    lyrics_text = ""
    lrc_out_path = audio_path.with_suffix(".lrc")
    if args.lrc:
        import torch
        import torchaudio
        from align_lyrics_mms import align_track, parse_synced_lrc_text, render_enhanced_lrc

        coarse_path = pathlib.Path(args.lrc)
        if not coarse_path.exists():
            print(f"ERROR: Coarse LRC file not found: {coarse_path}", file=sys.stderr)
            return 1
        stem_wav = ensure_vocal_stem(audio_path, ffmpeg, env)
        device = "cuda" if torch.cuda.is_available() else "cpu"
        bundle = torchaudio.pipelines.MMS_FA
        model = bundle.get_model().to(device).eval()
        coarse_items = parse_synced_lrc_text(coarse_path.read_text(encoding="utf-8"))
        aligned_lines, stats = align_track(stem_wav, coarse_items, model, bundle.get_tokenizer(), bundle.get_aligner(), bundle.get_dict(), device)
        lyrics_text = render_enhanced_lrc(
            args.title or audio_path.stem,
            args.artist or "Unknown Artist",
            args.album or audio_path.stem,
            aligned_lines,
        )
        lrc_out_path.write_text(lyrics_text, encoding="utf-8")
        silent_count, _ = measure_silent_starts(stem_wav, aligned_lines)
        print(f"ELRC aligned: lines={stats['aligned_lines']} words={stats['aligned_words']} score={stats['mean_word_score']:.2f} silent={silent_count}")
    elif lrc_out_path.exists():
        lyrics_text = lrc_out_path.read_text(encoding="utf-8").strip()

    rg_gain_db, rg_peak = measure_ebur128(ffmpeg, env, audio_path)
    meta = {
        "title": args.title or audio_path.stem,
        "artist": args.artist or "Unknown Artist",
        "album": args.album or args.title or audio_path.stem,
        "year": args.year or "",
        "genre": args.genre or "",
        "composer": args.composer or "",
        "track_no": args.track_no or "",
    }
    if audio_path.suffix.lower() == ".mp3":
        write_clean_id3(audio_path, meta, cover_bytes, rg_gain_db, rg_peak, lyrics_text)
    print(f"[MASTERED] {audio_path.name} | RG={rg_gain_db:+.2f} dB (Peak={rg_peak:.3f})")
    return 0


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Unified AURALIS audio mastering CLI: EBU R128 ReplayGain (-14 LUFS), HD ID3v2.3 tags, ELRC alignment & MIR refresh."
    )
    parser.add_argument("--audio", help="Target audio file path inside Music/ to master.")
    parser.add_argument("--lrc", help="Coarse timed .lrc path to align word-by-word against Demucs vocal stem.")
    parser.add_argument("--title", help="Track title (TIT2).")
    parser.add_argument("--artist", help="Artist name (TPE1).")
    parser.add_argument("--album", help="Album name (TALB).")
    parser.add_argument("--year", help="Release year (TDRC).")
    parser.add_argument("--genre", help="Genre (TCON).")
    parser.add_argument("--composer", help="Composer(s) (TCOM).")
    parser.add_argument("--track-no", help="Track number string, e.g. 36/36 (TRCK).")
    parser.add_argument("--cover-url", action="append", default=[], help="High-res cover image URL (repeatable fallback order).")
    parser.add_argument("--cover-file", help="Local image file to embed as 1024x1024 JPEG cover.")
    parser.add_argument("--refresh-automix", action="store_true", help="Re-run tools/analyze_automix_metadata.py to update Music/automix_metadata.json.")
    parser.add_argument("--verify-library", action="store_true", help="Run tools/verify_mastered_library.py across Music/.")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if not args.audio and not args.refresh_automix and not args.verify_library:
        print("Specify --audio <file>, --refresh-automix, or --verify-library. Run with --help for options.", file=sys.stderr)
        return 2

    if args.audio:
        rc = master_single_track(args)
        if rc != 0:
            return rc

    if args.refresh_automix:
        subprocess.run([sys.executable, str(TOOLS_DIR / "analyze_automix_metadata.py")], cwd=str(ROOT_DIR), check=True)

    if args.verify_library:
        subprocess.run([sys.executable, str(TOOLS_DIR / "verify_mastered_library.py")], cwd=str(ROOT_DIR), check=True)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
