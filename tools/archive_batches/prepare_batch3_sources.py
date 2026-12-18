"""Download 1024x1024 cover art for batch 3 (including CAA check for Yuzu Hyouriittai) and dump LRCLIB texts."""

from __future__ import annotations

import io
import json
import pathlib
import time
import urllib.parse
import urllib.request
from PIL import Image

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}


def http_get(url: str, timeout: int = 20) -> bytes:
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.read()


def http_json(url: str):
    return json.loads(http_get(url).decode("utf-8", errors="replace"))


def save_cover(url: str, out_path: pathlib.Path) -> str:
    raw = http_get(url)
    im = Image.open(io.BytesIO(raw)).convert("RGB")
    w, h = im.size
    side = min(w, h)
    if w != h:
        left = (w - side) // 2
        top = (h - side) // 2
        im = im.crop((left, top, left + side, top + side))
    if im.width != 1024:
        im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
    im.save(out_path, format="JPEG", quality=92, optimize=True)
    return f"OK raw={w}x{h} -> 1024x1024 ({out_path.stat().st_size // 1024}KB)"


def main() -> int:
    data = json.loads(pathlib.Path("tools/review_sources/batch3_discovery.json").read_text(encoding="utf-8"))
    covers_dir = pathlib.Path("tools/review_sources/covers_batch3")
    covers_dir.mkdir(parents=True, exist_ok=True)

    # Check MusicBrainz CAA for Yuzu 表裏一体
    yuzu_caa_url = None
    try:
        q = urllib.parse.urlencode({"query": 'artist:"ゆず" AND "表裏一体"', "fmt": "json", "limit": "5"})
        mb = http_json(f"https://musicbrainz.org/ws/2/release-group?{q}")
        for rg in mb.get("release-groups", []):
            rgid = rg.get("id")
            print("Yuzu MB RG:", rgid, rg.get("title"), rg.get("first-release-date"))
            try:
                caa = http_json(f"https://coverartarchive.org/release-group/{rgid}")
                for img in caa.get("images", []):
                    if img.get("front") and not yuzu_caa_url:
                        yuzu_caa_url = (img.get("thumbnails") or {}).get("1200") or img.get("image")
                        print("  CAA Yuzu front:", yuzu_caa_url)
            except Exception as exc:
                print("  CAA Yuzu none:", exc)
            time.sleep(0.6)
    except Exception as exc:
        print("Yuzu MB err:", exc)

    lrc_dump = {}
    for rec in data:
        stem = rec["clean_stem"]
        it_list = rec["itunes"]
        if stem == "A Horse With No Name":
            art_url = it_list[0]["art_1200"]
        elif stem == "Out of Touch":
            art_url = it_list[1]["art_1200"] if len(it_list) > 1 else it_list[0]["art_1200"]
        elif stem == "Bohemian Rhapsody":
            art_url = it_list[0]["art_1200"]
        elif stem == "Don't Stop Me Now":
            art_url = it_list[0]["art_1200"]
        elif stem == "Father to Son":
            art_url = it_list[1]["art_1200"]
        elif stem == "A Cruel Angel's Thesis":
            art_url = it_list[1]["art_1200"]  # Evangelion Finally!
        elif stem == "Hyori Ittai":
            art_url = yuzu_caa_url or next((x["art_1200"] for x in it_list if x.get("artist") == "YUZU"), it_list[0]["art_1200"])
            stem = "Hyouri Ittai"
        else:
            art_url = it_list[0]["art_1200"]

        cpath = covers_dir / f"{stem}.jpg"
        try:
            res = save_cover(art_url, cpath)
        except Exception as exc:
            res = f"ERR {exc} ({art_url})"
        print(f"Cover [{stem}]: {res} <- {art_url}")

        # Save full LRCLIB texts
        key = "Hyouri Ittai" if rec["clean_stem"] == "Hyori Ittai" else stem
        lrc_dump[key] = [x for x in rec["lrclib"][:5] if x.get("syncedLyrics") or x.get("plainLyrics")]

    out_lrc = pathlib.Path("tools/review_sources/batch3_lrclib_full.json")
    out_lrc.write_text(json.dumps(lrc_dump, ensure_ascii=False, indent=2), encoding="utf-8")
    print("WROTE", out_lrc)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
