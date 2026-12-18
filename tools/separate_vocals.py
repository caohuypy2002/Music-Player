"""Extract isolated 16 kHz mono vocal stems from Music/*.mp3 using Demucs htdemucs on RTX 3050."""

from __future__ import annotations

import pathlib
import shutil
import subprocess
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env


ROOT_DIR = pathlib.Path(__file__).resolve().parent.parent


def main() -> int:
    tools, env = build_tool_env()
    py = sys.executable
    ffmpeg = tools.get("ffmpeg") or shutil.which("ffmpeg", path=env.get("PATH"))
    if not ffmpeg:
        print("ERROR: ffmpeg binary not found", file=sys.stderr)
        return 3

    try:
        import torch  # type: ignore
        device = "cuda" if torch.cuda.is_available() else "cpu"
    except Exception:
        device = "cpu"

    raw_stems_dir = ROOT_DIR / "tools" / "stems" / "raw"
    vocals_16k_dir = ROOT_DIR / "tools" / "stems" / "vocals16k"
    raw_stems_dir.mkdir(parents=True, exist_ok=True)
    vocals_16k_dir.mkdir(parents=True, exist_ok=True)

    mp3s = sorted((ROOT_DIR / "Music").glob("*.mp3"))
    pending = []
    for mp3 in mp3s:
        out_16k = vocals_16k_dir / f"{mp3.stem}.wav"
        if not out_16k.exists():
            pending.append(mp3)

    if pending:
        cmd = [
            py, "-m", "demucs",
            "-n", "htdemucs",
            "--two-stems", "vocals",
            "--other-method", "none",
            "-d", device,
            "--segment", "7",
            "-o", str(raw_stems_dir),
            *[str(p) for p in pending],
        ]
        print(f"Running Demucs on {len(pending)} tracks using {device.upper()}...")
        subprocess.run(cmd, env=env, check=True)

        for mp3 in pending:
            src_wav = raw_stems_dir / "htdemucs" / mp3.stem / "vocals.wav"
            if not src_wav.exists():
                raise FileNotFoundError(f"Expected Demucs vocal stem missing: {src_wav}")
            dst_16k = vocals_16k_dir / f"{mp3.stem}.wav"
            # Downmix/resample to 16 kHz mono WAV (~6-8 MB/song) ready for MMS_FA
            subprocess.run(
                [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-i", str(src_wav), "-ac", "1", "-ar", "16000", str(dst_16k)],
                env=env,
                check=True,
            )
            # Replace bulky 44.1 kHz stereo intermediate cleanly with nothing left behind using move/overwrite check
            shutil.copy2(dst_16k, src_wav)

    print(f"VOCAL_STEMS_READY={len(list(vocals_16k_dir.glob('*.wav')))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
