"""Check MusicBrainz/CoverArtArchive for Malice Mizer cover, Composer/Album candidates, and MMS_FA dict."""

from __future__ import annotations

import json
import pathlib
import urllib.parse
import urllib.request
import torchaudio

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}


def http_json(url: str, timeout: int = 15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def main() -> int:
    print("MMS_FA dict:", torchaudio.pipelines.MMS_FA.get_dict())
    for pkg in ("uroman", "pykakasi", "cutlet", "unidecode", "romkan"):
        try:
            __import__(pkg)
            print("Installed:", pkg)
        except ImportError:
            print("Not installed:", pkg)

    print("\n--- MusicBrainz Release Group search: MALICE MIZER ma cherie ---")
    try:
        q = urllib.parse.urlencode({"query": 'artist:"MALICE MIZER" AND "ma cherie"', "fmt": "json", "limit": "10"})
        data = http_json(f"https://musicbrainz.org/ws/2/release-group?{q}")
        for rg in data.get("release-groups", []):
            rgid = rg.get("id")
            print("RG:", rgid, rg.get("title"), rg.get("first-release-date"), rg.get("primary-type"))
            try:
                caa = http_json(f"https://coverartarchive.org/release-group/{rgid}")
                for img in caa.get("images", []):
                    print("  CAA image:", img.get("front"), img.get("image"), img.get("thumbnails"))
            except Exception as exc:
                print("  CAA none:", exc)
    except Exception as exc:
        print("MB RG err:", exc)

    print("\n--- MusicBrainz Release search: MALICE MIZER ma cherie ---")
    try:
        q = urllib.parse.urlencode({"query": "malice mizer ma cherie", "fmt": "json", "limit": "10"})
        data = http_json(f"https://musicbrainz.org/ws/2/release?{q}")
        for rel in data.get("releases", []):
            rid = rel.get("id")
            print("REL:", rid, rel.get("title"), rel.get("date"))
            try:
                caa = http_json(f"https://coverartarchive.org/release/{rid}")
                for img in caa.get("images", []):
                    print("  CAA rel img:", img.get("front"), img.get("image"))
            except Exception:
                pass
    except Exception as exc:
        print("MB REL err:", exc)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
