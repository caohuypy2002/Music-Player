"""Discover verified metadata, high-res cover art candidates, and LRCLIB lyrics for batch 2."""

from __future__ import annotations

import json
import pathlib
import re
import urllib.parse
import urllib.request

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}

SEARCH_HINTS: dict[str, list[str]] = {
    "_Malice Mizer - Ma Chérie . Ithoshii Kimi e - Romaji Lyrics - English Subtitles.mp3": [
        "Malice Mizer Ma Cherie",
        "Malice Mizer ma cherie",
    ],
    "AC-DC - Thunderstruck (Official Video).mp3": ["AC/DC Thunderstruck"],
    "Beat It.mp3": ["Michael Jackson Beat It"],
    "Blinding Lights.mp3": ["The Weeknd Blinding Lights"],
    "Cruel World.mp3": ["Josh Homme Cruel World", "Willie Nelson Cruel World", "Cruel World Red Dead"],
    "Enter Sandman (Remastered).mp3": ["Metallica Enter Sandman"],
    "Everything.mp3": ["Michael Buble Everything", "Lifehouse Everything"],
    "George Michael - Father Figure (Lyrics).mp3": ["George Michael Father Figure"],
    "Hero - Michael Kiwanuka (Lyric Video) HBO's -Lanterns- Ending Song.mp3": ["Michael Kiwanuka Hero"],
    "Love Dramatic.mp3": ["Masayuki Suzuki Love Dramatic", "ラブ・ドラマティック 鈴木雅之"],
    "Love Grows (Where My Rosemary Goes).mp3": ["Edison Lighthouse Love Grows"],
    "Michael Jackson - Smooth Criminal (lyrics).mp3": ["Michael Jackson Smooth Criminal"],
    "Petite Meller ft Oslo Green  Watson (from the Netflix series Cyberpunk- Edgerunners 2)..mp3": [
        "Petite Meller Watson",
        "Oslo Green Watson",
    ],
    "Prince Royce - Corazón Sin Cara (Letra).mp3": ["Prince Royce Corazon Sin Cara"],
    "Ride It.mp3": ["Jay Sean Ride It"],
    "The Weeknd - Out Of Time (Audio).mp3": ["The Weeknd Out of Time"],
    "USO-SID - Fullmetal Alchemist Brotherhood ED 1.mp3": ["SID Uso", "シド 嘘"],
}


def http_json(url: str, timeout: int = 15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def search_itunes(term: str, limit: int = 5) -> list[dict]:
    try:
        q = urllib.parse.urlencode({"term": term, "media": "music", "entity": "song", "limit": str(limit)})
        data = http_json(f"https://itunes.apple.com/search?{q}")
        out = []
        for it in data.get("results", []):
            art = it.get("artworkUrl100") or ""
            out.append({
                "artist": it.get("artistName"),
                "title": it.get("trackName"),
                "album": it.get("collectionName"),
                "year": str(it.get("releaseDate") or "")[:4],
                "genre": it.get("primaryGenreName"),
                "dur_s": round((it.get("trackTimeMillis") or 0) / 1000.0, 1),
                "track_num": f"{it.get('trackNumber')}/{it.get('trackCount')}" if it.get("trackNumber") and it.get("trackCount") else None,
                "art_1200": art.replace("100x100bb", "1200x1200bb") if art else None,
            })
        return out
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
            key=lambda it: (
                0 if it.get("syncedLyrics") else 1,
                abs((it.get("duration") or target_dur) - target_dur),
            ),
        )
        out = []
        for it in ranked[:5]:
            syn = it.get("syncedLyrics") or ""
            pln = it.get("plainLyrics") or ""
            out.append({
                "id": it.get("id"),
                "artist": it.get("artistName"),
                "title": it.get("trackName"),
                "album": it.get("albumName"),
                "duration": it.get("duration"),
                "dur_diff": round((it.get("duration") or 0) - target_dur, 1),
                "synced_lines": len(syn.splitlines()) if syn else 0,
                "plain_lines": len(pln.splitlines()) if pln else 0,
                "synced_sample": syn.splitlines()[:4],
                "plain_sample": pln.splitlines()[:4],
                "syncedLyrics": syn,
                "plainLyrics": pln,
            })
        return out
    except Exception as exc:
        return [{"error": str(exc)}]


def search_musicbrainz(term: str) -> list[dict]:
    try:
        q = urllib.parse.urlencode({"query": term, "fmt": "json", "limit": "5"})
        data = http_json(f"https://musicbrainz.org/ws/2/recording?{q}")
        out = []
        for rec in data.get("recordings", []):
            credits = ", ".join(c.get("name", "") for c in rec.get("artist-credit", []) if isinstance(c, dict))
            rels = rec.get("releases") or []
            rel0 = rels[0] if rels else {}
            out.append({
                "mbid": rec.get("id"),
                "title": rec.get("title"),
                "artist": credits,
                "dur_s": round((rec.get("length") or 0) / 1000.0, 1) if rec.get("length") else None,
                "release": rel0.get("title"),
                "release_id": rel0.get("id"),
                "date": rel0.get("date"),
            })
        return out
    except Exception as exc:
        return [{"error": str(exc)}]


def main() -> int:
    inspect_rows = json.loads(pathlib.Path("tools/review_sources/batch2_inspect.json").read_text(encoding="utf-8"))
    report = []
    for row in inspect_rows:
        fname = row["name"]
        dur = row["dur"]
        queries = SEARCH_HINTS.get(fname, [pathlib.Path(fname).stem])
        it_hits: list[dict] = []
        lrc_hits: list[dict] = []
        mb_hits: list[dict] = []
        for qry in queries:
            it_hits.extend(search_itunes(qry, limit=4))
            lrc_hits.extend(search_lrclib(qry, dur))
        mb_hits = search_musicbrainz(queries[0])

        rec = {
            "file": fname,
            "local_dur": dur,
            "queries": queries,
            "itunes": it_hits[:6],
            "musicbrainz": mb_hits[:4],
            "lrclib": lrc_hits[:6],
        }
        report.append(rec)

        best_it = next((x for x in it_hits if isinstance(x, dict) and x.get("title")), {})
        best_lrc = next((x for x in lrc_hits if isinstance(x, dict) and (x.get("synced_lines") or x.get("plain_lines"))), {})
        print(
            f"{fname[:48]:48s} | local={dur:6.1f}s | "
            f"iTunes={best_it.get('artist')} - {best_it.get('title')} ({best_it.get('dur_s')}s, {best_it.get('year')}) art={'Y' if best_it.get('art_1200') else 'N'} | "
            f"LRC dur={best_lrc.get('duration')} diff={best_lrc.get('dur_diff')} syn={best_lrc.get('synced_lines')} pln={best_lrc.get('plain_lines')}"
        )

    out_path = pathlib.Path("tools/review_sources/batch2_discovery.json")
    out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("WROTE", out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
