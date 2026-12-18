"""Compare local .lrc vs LRCLIB lyrics and find exact high-res cover art candidates for each track."""

from __future__ import annotations

import json
import pathlib
import re
import urllib.parse
import urllib.request
import mutagen

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}

INLINE_TAG_RE = re.compile(r"[<\[]\d{1,2}:\d{2}(?:\.\d{1,3})?[>\]]")


def http_json(url: str, timeout: int = 15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def strip_tags(lrc_text: str) -> list[str]:
    out = []
    for raw in lrc_text.splitlines():
        s = raw.strip()
        if not s or re.match(r"^\[(ti|ar|al|by|offset|re|ve|length):", s, re.I):
            continue
        cleaned = re.sub(r"([^\s<>\[\]])(?:[<\[]\d{1,2}:\d{2}(?:\.\d{1,3})?[>\]])+(?=[^\s<>\[\]])", r"\1", s)
        cleaned = INLINE_TAG_RE.sub(" ", cleaned)
        cleaned = re.sub(r"\s+", " ", cleaned).strip()
        if cleaned:
            out.append(cleaned)
    return out


def fetch_lrclib_best(artist: str, title: str, album: str, dur: float) -> dict | None:
    params = urllib.parse.urlencode({
        "artist_name": artist,
        "track_name": title,
        "album_name": album,
        "duration": str(int(round(dur))),
    })
    try:
        return http_json(f"https://lrclib.net/api/get?{params}")
    except Exception:
        pass
    try:
        items = http_json(f"https://lrclib.net/api/search?{urllib.parse.urlencode({'q': f'{artist} {title}'})}")
        if isinstance(items, list) and items:
            items.sort(key=lambda it: (
                0 if it.get("syncedLyrics") else 1,
                abs((it.get("duration") or dur) - dur),
            ))
            return items[0]
    except Exception:
        pass
    return None


def search_itunes_covers(artist: str, title: str, album: str) -> list[dict]:
    hits = []
    for query_str in (f"{artist} {album} {title}", f"{artist} {title}"):
        try:
            q = urllib.parse.urlencode({"term": query_str, "media": "music", "entity": "song", "limit": "5"})
            data = http_json(f"https://itunes.apple.com/search?{q}")
            for it in data.get("results", []):
                art = it.get("artworkUrl100")
                if art:
                    hits.append({
                        "track": it.get("trackName"),
                        "artist": it.get("artistName"),
                        "album": it.get("collectionName"),
                        "year": str(it.get("releaseDate", ""))[:4],
                        "art_1200": art.replace("100x100bb", "1200x1200bb"),
                    })
            if hits:
                break
        except Exception:
            pass
    return hits[:4]


def main() -> int:
    out_dir = pathlib.Path("tools") / "review_sources"
    out_dir.mkdir(parents=True, exist_ok=True)
    summary = []
    for mp3 in sorted(pathlib.Path("Music").glob("*.mp3")):
        m = mutagen.File(mp3)
        tags = m.tags or {}
        gt = lambda k: str(tags[k].text[0]).strip() if k in tags and hasattr(tags[k], "text") and tags[k].text else ""
        title, artist, album = gt("TIT2") or mp3.stem, gt("TPE1"), gt("TALB")
        lrc_file = mp3.with_suffix(".lrc")
        local_plain = strip_tags(lrc_file.read_text(encoding="utf-8", errors="replace")) if lrc_file.exists() else []
        lrc_item = fetch_lrclib_best(artist, title, album, m.info.length)
        lrclib_synced = (lrc_item or {}).get("syncedLyrics") or ""
        lrclib_plain = strip_tags(lrclib_synced) if lrclib_synced else ((lrc_item or {}).get("plainLyrics") or "").splitlines()
        covers = search_itunes_covers(artist, title, album)
        rec = {
            "file": mp3.name,
            "title": title,
            "artist": artist,
            "album": album,
            "year": gt("TDRC") or gt("TYER"),
            "genre": gt("TCON"),
            "duration": round(m.info.length, 2),
            "local_lines": local_plain,
            "lrclib_lines": lrclib_plain,
            "lrclib_synced_raw": lrclib_synced,
            "itunes_covers": covers,
        }
        summary.append(rec)
        print(f"{mp3.name}: local={len(local_plain)} lines | lrclib={len(lrclib_plain)} lines | top_cover={(covers[0]['album'] + ' ' + covers[0]['year']) if covers else 'NONE'}")
    (out_dir / "track_sources.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False), encoding="utf-8")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
