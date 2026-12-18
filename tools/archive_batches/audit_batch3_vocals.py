from __future__ import annotations

import json
import pathlib
import sys
import numpy as np
import soundfile as sf

ROOT = pathlib.Path(__file__).resolve().parent.parent
STEM_DIR = ROOT / "tools" / "stems" / "vocals16k"
LRCLIB_JSON = ROOT / "tools" / "review_sources" / "batch3_lrclib_full.json"
OUT_JSON = ROOT / "tools" / "review_sources" / "batch3_audit.json"

STEMS = [
    "A Horse With No Name",
    "Out of Touch",
    "Bohemian Rhapsody",
    "Don't Stop Me Now",
    "Father to Son",
    "A Cruel Angel's Thesis",
    "Hyouri Ittai",
]


def parse_lrc_lines(synced_text: str) -> list[tuple[int, str]]:
    out = []
    for raw in synced_text.splitlines():
        raw = raw.strip()
        if not raw.startswith("["):
            continue
        rb = raw.find("]")
        if rb < 0:
            continue
        ts = raw[1:rb]
        txt = raw[rb + 1 :].strip()
        parts = ts.split(":")
        if len(parts) != 2:
            continue
        try:
            mm = int(parts[0])
            ss = float(parts[1])
        except ValueError:
            continue
        ms = int(round((mm * 60.0 + ss) * 1000.0))
        out.append((ms, txt))
    return out


def compute_vocal_spans(wav: np.ndarray, sr: int = 16000) -> dict:
    hop = 320  # 20ms
    win = 800  # 50ms
    n_frames = max(1, (len(wav) - win) // hop + 1)
    rms = np.zeros(n_frames, dtype=np.float32)
    for i in range(n_frames):
        seg = wav[i * hop : i * hop + win]
        rms[i] = float(np.sqrt(np.mean(seg * seg) + 1e-12))

    p95 = float(np.percentile(rms, 95))
    thr = max(0.008, p95 * 0.08)
    active = rms >= thr

    # Smooth short dropouts < 350ms (17 frames)
    gap_fill = 17
    filled = active.copy()
    i = 0
    while i < len(filled):
        if not filled[i]:
            j = i
            while j < len(filled) and not filled[j]:
                j += 1
            if i > 0 and j < len(filled) and (j - i) <= gap_fill:
                filled[i:j] = True
            i = j
        else:
            i += 1

    spans = []
    i = 0
    while i < len(filled):
        if filled[i]:
            j = i
            while j < len(filled) and filled[j]:
                j += 1
            dur_s = (j - i) * 0.02
            if dur_s >= 0.25:
                s_s = round(i * 0.02, 2)
                e_s = round(j * 0.02, 2)
                peak = round(float(np.max(rms[i:j])), 4)
                spans.append({"start_s": s_s, "end_s": e_s, "dur_s": round(e_s - s_s, 2), "peak": peak})
            i = j
        else:
            i += 1

    gaps = []
    for a, b in zip(spans, spans[1:]):
        g = round(b["start_s"] - a["end_s"], 2)
        if g >= 4.0:
            gaps.append({"from_s": a["end_s"], "to_s": b["start_s"], "gap_s": g})

    return {
        "dur_s": round(len(wav) / sr, 2),
        "thr": round(thr, 5),
        "p95_rms": round(p95, 5),
        "first_vocal_s": spans[0]["start_s"] if spans else None,
        "last_vocal_s": spans[-1]["end_s"] if spans else None,
        "spans": spans,
        "gaps_ge_4s": gaps,
        "_rms": rms,
        "_thr": thr,
    }


def sweep_lrclib_offset(rms: np.ndarray, lines: list[tuple[int, str]]) -> dict | None:
    non_empty = [(t, s) for t, s in lines if s]
    if not non_empty:
        return None
    # Assign each line an active window up to next line (capped at 6s)
    intervals = []
    for idx, (t, s) in enumerate(non_empty):
        nxt = non_empty[idx + 1][0] if idx + 1 < len(non_empty) else t + 4000
        end_t = min(t + 6000, max(t + 1200, nxt - 100))
        intervals.append((t, end_t))

    best_shift = 0
    best_score = -1.0
    for shift_ms in range(-15000, 15250, 250):
        tot = 0.0
        cnt = 0
        for s_ms, e_ms in intervals:
            i0 = int(round((s_ms + shift_ms) / 20.0))
            i1 = int(round((e_ms + shift_ms) / 20.0))
            if i0 < 0 or i1 >= len(rms) or i1 <= i0:
                continue
            seg = rms[i0:i1]
            # Reward energy inside line windows, penalize empty windows
            tot += float(np.mean(seg))
            cnt += 1
        if cnt > len(intervals) * 0.7:
            score = tot / cnt
            if score > best_score:
                best_score = score
                best_shift = shift_ms
    return {"best_shift_ms": best_shift, "score": round(best_score, 5), "first_lrc_ms": non_empty[0][0]}


def main() -> None:
    lrclib = json.loads(LRCLIB_JSON.read_text(encoding="utf-8"))
    results = {}

    for stem in STEMS:
        wav_path = STEM_DIR / f"{stem}.wav"
        if not wav_path.exists():
            print(f"MISSING STEM: {wav_path}")
            continue
        wav, sr = sf.read(str(wav_path), dtype="float32")
        if wav.ndim > 1:
            wav = np.mean(wav, axis=1)
        info = compute_vocal_spans(wav, sr)
        rms = info.pop("_rms")
        info.pop("_thr")

        cands = lrclib.get(stem, [])
        sweep = None
        if cands:
            for c in cands:
                if c.get("syncedLyrics"):
                    lines = parse_lrc_lines(c["syncedLyrics"])
                    sweep = sweep_lrclib_offset(rms, lines)
                    break

        results[stem] = {
            "dur_s": info["dur_s"],
            "first_vocal_s": info["first_vocal_s"],
            "last_vocal_s": info["last_vocal_s"],
            "n_spans": len(info["spans"]),
            "spans": info["spans"],
            "gaps_ge_4s": info["gaps_ge_4s"],
            "lrclib_offset_sweep": sweep,
        }
        print(
            f"[{stem}] dur={info['dur_s']}s first_vocal={info['first_vocal_s']}s "
            f"last_vocal={info['last_vocal_s']}s spans={len(info['spans'])} "
            f"gaps={[(g['from_s'], g['to_s']) for g in info['gaps_ge_4s']]} "
            f"sweep={sweep}"
        )

    # Now run faster-whisper on English tracks + language check on Japanese tracks
    from faster_whisper import WhisperModel

    print("\nRunning faster-whisper small.en on English tracks...")
    en_model = WhisperModel("small.en", device="cpu", compute_type="int8", cpu_threads=8)
    for stem in ["A Horse With No Name", "Out of Touch", "Bohemian Rhapsody", "Don't Stop Me Now", "Father to Son"]:
        wav_path = STEM_DIR / f"{stem}.wav"
        if not wav_path.exists():
            continue
        wav, sr = sf.read(str(wav_path), dtype="float32")
        if wav.ndim > 1:
            wav = np.mean(wav, axis=1)
        segs, _ = en_model.transcribe(
            wav,
            beam_size=5,
            word_timestamps=True,
            condition_on_previous_text=False,
            vad_filter=False,
        )
        seg_list = []
        for seg in segs:
            words = [{"w": w.word.strip(), "s": round(w.start, 2), "e": round(w.end, 2)} for w in (seg.words or [])]
            seg_list.append({
                "s": round(seg.start, 2),
                "e": round(seg.end, 2),
                "text": seg.text.strip(),
                "words": words,
            })
        results[stem]["whisper"] = seg_list
        print(f"  Whisper [{stem}]: {len(seg_list)} segs, first={seg_list[0]['s']}s '{seg_list[0]['text']}', last={seg_list[-1]['e']}s '{seg_list[-1]['text']}'")

    print("\nChecking A Cruel Angel's Thesis & Hyouri Ittai language + timing with Whisper small...")
    try:
        multi_model = WhisperModel("small", device="cpu", compute_type="int8", cpu_threads=8)
        for stem in ["A Cruel Angel's Thesis", "Hyouri Ittai"]:
            wav_path = STEM_DIR / f"{stem}.wav"
            if not wav_path.exists():
                continue
            wav, sr = sf.read(str(wav_path), dtype="float32")
            if wav.ndim > 1:
                wav = np.mean(wav, axis=1)
            segs, info_w = multi_model.transcribe(
                wav,
                beam_size=5,
                word_timestamps=True,
                condition_on_previous_text=False,
                vad_filter=False,
            )
            seg_list = []
            for seg in segs:
                seg_list.append({
                    "s": round(seg.start, 2),
                    "e": round(seg.end, 2),
                    "text": seg.text.strip(),
                })
            results[stem]["whisper_lang"] = info_w.language
            results[stem]["whisper_prob"] = round(info_w.language_probability, 3)
            results[stem]["whisper"] = seg_list
            print(f"  Whisper [{stem}]: lang={info_w.language} ({info_w.language_probability:.2f}), {len(seg_list)} segs, first={seg_list[0]['s'] if seg_list else None}s")
    except Exception as exc:
        print(f"Multilingual whisper skipped: {exc}")

    OUT_JSON.write_text(json.dumps(results, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"\nSaved full audit to {OUT_JSON}")


if __name__ == "__main__":
    main()
