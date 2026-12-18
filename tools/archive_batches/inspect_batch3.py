"""Inspect audio specs, EBU R128, iTunes/MusicBrainz covers, writers, and LRCLIB matches for batch 3."""

from __future__ import annotations

import json
import pathlib
import re
import subprocess
import time
import urllib.parse
import urllib.request

from inspect_batch2 import inspect_file

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}

SEARCH_HINTS: dict[str, tuple[str, list[str]]] = {
    "America - A Horse With No Name (Official Audio).mp3": (
        "A Horse With No Name",
        ["America A Horse With No Name"],
    ),
    "Out of Touch.mp3": (
        "Out of Touch",
        ["Daryl Hall & John Oates Out of Touch", "Hall Oates Out of Touch"],
    ),
    "Queen  Bohemian Rhapsody (Official Video Remastered).mp3": (
        "Bohemian Rhapsody",
        ["Queen Bohemian Rhapsody"],
    ),
    "Queen - Don't Stop Me Now (Official Video Remastered 4K).mp3": (
        "Don't Stop Me Now",
        ["Queen Don't Stop Me Now"],
    ),
    "Queen - Father To Son (Official Lyric Video).mp3": (
        "Father to Son",
        ["Queen Father to Son"],
    ),
    "The Cruel Angel's Thesis - Evangelion Finally.mp3": (
        "A Cruel Angel's Thesis",
        ["Yoko Takahashi Cruel Angel's Thesis", "高橋洋子 残酷な天使のテーゼ"],
    ),
    "ゆず表裏一体.mp3": (
        "Hyori Ittai",
        ["Yuzu Hyori Ittai", "ゆず 表裏一体"],
    ),
}


def http_json(url: str, timeout: int = 15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def search_itunes(term: str, limit: int = 6) -> list[dict]:
    try:
        q = urllib.parse.urlencode({"term": term, "media": "music", "entity": "song", "limit": str(limit)})
        data = http_json(f"https://itunes.apple.com/search?{q}")
        return [
            {
                "artist": it.get("artistName"),
                "title": it.get("trackName"),
                "album": it.get("collectionName"),
                "year": str(it.get("releaseDate") or "")[:4],
                "genre": it.get("primaryGenreName"),
                "dur_s": round((it.get("trackTimeMillis") or 0) / 1000.0, 1),
                "art_1200": (it.get("artworkUrl100") or "").replace("100x100bb", "1200x1200bb"),
            }
            for it in data.get("results", [])
        ]
    except Exception as exc:
        return [{"error": str(exc)}]


def search_lrclib(term: str, target_dur: float) -> list[dict]:
    try:
        q = urllib.parse.urlencode({"q": term})
        items = http_json(f"https://lrclib.net/api/search?{q}")
        if not isinstance(items, list):
            return []
        ranked = sorted(
            items,
            key=lambda it: (0 if it.get("syncedLyrics") else 1, abs((it.get("duration") or target_dur) - target_dur)),
        )
        return [
            {
                "id": it.get("id"),
                "artist": it.get("artistName"),
                "title": it.get("trackName"),
                "album": it.get("albumName"),
                "duration": it.get("duration"),
                "dur_diff": round((it.get("duration") or 0) - target_dur, 1),
                "syn_lines": len((it.get("syncedLyrics") or "").splitlines()),
                "syncedLyrics": it.get("syncedLyrics") or "",
                "plainLyrics": it.get("plainLyrics") or "",
            }
            for it in ranked[:6]
        ]
    except Exception as exc:
        return [{"error": str(exc)}]


def main() -> int:
    batch_dir = pathlib.Path("_backup_music_orig/20261116_batch3")
    rows = []
    for item in sorted(batch_dir.iterdir()):
        spec = inspect_file(item)
        stem, queries = SEARCH_HINTS[item.name]
        dur = spec["dur"]
        it_hits: list[dict] = []
        lrc_hits: list[dict] = []
        for qry in queries:
            it_hits.extend(search_itunes(qry))
            lrc_hits.extend(search_lrclib(qry, dur))
            time.sleep(0.15)
        rec = {"clean_stem": stem, "spec": spec, "itunes": it_hits[:8], "lrclib": lrc_hits[:8]}
        rows.append(rec)
        print("=" * 92)
        print(
            f"{item.name} -> {stem} | fmt={spec['format_name']} codec={spec['codec']} "
            f"{spec['sr']}Hz {spec['kbps']}kbps | dur={dur}s | LUFS={spec['lufs']} Peak={spec['peak']}"
        )
        for idx, it in enumerate(it_hits[:5]):
            if "error" not in it:
                print(
                    f"  iTunes[{idx}]: {it['artist']} | {it['title']} | {it['album']} ({it['year']}) "
                    f"| {it['genre']} | {it['dur_s']}s"
                )
        for idx, lrc in enumerate(lrc_hits[:5]):
            if "error" not in lrc:
                head = (lrc["syncedLyrics"] or "").splitlines()[:2]
                print(
                    f"  LRC[{idx}] id={lrc['id']}: {lrc['artist']} - {lrc['title']} "
                    f"| dur={lrc['duration']} diff={lrc['dur_diff']} lines={lrc['syn_lines']} | {head}"
                )

    out_path = pathlib.Path("tools/review_sources/batch3_discovery.json")
    out_path.write_text(json.dumps(rows, ensure_ascii=False, indent=2), encoding="utf-8")
    print("WROTE", out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
