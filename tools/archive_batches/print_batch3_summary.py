from __future__ import annotations

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
AUDIT = ROOT / "tools" / "review_sources" / "batch3_audit.json"
OUT = ROOT / "tools" / "review_sources" / "batch3_summary.txt"


def fmt_ts(sec: float) -> str:
    m = int(sec // 60)
    s = sec - m * 60
    return f"{m:02d}:{s:05.2f}"


def main() -> None:
    data = json.loads(AUDIT.read_text(encoding="utf-8"))
    lines = []
    for stem, info in data.items():
        lines.append("=" * 72)
        lines.append(f"TRACK: {stem} | dur={info['dur_s']}s | first_vocal={info['first_vocal_s']}s | last_vocal={info['last_vocal_s']}s")
        lines.append(f"GAPS >= 4s: {[(fmt_ts(g['from_s']), fmt_ts(g['to_s']), g['gap_s']) for g in info['gaps_ge_4s']]}")
        lines.append("SPANS:")
        for sp in info["spans"]:
            lines.append(f"  [{fmt_ts(sp['start_s'])} -> {fmt_ts(sp['end_s'])}] dur={sp['dur_s']:.2f}s peak={sp['peak']:.3f}")
        lines.append("WHISPER SEGS:")
        for seg in info.get("whisper", []):
            w_first = seg.get("words", [{}])[0] if seg.get("words") else {}
            w_last = seg.get("words", [{}])[-1] if seg.get("words") else {}
            w_info = f" ({w_first.get('s')}..{w_last.get('e')})" if w_first else ""
            lines.append(f"  [{fmt_ts(seg['s'])} -> {fmt_ts(seg['e'])}]{w_info} {seg['text']}")
    OUT.write_text("\n".join(lines), encoding="utf-8")
    print(f"Wrote {len(lines)} lines to {OUT}")


if __name__ == "__main__":
    main()
