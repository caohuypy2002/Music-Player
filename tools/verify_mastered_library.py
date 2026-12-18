"""Automated quality verification of mastered Music/*.mp3 and Music/*.lrc tracks."""

from __future__ import annotations

import io
import json
import pathlib
import re
import sys
import mutagen
from mutagen.id3 import ID3
from PIL import Image

LINE_RE = re.compile(r"^\[(\d{1,2}):(\d{2})\.(\d{3})\]\s*(.*)$")
WORD_RE = re.compile(r"<(\d{1,2}):(\d{2})\.(\d{3})>([^\s<]+)")
END_TAG_RE = re.compile(r"<(\d{1,2}):(\d{2})\.(\d{3})>\s*$")


def to_ms(m: str, s: str, ms: str) -> int:
    return int(m) * 60000 + int(s) * 1000 + int(ms)


def main() -> int:
    music_dir = pathlib.Path(__file__).resolve().parent.parent / "Music"
    mp3s = sorted(music_dir.glob("*.mp3"))
    lrcs = sorted(music_dir.glob("*.lrc"))
    extra = [
        p.name for p in sorted(music_dir.iterdir())
        if p.is_file() and p.suffix.lower() not in (".mp3", ".lrc", ".md") and p.name != "automix_metadata.json"
    ]
    unexpected_dirs = [
        p.name for p in sorted(music_dir.iterdir())
        if p.is_dir() and p.name != ".karaoke_stems"
    ]

    errors: list[str] = []

    def check(cond: bool, msg: str) -> None:
        if not cond:
            errors.append(msg)

    check(len(mp3s) >= 27, f"Expected >=27 MP3s, found {len(mp3s)}: {[p.name for p in mp3s]}")
    check([p.stem for p in mp3s] == [p.stem for p in lrcs],
          f"MP3/LRC stem mismatch: mp3={len(mp3s)} lrc={len(lrcs)}")
    check(not extra, f"Unexpected leftover files in Music/: {extra}")
    check(not unexpected_dirs, f"Unexpected directories in Music/: {unexpected_dirs}")

    stems_dir = music_dir / ".karaoke_stems"
    if stems_dir.exists():
        debris: list[str] = []
        for item in stems_dir.rglob("*"):
            if item.name == "_work" or ".tmp" in item.name or item.suffix.lower() == ".wav":
                debris.append(str(item.relative_to(music_dir)))
        check(not debris, f"Leftover karaoke work/wav debris in Music/: {debris}")

    automix_path = music_dir / "automix_metadata.json"
    check(automix_path.is_file(), f"Missing {automix_path}")
    if automix_path.is_file():
        try:
            catalog = json.loads(automix_path.read_text(encoding="utf-8"))
            check(isinstance(catalog, dict), "automix_metadata.json root must be a JSON object")
            if isinstance(catalog, dict):
                mp3_names = {p.name for p in mp3s}
                missing_mir = sorted(mp3_names - set(catalog.keys()))
                extra_mir = sorted(set(catalog.keys()) - mp3_names)
                check(not missing_mir, f"Missing automix_metadata.json entries: {missing_mir}")
                check(not extra_mir, f"Stale automix_metadata.json entries: {extra_mir}")
        except Exception as exc:
            errors.append(f"Failed to parse automix_metadata.json: {exc}")

    for mp3 in mp3s:
        lrc = mp3.with_suffix(".lrc")
        if not lrc.exists():
            errors.append(f"Missing LRC for {mp3.name}")
            continue

        m = mutagen.File(mp3)
        tags = ID3(str(mp3))
        dur_ms = int(round(m.info.length * 1000.0))

        for req_tag in ("TIT2", "TPE1", "TALB", "TDRC", "TCON", "TCOM"):
            frame = tags.get(req_tag)
            check(bool(frame and str(frame.text[0]).strip()), f"{mp3.name} missing {req_tag}")

        rg_gain = [f for f in tags.getall("TXXX") if f.desc == "REPLAYGAIN_TRACK_GAIN"]
        rg_peak = [f for f in tags.getall("TXXX") if f.desc == "REPLAYGAIN_TRACK_PEAK"]
        check(bool(rg_gain and rg_peak), f"{mp3.name} missing ReplayGain TXXX tags")

        apics = [f for k, f in tags.items() if k.startswith("APIC")]
        check(bool(apics), f"{mp3.name} missing APIC cover art")
        w, h = 0, 0
        if apics:
            im = Image.open(io.BytesIO(apics[0].data))
            w, h = im.size
            check(600 <= max(w, h) <= 1024, f"{mp3.name} cover out of spec: {w}x{h}")

        lrc_text = lrc.read_text(encoding="utf-8")
        uslts = [f for k, f in tags.items() if k.startswith("USLT")]
        check(bool(uslts and uslts[0].text.strip() == lrc_text.strip()), f"{mp3.name} USLT != .lrc")

        prev_line_ms = -1
        word_synced_lines = 0
        total_words = 0
        for raw_ln in lrc_text.splitlines():
            lm = LINE_RE.match(raw_ln.strip())
            if not lm:
                continue
            line_ms = to_ms(lm.group(1), lm.group(2), lm.group(3))
            check(line_ms >= prev_line_ms, f"{lrc.name} non-monotonic line time {line_ms} < {prev_line_ms}")
            check(line_ms <= dur_ms, f"{lrc.name} line time {line_ms} > duration {dur_ms}")
            prev_line_ms = line_ms

            body = lm.group(4)
            wmatches = list(WORD_RE.finditer(body))
            if wmatches:
                word_synced_lines += 1
                prev_w = -1
                for wm in wmatches:
                    wms = to_ms(wm.group(1), wm.group(2), wm.group(3))
                    check(wms >= prev_w and wms <= dur_ms, f"{lrc.name} bad word ts {wms} in {raw_ln}")
                    prev_w = wms
                    total_words += 1
                em = END_TAG_RE.search(body)
                check(bool(em), f"{lrc.name} missing trailing end tag on {raw_ln}")
                if em:
                    ems = to_ms(em.group(1), em.group(2), em.group(3))
                    check(ems >= prev_w and ems <= dur_ms + 50, f"{lrc.name} bad line end tag {ems} vs {dur_ms}")

        check(word_synced_lines >= 15 and (total_words >= 45 or len(lrc_text) >= 600),
              f"{lrc.name} insufficient aligned lines/words ({word_synced_lines}/{total_words})")
        if apics and rg_gain:
            print(
                f"VERIFIED: {mp3.name:28s} | {m.info.bitrate//1000}kbps | Art={w}x{h} ({len(apics[0].data)//1024}KB) | "
                f"RG={rg_gain[0].text[0]} | SyncedLines={word_synced_lines} Words={total_words}"
            )

    if errors:
        for err in errors:
            print(f"FAIL: {err}", file=sys.stderr)
        return 1

    print(f"ALL_{len(mp3s)}_TRACKS_VERIFIED=True")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
