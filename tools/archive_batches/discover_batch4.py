"""Discover iTunes/LRCLIB metadata + Demucs vocal stem + Whisper VI timings for Batch 4."""

from __future__ import annotations

import json
import pathlib
import subprocess
import sys
import urllib.parse
import urllib.request

import numpy as np
import soundfile as sf

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env

ROOT = pathlib.Path(__file__).resolve().parent.parent
HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}


def http_json(url: str, timeout: int = 15):
    req = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8", errors="replace"))


def search_itunes(term: str, country: str | None = None, limit: int = 5) -> list[dict]:
    try:
        params = {"term": term, "media": "music", "entity": "song", "limit": str(limit)}
        if country:
            params["country"] = country
        q = urllib.parse.urlencode(params)
        data = http_json(f"https://itunes.apple.com/search?{q}")
        out = []
        for it in data.get("results", []):
            art = it.get("artworkUrl100") or ""
            out.append({
                "artist": it.get("artistName"),
                "title": it.get("trackName"),
                "album": it.get("collectionName"),
                "year": str(it.get("releaseDate") or "")[:4],
                "release_date": it.get("releaseDate"),
                "genre": it.get("primaryGenreName"),
                "dur_s": round((it.get("trackTimeMillis") or 0) / 1000.0, 2),
                "track_num": f"{it.get('trackNumber')}/{it.get('trackCount')}"
                if it.get("trackNumber") and it.get("trackCount")
                else None,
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
            out.append({
                "id": it.get("id"),
                "artist": it.get("artistName"),
                "title": it.get("trackName"),
                "album": it.get("albumName"),
                "duration": it.get("duration"),
                "syncedLyrics": it.get("syncedLyrics") or "",
                "plainLyrics": it.get("plainLyrics") or "",
            })
        return out
    except Exception as exc:
        return [{"error": str(exc)}]


def fmt_ts(sec: float) -> str:
    m = int(sec // 60)
    s = sec - m * 60
    return f"{m:02d}:{s:05.2f}"


def main() -> int:
    tools, env = build_tool_env()
    py = (ROOT / ".venv_audio" / "Scripts" / "python.exe").resolve()
    ffmpeg = tools["ffmpeg"]

    mp3_path = ROOT / "Music" / "Như Một Người Rưng.mp3"
    if not mp3_path.exists():
        print(f"ERROR: Missing {mp3_path}", file=sys.stderr)
        return 1

    review_dir = ROOT / "tools" / "review_sources"
    review_dir.mkdir(parents=True, exist_ok=True)

    # 1. Online Metadata & Lyrics discovery
    discover = {
        "itunes_vn": search_itunes("Như Một Người Rưng OSAD", country="vn", limit=5),
        "itunes_us": search_itunes("Như Một Người Rưng OSAD", country="us", limit=5),
        "itunes_broad": search_itunes("Như Một Người Rưng", country="vn", limit=5),
        "lrclib_exact": search_lrclib("Như Một Người Rưng", 177.4),
        "lrclib_osad": search_lrclib("OSAD Như Một Người Rưng", 177.4),
    }
    disc_out = review_dir / "batch4_discover.json"
    disc_out.write_text(json.dumps(discover, indent=2, ensure_ascii=False), encoding="utf-8")
    print("ITUNES_VN_COUNT=", len(discover["itunes_vn"]))
    for row in discover["itunes_vn"][:3]:
        print("  iTunes VN:", row)
    print("LRCLIB_COUNT=", len(discover["lrclib_exact"]))

    # 2. Demucs vocal stem extraction (ONLY this 1 new track!)
    raw_stems_dir = ROOT / "tools" / "stems" / "raw"
    vocals_16k_dir = ROOT / "tools" / "stems" / "vocals16k"
    raw_stems_dir.mkdir(parents=True, exist_ok=True)
    vocals_16k_dir.mkdir(parents=True, exist_ok=True)

    dst_16k = vocals_16k_dir / f"{mp3_path.stem}.wav"
    if not dst_16k.exists():
        cmd = [
            str(py), "-m", "demucs",
            "-n", "htdemucs",
            "--two-stems", "vocals",
            "--other-method", "none",
            "-d", "cuda",
            "--segment", "7",
            "-o", str(raw_stems_dir),
            str(mp3_path),
        ]
        print("Running Demucs htdemucs on CUDA for:", mp3_path.name)
        subprocess.run(cmd, env=env, check=True)
        src_wav = raw_stems_dir / "htdemucs" / mp3_path.stem / "vocals.wav"
        subprocess.run(
            [ffmpeg, "-y", "-hide_banner", "-loglevel", "error", "-i", str(src_wav), "-ac", "1", "-ar", "16000", str(dst_16k)],
            env=env,
            check=True,
        )
    print("VOCAL_STEM=", dst_16k)

    # 3. Whisper Vietnamese transcription with word timestamps on isolated vocal stem
    from faster_whisper import WhisperModel

    model = WhisperModel("small", device="cpu", compute_type="int8", cpu_threads=8)
    wav, _ = sf.read(str(dst_16k), dtype="float32")
    if wav.ndim > 1:
        wav = np.mean(wav, axis=1)

    segs, info = model.transcribe(
        wav,
        language="vi",
        beam_size=5,
        word_timestamps=True,
        condition_on_previous_text=False,
        vad_filter=False,
    )
    lines = [f"WHISPER VI: {mp3_path.name} (lang={info.language} prob={info.language_probability:.2f})"]
    for seg in segs:
        words = seg.words or []
        ws = words[0].start if words else seg.start
        we = words[-1].end if words else seg.end
        lines.append(f"[{fmt_ts(seg.start)} -> {fmt_ts(seg.end)}] (w={ws:.2f}..{we:.2f}) {seg.text.strip()}")
        if words:
            w_str = " ".join(f"{w.word.strip()}({w.start:.2f}-{w.end:.2f})" for w in words)
            lines.append(f"    WORDS: {w_str}")

    whisp_out = review_dir / "batch4_whisper_vi.txt"
    whisp_out.write_text("\n".join(lines), encoding="utf-8")
    print(f"WROTE_WHISPER_LINES={len(lines)} -> {whisp_out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
