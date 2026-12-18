"""Query MusicBrainz works/relations to look up verified songwriter/composer credits for batch 2 tracks."""

from __future__ import annotations

import json
import pathlib
import time
import urllib.parse
import urllib.request

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}

SONGS = [
    ("Beat It", "Michael Jackson", "Beat It"),
    ("Blinding Lights", "The Weeknd", "Blinding Lights"),
    ("Corazón Sin Cara", "Prince Royce", "Corazon Sin Cara"),
    ("Cruel World", "Josh Homme", "Cruel World"),
    ("Enter Sandman", "Metallica", "Enter Sandman"),
    ("Everything", "Michael Bublé", "Everything"),
    ("Father Figure", "George Michael", "Father Figure"),
    ("Hero", "Michael Kiwanuka", "Hero"),
    ("Love Dramatic", "鈴木雅之", "ラブ・ドラマティック"),
    ("Love Grows (Where My Rosemary Goes)", "Edison Lighthouse", "Love Grows"),
    ("Ma Chérie", "MALICE MIZER", "ma cherie"),
    ("Out of Time", "The Weeknd", "Out of Time"),
    ("Ride It", "Jay Sean", "Ride It"),
    ("Smooth Criminal", "Michael Jackson", "Smooth Criminal"),
    ("Thunderstruck", "AC/DC", "Thunderstruck"),
    ("Uso", "シド", "嘘"),
    ("Watson", "Petite Meller", "Watson"),
]


def http_json(url: str):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=15) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def main() -> int:
    results = {}
    for key, artist, title in SONGS:
        try:
            q = urllib.parse.urlencode({"query": f'work:"{title}" AND artist:"{artist}"', "fmt": "json", "limit": "3"})
            data = http_json(f"https://musicbrainz.org/ws/2/work?{q}")
            works = data.get("works") or []
            if not works:
                q = urllib.parse.urlencode({"query": f"{artist} {title}", "fmt": "json", "limit": "3"})
                works = http_json(f"https://musicbrainz.org/ws/2/work?{q}").get("works") or []
            rels = []
            for w in works[:2]:
                for r in w.get("relations") or []:
                    if r.get("type") in ("composer", "lyricist", "writer"):
                        nm = (r.get("artist") or {}).get("name")
                        if nm and nm not in rels:
                            rels.append(nm)
            results[key] = {"work_title": works[0].get("title") if works else None, "writers": rels}
            print(f"{key:36s} -> {', '.join(rels) if rels else 'NONE'}")
        except Exception as exc:
            results[key] = {"error": str(exc)}
            print(f"{key:36s} -> ERR {exc}")
        time.sleep(0.55)

    pathlib.Path("tools/review_sources/batch2_composers.json").write_text(
        json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
