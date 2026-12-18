from __future__ import annotations

import json
import pathlib
import numpy as np
import soundfile as sf
from faster_whisper import WhisperModel

ROOT = pathlib.Path(__file__).resolve().parent.parent
STEM_DIR = ROOT / "tools" / "stems" / "vocals16k"
OUT = ROOT / "tools" / "review_sources" / "batch3_ja_whisper.txt"


def fmt_ts(sec: float) -> str:
    m = int(sec // 60)
    s = sec - m * 60
    return f"{m:02d}:{s:05.2f}"


def main() -> None:
    model = WhisperModel("small", device="cpu", compute_type="int8", cpu_threads=8)
    lines = []
    for stem in ["A Cruel Angel's Thesis", "Hyouri Ittai"]:
        wav, _ = sf.read(str(STEM_DIR / f"{stem}.wav"), dtype="float32")
        if wav.ndim > 1:
            wav = np.mean(wav, axis=1)
        segs, _ = model.transcribe(
            wav,
            language="ja",
            beam_size=5,
            word_timestamps=True,
            condition_on_previous_text=False,
            vad_filter=False,
        )
        lines.append("=" * 72)
        lines.append(f"JA WHISPER: {stem}")
        for seg in segs:
            words = seg.words or []
            ws = words[0].start if words else seg.start
            we = words[-1].end if words else seg.end
            lines.append(f"  [{fmt_ts(seg.start)} -> {fmt_ts(seg.end)}] (w={ws:.2f}..{we:.2f}) {seg.text.strip()}")
    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {len(lines)} lines to {OUT}")


if __name__ == "__main__":
    main()
