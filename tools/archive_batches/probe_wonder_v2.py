"""Probe LRCLIB 153s entries and vocal stem RMS contour for The Wonder of You (Official Audio)."""

from __future__ import annotations

import json
import pathlib
import urllib.parse
import urllib.request
import numpy as np
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parent.parent
STEM_WAV = ROOT / "tools" / "stems" / "vocals16k" / "The Wonder of You (Official Audio).wav"
HEADERS = {"User-Agent": "MusicPlayerStudio/1.0"}


def main() -> int:
    q = urllib.parse.urlencode({"q": "Elvis Presley The Wonder of You"})
    req = urllib.request.Request(f"https://lrclib.net/api/search?{q}", headers=HEADERS)
    with urllib.request.urlopen(req, timeout=15) as resp:
        items = json.loads(resp.read().decode("utf-8", errors="replace"))

    print("=== LRCLIB MATCHES NEAR 153s ===")
    for it in items:
        dur = it.get("duration") or 0
        if it.get("syncedLyrics") and 146 <= dur <= 160:
            print(f"ID={it['id']} | dur={dur} | artist={it['artistName']} | album={it['albumName']}")
            print(it["syncedLyrics"])
            print("-" * 60)

    wav, sr = sf.read(str(STEM_WAV), dtype="float32")
    if wav.ndim > 1:
        wav = np.mean(wav, axis=1)
    hop = int(sr * 0.5)
    print("=== VOCAL STEM RMS BRIDGE & OUTRO (86..152s) ===")
    for idx in range(172, len(wav) // hop):
        seg = wav[idx * hop : (idx + 1) * hop]
        rms = float(np.sqrt(np.mean(seg ** 2) + 1e-12))
        t = idx * 0.5
        if rms > 0.015 or (94 <= t <= 119) or (134 <= t <= 152):
            print(f"  t={t:5.1f}s ({int(t//60):02d}:{t%60:04.1f}) rms={rms:.4f}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
