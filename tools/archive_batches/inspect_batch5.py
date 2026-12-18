"""Inspect and compare newly downloaded The Wonder of You (Official Audio).mp3 against existing track."""

from __future__ import annotations

import pathlib
import subprocess
import sys
import numpy as np
import soundfile as sf

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env

ROOT = pathlib.Path(__file__).resolve().parent.parent


def fmt_ts(sec: float) -> str:
    m = int(sec // 60)
    s = sec - m * 60
    return f"{m:02d}:{s:05.2f}"


def main() -> int:
    tools, env = build_tool_env()
    py = (ROOT / ".venv_audio" / "Scripts" / "python.exe").resolve()
    ffmpeg = tools["ffmpeg"]

    inbox_mp3 = ROOT / "tools" / "review_sources" / "inbox" / "The Wonder of You (Official Audio).mp3"
    raw_stems_dir = ROOT / "tools" / "stems" / "raw"
    vocals_16k_dir = ROOT / "tools" / "stems" / "vocals16k"
    raw_stems_dir.mkdir(parents=True, exist_ok=True)
    vocals_16k_dir.mkdir(parents=True, exist_ok=True)

    dst_16k = vocals_16k_dir / "The Wonder of You (Official Audio).wav"
    if not dst_16k.exists():
        subprocess.run(
            [
                str(py), "-m", "demucs",
                "-n", "htdemucs",
                "--two-stems", "vocals",
                "--other-method", "none",
                "-d", "cuda",
                "--segment", "7",
                "-o", str(raw_stems_dir),
                str(inbox_mp3),
            ],
            env=env,
            check=True,
        )
        src_wav = raw_stems_dir / "htdemucs" / inbox_mp3.stem / "vocals.wav"
        subprocess.run(
            [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-i", str(src_wav), "-ac", "1", "-ar", "16000", str(dst_16k)],
            env=env,
            check=True,
        )

    from faster_whisper import WhisperModel

    model = WhisperModel("small", device="cpu", compute_type="int8", cpu_threads=8)
    wav, _ = sf.read(str(dst_16k), dtype="float32")
    if wav.ndim > 1:
        wav = np.mean(wav, axis=1)

    segs, info = model.transcribe(
        wav,
        language="en",
        beam_size=5,
        word_timestamps=True,
        condition_on_previous_text=False,
        vad_filter=False,
    )
    lines = [f"WHISPER EN: {inbox_mp3.name} (lang={info.language} prob={info.language_probability:.2f})"]
    for seg in segs:
        words = seg.words or []
        ws = words[0].start if words else seg.start
        we = words[-1].end if words else seg.end
        lines.append(f"[{fmt_ts(seg.start)} -> {fmt_ts(seg.end)}] (w={ws:.2f}..{we:.2f}) {seg.text.strip()}")

    out_txt = ROOT / "tools" / "review_sources" / "batch5_wonder_whisper.txt"
    out_txt.write_text("\n".join(lines), encoding="utf-8")
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
