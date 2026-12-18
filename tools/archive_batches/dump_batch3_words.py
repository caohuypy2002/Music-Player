from __future__ import annotations

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
AUDIT = json.loads((ROOT / "tools" / "review_sources" / "batch3_audit.json").read_text(encoding="utf-8"))
OUT = ROOT / "tools" / "review_sources" / "batch3_words_brief.txt"


def fmt(sec: float) -> str:
    m = int(sec // 60)
    s = sec - m * 60
    return f"{m:02d}:{s:05.2f}"


lines = []
for stem in ["A Horse With No Name", "Out of Touch", "Bohemian Rhapsody", "Don't Stop Me Now", "Father to Son"]:
    lines.append("=" * 60)
    lines.append(stem)
    for seg in AUDIT[stem].get("whisper", []):
        ws = seg.get("words", [])
        if ws:
            w_str = " ".join(f"{w['w']}@{w['s']:.2f}" for w in ws)
            lines.append(f"  {w_str}")
        else:
            lines.append(f"  [{fmt(seg['s'])}] {seg['text']}")

OUT.write_text("\n".join(lines), encoding="utf-8")
print(f"Wrote {len(lines)} lines")
