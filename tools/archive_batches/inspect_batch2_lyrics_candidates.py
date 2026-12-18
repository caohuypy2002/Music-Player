"""Download candidate covers for batch 2 and dump top LRCLIB lyric candidates + track credits for verification."""

from __future__ import annotations

import io
import json
import pathlib
import time
import urllib.parse
import urllib.request
from PIL import Image

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}

TRACK_CANDIDATES = {
    "Beat It": {
        "itunes_idx": 0,
        "lrc_ids": [17616727, 11664916, 1123345],
        "mb_query": 'recording:"Beat It" AND artist:"Michael Jackson"',
    },
    "Blinding Lights": {
        "itunes_idx": None,  # choose solo After Hours below
        "lrc_ids": [33892270, 26334151, 36231727],
        "mb_query": 'recording:"Blinding Lights" AND artist:"The Weeknd"',
    },
    "Corazón Sin Cara": {
        "itunes_idx": 0,
        "lrc_ids": [8985520, 35290535, 39952119],
        "mb_query": 'recording:"Corazon Sin Cara" AND artist:"Prince Royce"',
    },
    "Cruel World": {
        "itunes_idx": 0,
        "lrc_ids": [26439416, 978056],
        "mb_query": 'recording:"Cruel World" AND artist:"Josh Homme"',
    },
    "Enter Sandman": {
        "itunes_idx": 3,  # Remastered 1991
        "lrc_ids": [27249256, 34401764],
        "mb_query": 'recording:"Enter Sandman" AND artist:"Metallica"',
    },
    "Everything": {
        "itunes_idx": 0,
        "lrc_ids": [21085392, 25298774],
        "mb_query": 'recording:"Everything" AND artist:"Michael Buble"',
    },
    "Father Figure": {
        "itunes_idx": 2,  # Faith (1987) 336.7s
        "lrc_ids": [13471505, 39352119, 3668847],
        "mb_query": 'recording:"Father Figure" AND artist:"George Michael"',
    },
    "Hero": {
        "itunes_idx": 0,
        "lrc_ids": [15941008, 1597452],
        "mb_query": 'recording:"Hero" AND artist:"Michael Kiwanuka"',
    },
    "Love Dramatic": {
        "itunes_idx": 0,
        "lrc_ids": [15812976, 9286735, 27691964],
        "mb_query": 'recording:"Love Dramatic" AND artist:"Masayuki Suzuki"',
    },
    "Love Grows (Where My Rosemary Goes)": {
        "itunes_idx": 2,  # Love Grows album or [0]
        "lrc_ids": [14367535, 16076090],
        "mb_query": 'recording:"Love Grows" AND artist:"Edison Lighthouse"',
    },
    "Ma Chérie": {
        "cover_override": "https://coverartarchive.org/release/041d34d2-d458-4df4-b4f1-057d5f87ecd8/21937028068-1200.jpg",
        "lrc_ids": [36044743, 34073950, 39194205],
        "mb_query": 'recording:"ma cherie" AND artist:"MALICE MIZER"',
    },
    "Out of Time": {
        "itunes_idx": 0,
        "lrc_ids": [8837912, 9080617, 30887827],
        "mb_query": 'recording:"Out of Time" AND artist:"The Weeknd"',
    },
    "Ride It": {
        "itunes_idx": 0,
        "lrc_ids": [12109069, 7141576, 14974600],
        "mb_query": 'recording:"Ride It" AND artist:"Jay Sean"',
    },
    "Smooth Criminal": {
        "itunes_idx": 2,  # Bad (1987)
        "lrc_ids": [20057411, 25416458, 24004671],
        "mb_query": 'recording:"Smooth Criminal" AND artist:"Michael Jackson"',
    },
    "Thunderstruck": {
        "itunes_idx": 3,  # The Razors Edge (1990) 292.3s
        "lrc_ids": [32782314, 8062144, 33691344],
        "mb_query": 'recording:"Thunderstruck" AND artist:"AC/DC"',
    },
    "Uso": {
        "itunes_idx": 0,
        "lrc_ids": [15798454, 15574433, 23733476],
        "mb_query": 'recording:"Uso" AND artist:"SID"',
    },
    "Watson": {
        "itunes_idx": 0,
        "lrc_ids": [39825010, 39626994, 40023498],
        "mb_query": 'recording:"Watson" AND artist:"Petite Meller"',
    },
}


def http_get(url: str, timeout: int = 20) -> bytes:
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def http_json(url: str):
    return json.loads(http_get(url).decode("utf-8", errors="replace"))


def main() -> int:
    covers_dir = pathlib.Path("tools/review_sources/covers_batch2")
    covers_dir.mkdir(parents=True, exist_ok=True)
    discovery = json.loads(pathlib.Path("tools/review_sources/batch2_discovery.json").read_text(encoding="utf-8"))

    # Map clean stem -> discovery entry
    by_stem = {}
    stem_map = {
        "_Malice Mizer - Ma Chérie . Ithoshii Kimi e - Romaji Lyrics - English Subtitles.mp3": "Ma Chérie",
        "AC-DC - Thunderstruck (Official Video).mp3": "Thunderstruck",
        "Beat It.mp3": "Beat It",
        "Blinding Lights.mp3": "Blinding Lights",
        "Cruel World.mp3": "Cruel World",
        "Enter Sandman (Remastered).mp3": "Enter Sandman",
        "Everything.mp3": "Everything",
        "George Michael - Father Figure (Lyrics).mp3": "Father Figure",
        "Hero - Michael Kiwanuka (Lyric Video) HBO's -Lanterns- Ending Song.mp3": "Hero",
        "Love Dramatic.mp3": "Love Dramatic",
        "Love Grows (Where My Rosemary Goes).mp3": "Love Grows (Where My Rosemary Goes)",
        "Michael Jackson - Smooth Criminal (lyrics).mp3": "Smooth Criminal",
        "Petite Meller ft Oslo Green  Watson (from the Netflix series Cyberpunk- Edgerunners 2)..mp3": "Watson",
        "Prince Royce - Corazón Sin Cara (Letra).mp3": "Corazón Sin Cara",
        "Ride It.mp3": "Ride It",
        "The Weeknd - Out Of Time (Audio).mp3": "Out of Time",
        "USO-SID - Fullmetal Alchemist Brotherhood ED 1.mp3": "Uso",
    }
    for row in discovery:
        by_stem[stem_map[row["file"]]] = row

    lrc_dump = {}
    cover_report = []

    for stem, cfg in TRACK_CANDIDATES.items():
        art_url = cfg.get("cover_override")
        if not art_url:
            if stem == "Blinding Lights":
                art_url = "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/6f/bc/e6/6fbce6c4-c38c-72d8-4fd0-66cfff32f679/20UMGIM12176.rgb.jpg/1200x1200bb.jpg"
            else:
                it_list = by_stem[stem]["itunes"]
                art_url = it_list[cfg["itunes_idx"]]["art_1200"]

        cover_path = covers_dir / f"{stem}.jpg"
        try:
            raw = http_get(art_url)
            im = Image.open(io.BytesIO(raw)).convert("RGB")
            w, h = im.size
            # Center crop to square if slightly non-square, resize to max 1024x1024 cleanly
            side = min(w, h)
            if w != h:
                left = (w - side) // 2
                top = (h - side) // 2
                im = im.crop((left, top, left + side, top + side))
            if im.width != 1024:
                im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
            im.save(cover_path, format="JPEG", quality=92, optimize=True)
            cover_info = f"OK raw={w}x{h} -> saved 1024x1024 ({cover_path.stat().st_size // 1024}KB)"
        except Exception as exc:
            cover_info = f"ERR {exc} ({art_url})"
        cover_report.append((stem, cover_info))
        print(f"Cover [{stem}]: {cover_info}")

        # Fetch full LRCLIB texts for candidate IDs
        lrc_entries = []
        for lid in cfg["lrc_ids"]:
            try:
                obj = http_json(f"https://lrclib.net/api/get/{lid}")
                lrc_entries.append({
                    "id": lid,
                    "artist": obj.get("artistName"),
                    "track": obj.get("trackName"),
                    "album": obj.get("albumName"),
                    "duration": obj.get("duration"),
                    "syncedLyrics": obj.get("syncedLyrics") or "",
                    "plainLyrics": obj.get("plainLyrics") or "",
                })
            except Exception as exc:
                lrc_entries.append({"id": lid, "error": str(exc)})
        lrc_dump[stem] = lrc_entries
        time.sleep(0.15)

    out_json = pathlib.Path("tools/review_sources/batch2_lrclib_full.json")
    out_json.write_text(json.dumps(lrc_dump, ensure_ascii=False, indent=2), encoding="utf-8")
    print("WROTE", out_json)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
