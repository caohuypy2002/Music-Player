"""Summarize LRCLIB candidates for batch 2 and upgrade Father Figure cover if Faith Deluxe is 1200x1200."""

from __future__ import annotations

import io
import json
import pathlib
import urllib.request
from PIL import Image

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0"}


def main() -> int:
    # Check Faith Deluxe Edition cover for Father Figure
    ff_url = "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/f0/e2/e8/f0e2e819-a99c-218f-4e55-f61a684b3b76/884977920536.jpg/1200x1200bb.jpg"
    try:
        raw = urllib.request.urlopen(urllib.request.Request(ff_url, headers=HEADERS), timeout=15).read()
        im = Image.open(io.BytesIO(raw)).convert("RGB")
        print(f"Father Figure Deluxe raw size: {im.size}")
        if im.width >= 1024:
            im = im.resize((1024, 1024), Image.Resampling.LANCZOS)
            out_p = pathlib.Path("tools/review_sources/covers_batch2/Father Figure.jpg")
            im.save(out_p, format="JPEG", quality=92, optimize=True)
            print("Upgraded Father Figure cover -> 1024x1024 from native", im.size)
    except Exception as exc:
        print("Father Figure upgrade check err:", exc)

    data = json.loads(pathlib.Path("tools/review_sources/batch2_lrclib_full.json").read_text(encoding="utf-8"))
    for stem, entries in data.items():
        print(f"\n=== {stem} ===")
        for entry in entries:
            syn = (entry.get("syncedLyrics") or "").splitlines()
            print(f"  id={entry.get('id')} dur={entry.get('duration')} lines={len(syn)} alb={entry.get('album')}")
            if syn:
                print("    head:", syn[:3])
                print("    tail:", syn[-2:])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
