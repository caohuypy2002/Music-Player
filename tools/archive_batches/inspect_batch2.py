"""Inspect raw batch 2 MP3s (codec, container, tags, EBU R128 loudness) against existing mastered reference."""

from __future__ import annotations

import io
import json
import pathlib
import re
import subprocess
import mutagen
from PIL import Image

from media_common import build_tool_env

TOOLS, ENV = build_tool_env()


def inspect_file(path: pathlib.Path) -> dict:
    pr = subprocess.run(
        [TOOLS["ffprobe"], "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", str(path)],
        env=ENV,
        capture_output=True,
        text=True,
    )
    info = json.loads(pr.stdout or "{}")
    fmt = info.get("format", {})
    streams = info.get("streams", [])
    aud = next((itm for itm in streams if itm.get("codec_type") == "audio"), {})
    vid = [itm for itm in streams if itm.get("codec_type") == "video"]

    mobj = mutagen.File(path)
    tags: dict[str, str] = {}
    pics: list[str] = []
    if mobj and mobj.tags:
        for key, val in mobj.tags.items():
            if key.startswith("APIC"):
                try:
                    im = Image.open(io.BytesIO(val.data))
                    pics.append(f"{im.format} {im.size[0]}x{im.size[1]} ({len(val.data) // 1024}KB)")
                except Exception as exc:
                    pics.append(f"APIC_ERR:{exc}")
            elif key.startswith("USLT"):
                pics.append(f"USLT({len(val.text)}ch)")
            else:
                txt = str(val.text[0]) if hasattr(val, "text") and val.text else str(val)
                tags[key] = txt[:100]

    eb = subprocess.run(
        [TOOLS["ffmpeg"], "-hide_banner", "-nostats", "-i", str(path), "-af", "ebur128=peak=true", "-f", "null", "-"],
        env=ENV,
        capture_output=True,
        text=True,
    )
    combined = eb.stderr + "\n" + eb.stdout
    lufs = re.findall(r"I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", combined)
    peak = re.findall(r"Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", combined)

    return {
        "name": path.name,
        "size_mb": round(path.stat().st_size / (1024 * 1024), 2),
        "format_name": fmt.get("format_name"),
        "codec": aud.get("codec_name"),
        "sr": aud.get("sample_rate"),
        "ch": aud.get("channels"),
        "kbps": round(int(aud.get("bit_rate") or fmt.get("bit_rate") or 0) / 1000, 1),
        "dur": round(float(fmt.get("duration") or 0), 2),
        "lufs": float(lufs[-1]) if lufs else None,
        "peak": float(peak[-1]) if peak else None,
        "tags": tags,
        "extra": pics + ([f"vstreams={len(vid)}"] if vid else []),
    }


def main() -> int:
    print("=== REFERENCE MASTERED TRACKS ===")
    for ref_name in ("Can't Help Falling in Love.mp3", "Oh Lord.mp3"):
        ref_path = pathlib.Path("Music") / ref_name
        print(json.dumps(inspect_file(ref_path), ensure_ascii=False, indent=2))

    print("\n=== BATCH 2 RAW TRACKS ===")
    rows = []
    batch_dir = pathlib.Path("_backup_music_orig/20261116_batch2")
    for item in sorted(batch_dir.iterdir()):
        rec = inspect_file(item)
        rows.append(rec)
        print(
            f"{rec['name']} | fmt={rec['format_name']} codec={rec['codec']} "
            f"{rec['sr']}Hz {rec['ch']}ch {rec['kbps']}kbps | dur={rec['dur']}s | "
            f"LUFS={rec['lufs']} Peak={rec['peak']} | extra={rec['extra']}"
        )
        if rec["tags"]:
            print("  tags:", json.dumps(rec["tags"], ensure_ascii=False))

    out_path = pathlib.Path("tools/review_sources/batch2_inspect.json")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
