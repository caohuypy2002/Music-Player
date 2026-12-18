"""Audit all tracks in Music/: audio stream specs, EBU R128 loudness, fpcalc, LRCLIB & artwork checks."""

from __future__ import annotations

import json
import os
import pathlib
import re
import subprocess
import urllib.parse
import urllib.request
import mutagen

from media_common import build_tool_env

TOOLS, ENV = build_tool_env()

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}


def http_json(url: str, timeout: int = 12):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def run_tool(cmd: list[str]) -> subprocess.CompletedProcess[str]:
    exe = TOOLS.get(cmd[0], cmd[0])
    return subprocess.run([exe, *cmd[1:]], env=ENV, text=True, capture_output=True)


def measure_loudness(mp3: pathlib.Path) -> tuple[float | None, float | None]:
    proc = run_tool([
        "ffmpeg", "-hide_banner", "-nostats", "-i", str(mp3),
        "-af", "ebur128=peak=true", "-f", "null", "-",
    ])
    combined = proc.stderr + "\n" + proc.stdout
    lufs_m = re.findall(r"I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", combined)
    peak_m = re.findall(r"Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", combined)
    lufs = float(lufs_m[-1]) if lufs_m else None
    peak = float(peak_m[-1]) if peak_m else None
    return lufs, peak


def query_lrclib(artist: str, title: str, album: str, duration_sec: int) -> dict | None:
    params = urllib.parse.urlencode({
        "artist_name": artist,
        "track_name": title,
        "album_name": album,
        "duration": str(duration_sec),
    })
    try:
        return http_json(f"https://lrclib.net/api/get?{params}")
    except Exception:
        pass
    try:
        q = urllib.parse.urlencode({"q": f"{artist} {title}"})
        items = http_json(f"https://lrclib.net/api/search?{q}")
        if isinstance(items, list) and items:
            items.sort(key=lambda it: (
                0 if it.get("syncedLyrics") else 1,
                abs((it.get("duration") or duration_sec) - duration_sec),
            ))
            return items[0]
    except Exception:
        pass
    return None


def query_itunes_art(artist: str, title: str) -> tuple[str | None, str | None, str | None]:
    try:
        q = urllib.parse.urlencode({"term": f"{artist} {title}", "media": "music", "entity": "song", "limit": "5"})
        data = http_json(f"https://itunes.apple.com/search?{q}")
        for item in data.get("results", []):
            art = item.get("artworkUrl100")
            if art:
                hires = art.replace("100x100bb", "1200x1200bb")
                return hires, item.get("collectionName"), str(item.get("releaseDate", ""))[:4]
    except Exception:
        pass
    return None, None, None


def main() -> int:
    print("uv:", run_tool(["uv", "--version"]).stdout.strip())
    print("fpcalc:", run_tool(["fpcalc", "-version"]).stdout.strip())
    print("ffmpeg:", (run_tool(["ffmpeg", "-version"]).stdout.splitlines() or ["?"])[0])

    results = []
    for mp3 in sorted(pathlib.Path("Music").glob("*.mp3")):
        m = mutagen.File(mp3)
        tags = m.tags or {}
        def gt(k):
            v = tags.get(k)
            return str(v.text[0]).strip() if v and hasattr(v, "text") and v.text else ""

        title = gt("TIT2") or mp3.stem
        artist = gt("TPE1") or ""
        album = gt("TALB") or ""
        dur = m.info.length

        lufs, peak = measure_loudness(mp3)
        lrc_item = query_lrclib(artist, title, album, int(round(dur)))
        itunes_art, it_alb, it_yr = query_itunes_art(artist, title)

        lrc_path = mp3.with_suffix(".lrc")
        local_lines = len(lrc_path.read_text(encoding="utf-8", errors="replace").splitlines()) if lrc_path.exists() else 0

        rec = {
            "file": mp3.name,
            "title": title,
            "artist": artist,
            "album": album,
            "bitrate_kbps": m.info.bitrate // 1000,
            "sample_rate": m.info.sample_rate,
            "duration_sec": round(dur, 2),
            "lufs": lufs,
            "true_peak_dbfs": peak,
            "local_lrc_lines": local_lines,
            "lrclib_duration": lrc_item.get("duration") if lrc_item else None,
            "lrclib_has_synced": bool(lrc_item and lrc_item.get("syncedLyrics")),
            "lrclib_has_plain": bool(lrc_item and lrc_item.get("plainLyrics")),
            "lrclib_synced_lines": len((lrc_item.get("syncedLyrics") or "").splitlines()) if lrc_item else 0,
            "itunes_art_1200": itunes_art,
            "itunes_album": it_alb,
            "itunes_year": it_yr,
        }
        results.append(rec)
        print(
            f"{mp3.name} | {dur:.1f}s | LUFS={lufs} Peak={peak} | "
            f"LRCLIB dur={rec['lrclib_duration']} synced_lines={rec['lrclib_synced_lines']} | "
            f"iTunesArt={'YES' if itunes_art else 'NO'} ({it_alb}, {it_yr})"
        )

    out_path = pathlib.Path("tools") / "audit_report.json"
    out_path.write_text(json.dumps(results, indent=2, ensure_ascii=False), encoding="utf-8")
    print("WROTE", out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
