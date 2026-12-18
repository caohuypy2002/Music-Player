"""Generate a 100% vocal-free AI instrumental stem (.Instrumental.mp3) via Demucs htdemucs on CUDA/CPU."""

from __future__ import annotations

import argparse
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env


def main() -> int:
    parser = argparse.ArgumentParser(description="Create AI Instrumental karaoke stem via Demucs htdemucs.")
    parser.add_argument("--audio", required=True, help="Source audio file path")
    parser.add_argument("--out", required=True, help="Destination Instrumental MP3 path")
    args = parser.parse_args()

    src_path = pathlib.Path(args.audio).resolve()
    if not src_path.is_file():
        print(f"ERROR: Source audio not found: {src_path}", file=sys.stderr)
        return 2

    out_path = pathlib.Path(args.out).resolve()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if out_path.is_file() and out_path.stat().st_size > 32768:
        print(f"KARAOKE_STEM_READY:{out_path}")
        return 0

    tools, env = build_tool_env()
    ffmpeg = tools.get("ffmpeg") or shutil.which("ffmpeg", path=env.get("PATH"))
    if not ffmpeg:
        print("ERROR: ffmpeg binary not found", file=sys.stderr)
        return 3

    try:
        import torch  # type: ignore
        device = "cuda" if torch.cuda.is_available() else "cpu"
    except Exception:
        device = "cpu"

    with tempfile.TemporaryDirectory(prefix="karaoke_work_") as tmp_dir:
        work_dir = pathlib.Path(tmp_dir)

        # Copy to an ASCII staging filename so demucs/torchaudio output paths never break on Unicode names.
        ext = src_path.suffix.lower() or ".mp3"
        staged_in = work_dir / f"karaoke_src{ext}"
        shutil.copy2(src_path, staged_in)

        demucs_out = work_dir / "demucs_out"
        demucs_out.mkdir(parents=True, exist_ok=True)

        cmd = [
            sys.executable, "-m", "demucs",
            "-n", "htdemucs",
            "--two-stems", "vocals",
            "-d", device,
            "--segment", "7",
            "-o", str(demucs_out),
            str(staged_in),
        ]
        print(f"Separating vocals ({device.upper()}) for {src_path.name}...", flush=True)
        subprocess.run(cmd, env=env, check=True)

        no_vocals_wav = demucs_out / "htdemucs" / "karaoke_src" / "no_vocals.wav"
        if not no_vocals_wav.is_file():
            print(f"ERROR: Missing Demucs output stem: {no_vocals_wav}", file=sys.stderr)
            return 4

        tmp_mp3 = out_path.parent / f".{out_path.stem}.{os.getpid()}.tmp.mp3"
        subprocess.run(
            [
                ffmpeg, "-y", "-hide_banner", "-loglevel", "error",
                "-i", str(no_vocals_wav),
                "-vn", "-codec:a", "libmp3lame", "-b:a", "256k",
                str(tmp_mp3),
            ],
            env=env,
            check=True,
        )
        os.replace(tmp_mp3, out_path)
    print(f"KARAOKE_STEM_READY:{out_path}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
