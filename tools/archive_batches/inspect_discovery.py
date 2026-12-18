"""Print candidate comparison for batch 2 iTunes, MusicBrainz + CAA covers, and LRCLIB hits."""

from __future__ import annotations

import json
import pathlib
import urllib.parse
import urllib.request

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}


def check_url_status(url: str) -> str:
    try:
        req = urllib.request.Request(url, headers=HEADERS, method="HEAD")
        with urllib.request.urlopen(req, timeout=10) as resp:
            return f"{resp.status} -> {resp.geturl()}"
    except Exception as exc:
        return f"ERR:{exc}"


def search_itunes_all(term: str) -> list[dict]:
    q = urllib.parse.urlencode({"term": term, "media": "music", "entity": "song", "limit": "8"})
    req = urllib.request.Request(f"https://itunes.apple.com/search?{q}", headers=HEADERS)
    with urllib.request.urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode("utf-8", errors="replace"))
    return data.get("results", [])


def main() -> int:
    data = json.loads(pathlib.Path("tools/review_sources/batch2_discovery.json").read_text(encoding="utf-8"))
    for rec in data:
        print("=" * 100)
        print(f"FILE: {rec['file']} (local_dur={rec['local_dur']}s)")
        print("  iTunes:")
        for idx, it in enumerate(rec["itunes"]):
            if "error" in it:
                continue
            print(f"    [{idx}] {it.get('artist')} | {it.get('title')} | alb={it.get('album')} | yr={it.get('year')} | genre={it.get('genre')} | dur={it.get('dur_s')}s | trk={it.get('track_num')} | art={it.get('art_1200')}")
        print("  MusicBrainz:")
        for idx, mb in enumerate(rec["musicbrainz"]):
            if "error" in mb:
                continue
            print(f"    [{idx}] {mb.get('artist')} | {mb.get('title')} | rel={mb.get('release')} ({mb.get('date')}) | dur={mb.get('dur_s')}s | rel_id={mb.get('release_id')}")
        print("  LRCLIB:")
        for idx, lrc in enumerate(rec["lrclib"]):
            if "error" in lrc:
                continue
            print(f"    [{idx}] id={lrc.get('id')} | {lrc.get('artist')} - {lrc.get('title')} ({lrc.get('album')}) | dur={lrc.get('duration')} diff={lrc.get('dur_diff')} | syn={lrc.get('synced_lines')} pln={lrc.get('plain_lines')}")
            if lrc.get("synced_sample"):
                print("         syn[0..3]:", lrc["synced_sample"][:3])
            elif lrc.get("plain_sample"):
                print("         pln[0..3]:", lrc["plain_sample"][:3])

    print("=" * 100)
    print("EXTRA CHECKS:")
    for term in ("The Weeknd Blinding Lights", "Malice Mizer Merceilles", "Malice Mizer Bara no Seidou"):
        hits = search_itunes_all(term)
        print(f"iTunes extra '{term}': {len(hits)} hits")
        for it in hits[:4]:
            print("  ", it.get("artistName"), "|", it.get("trackName"), "|", it.get("collectionName"), "|", str(it.get("releaseDate", ""))[:4], "|", round((it.get("trackTimeMillis") or 0)/1000, 1), "|", (it.get("artworkUrl100") or "").replace("100x100bb", "1200x1200bb"))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
