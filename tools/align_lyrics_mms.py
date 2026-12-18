"""Acoustic word-level lyric forced alignment using Demucs vocal stems + torchaudio MMS_FA."""

from __future__ import annotations

import json
import math
import pathlib
import re
import sys
import unicodedata
import soundfile as sf
import torch
import torchaudio

TAG_RE = re.compile(r"^((?:\[\d{1,2}:\d{2}(?:\.\d{1,3})?\])+)(.*)$")
SINGLE_TAG_RE = re.compile(r"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]")
INSTRUMENTAL_CUE_RE = re.compile(
    r"^[\(\[]?\s*(?:piano\s+solo|guitar.*interlude|drum\s+break|instrumental|intro|interlude|outro|music)\b.*[\)\]]?$",
    re.IGNORECASE,
)


def parse_lrc_ms(m: str, s: str, frac: str | None) -> int:
    ms = 0
    if frac:
        if len(frac) == 1:
            ms = int(frac) * 100
        elif len(frac) == 2:
            ms = int(frac) * 10
        else:
            ms = int(frac[:3])
    return int(m) * 60000 + int(s) * 1000 + ms


def fmt_lrc_ts(ms: int) -> str:
    ms = max(0, int(round(ms)))
    mins = ms // 60000
    secs = (ms % 60000) // 1000
    rem = ms % 1000
    return f"{mins:02d}:{secs:02d}.{rem:03d}"


def parse_synced_lrc_text(raw: str) -> list[dict]:
    items = []
    for line in raw.splitlines():
        s = line.strip()
        if not s or re.match(r"^\[(ti|ar|al|by|offset|re|ve|length):", s, re.I):
            continue
        m = TAG_RE.match(s)
        if not m:
            continue
        body = re.sub(
            r"([^\s<>\[\]])(?:[<\[]\d{1,2}:\d{2}(?:\.\d{1,3})?[>\]])+(?=[^\s<>\[\]])",
            r"\1",
            m.group(2),
        )
        body = re.sub(r"[<\[]\d{1,2}:\d{2}(?:\.\d{1,3})?[>\]]", " ", body)
        body = re.sub(r"\s+", " ", body).strip()
        if not body:
            continue
        for tm in SINGLE_TAG_RE.finditer(m.group(1)):
            t_ms = parse_lrc_ms(tm.group(1), tm.group(2), tm.group(3))
            items.append({
                "time_ms": t_ms,
                "text": body,
                "is_cue": bool(INSTRUMENTAL_CUE_RE.match(body)),
            })
    items.sort(key=lambda x: x["time_ms"])
    return items


_JP_CHAR_RE = re.compile(r"[\u3040-\u30ff\u4e00-\u9fff]")
_KAKASI = None

_NUM_0_19 = (
    "zero one two three four five six seven eight nine ten "
    "eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen"
).split()
_NUM_TENS = {2: "twenty", 3: "thirty", 4: "forty", 5: "fifty", 6: "sixty", 7: "seventy", 8: "eighty", 9: "ninety"}


def _int_to_words(num_str: str) -> str:
    n = int(num_str)
    if 0 <= n < 20:
        return _NUM_0_19[n]
    if 20 <= n < 100:
        t, rem = divmod(n, 10)
        return _NUM_TENS[t] if rem == 0 else f"{_NUM_TENS[t]} {_NUM_0_19[rem]}"
    return " ".join(_NUM_0_19[int(d)] for d in num_str)


def _romanize_chunk(text: str) -> str:
    global _KAKASI
    if _JP_CHAR_RE.search(text):
        if _KAKASI is None:
            import pykakasi

            _KAKASI = pykakasi.kakasi()
        text = " ".join(tok.get("hepburn") or tok.get("orig") or "" for tok in _KAKASI.convert(text))
    text = text.replace("\u0111", "d").replace("\u0110", "D")
    nfkd = unicodedata.normalize("NFKD", text)
    folded = "".join(ch for ch in nfkd if unicodedata.category(ch) != "Mn")
    return folded


def normalize_word_tokens(display_word: str, vocab: dict[str, int]) -> list[str]:
    w = _romanize_chunk(display_word).lower()
    w = w.replace("\u2019", "'").replace("\u2018", "'")
    w = w.replace("&", " and ")
    w = re.sub(r"\b21st\b", "twenty first", w)
    w = w.replace(".", " ").replace("-", " ")
    w = re.sub(r"\d+", lambda m: f" {_int_to_words(m.group(0))} ", w)
    out = []
    for part in w.split():
        cleaned = "".join(ch for ch in part if ch in vocab and ch not in ("-", "*"))
        cleaned = cleaned.strip("'")
        if cleaned:
            out.append(cleaned)
    return out


def build_rms_envelope(samples_16k: torch.Tensor, hop: int = 160, win: int = 400) -> torch.Tensor:
    sq = samples_16k.squeeze(0).float().pow(2)
    if sq.numel() < win:
        return sq.sqrt()
    padded = torch.nn.functional.pad(sq, (win // 2, win // 2))
    kernel = torch.ones(1, 1, win, dtype=torch.float32) / float(win)
    smoothed = torch.nn.functional.conv1d(padded.view(1, 1, -1), kernel, stride=hop).view(-1)
    return smoothed.clamp_min(0.0).sqrt()


def find_quiet_cut_ms(rms_env: torch.Tensor, start_ms: int, end_ms: int, hop_ms: float = 10.0) -> int:
    if end_ms <= start_ms + 200:
        return (start_ms + end_ms) // 2
    s_idx = max(0, int(start_ms / hop_ms))
    e_idx = min(int(rms_env.numel()) - 1, int(end_ms / hop_ms))
    if e_idx <= s_idx:
        return (start_ms + end_ms) // 2
    sub = rms_env[s_idx : e_idx + 1]
    min_rel = int(torch.argmin(sub).item())
    return int((s_idx + min_rel) * hop_ms)


def _norm_line_key(text: str) -> str:
    folded = _romanize_chunk(text).lower()
    key = re.sub(r"[^a-z0-9]+", "", folded)
    return key or text.strip().lower()


def split_vocal_blocks(vocal_lines: list[dict], dur_ms: int, rms_env: torch.Tensor) -> list[dict]:
    if not vocal_lines:
        return []
    groups: list[list[dict]] = [[vocal_lines[0]]]
    for item in vocal_lines[1:]:
        cur_grp = groups[-1]
        prev = cur_grp[-1]
        gap = item["time_ms"] - prev["time_ms"]
        span = item["time_ms"] - cur_grp[0]["time_ms"]
        is_repeat = _norm_line_key(item["text"]) == _norm_line_key(prev["text"]) and gap >= 1100
        prev_is_repeat = (
            len(cur_grp) == 1
            and is_repeat
        ) or (
            len(cur_grp) >= 2
            and _norm_line_key(cur_grp[-1]["text"]) == _norm_line_key(cur_grp[-2]["text"])
        )
        # Keep cohesive blocks (<=4 lines, <=14.5s) and isolate repeated hooks & pauses >=6.2s
        if gap >= 6200 or is_repeat or prev_is_repeat or len(cur_grp) >= 4 or span >= 14500:
            groups.append([item])
        else:
            groups[-1].append(item)
    return [{"lines": grp} for grp in groups]


def _detect_static_intro_offset_ms(
    rms_env: torch.Tensor, vocal_lines: list[dict], global_peak: float, hop_ms: float = 10.0
) -> int:
    if not vocal_lines:
        return 0
    c0 = vocal_lines[0]["time_ms"]
    if c0 > 15000:
        return 0
    thresh = max(global_peak * 0.03, 0.004)
    limit_f = min(int(rms_env.numel()) - 1, int((c0 + 6000) / hop_ms))
    v0_ms = None
    run = 0
    for fi in range(0, limit_f + 1):
        if float(rms_env[fi].item()) >= thresh:
            run += 1
            if run >= 4:
                v0_ms = int((fi - 3) * hop_ms)
                break
        else:
            run = 0
    if v0_ms is None:
        return 0
    delta = v0_ms - c0
    if 1200 <= delta <= 4500:
        pre_end_f = max(1, int((v0_ms - 350) / hop_ms))
        pre_max = float(rms_env[:pre_end_f].max().item()) if pre_end_f > 0 else 0.0
        if pre_max < max(global_peak * 0.015, 0.002):
            return delta
    return 0


def _refine_lines_with_vocal_onset(
    aligned_lines: list[dict], waveform: torch.Tensor, global_peak: float
) -> None:
    """Refine line start timestamps to sub-10ms accuracy using 4ms-hop isolated Demucs vocal RMS."""
    rms4 = build_rms_envelope(waveform, hop=64, win=160)
    n4 = int(rms4.numel())
    if n4 < 16:
        return
    hop_ms = 4.0
    noise_floor = max(global_peak * 0.012, 0.0018)

    vocal_indices = [idx for idx, ln in enumerate(aligned_lines) if not ln["is_cue"] and ln["words"]]
    prev_core_end = 0
    for vi in vocal_indices:
        ln = aligned_lines[vi]
        words = ln["words"]
        orig_st = words[0]["start_ms"]
        line_end = words[-1]["end_ms"]
        cur_core_end = max((w.get("core_end_ms", w["end_ms"]) for w in words), default=line_end)

        pk_s = max(0, int(orig_st / hop_ms))
        pk_e = min(n4, int(min(line_end + 80, orig_st + 1200) / hop_ms) + 1)
        line_pk = float(rms4[pk_s:pk_e].max().item()) if pk_e > pk_s else global_peak
        onset_thresh = max(noise_floor, line_pk * 0.11)

        # Evaluate RMS right at MMS_FA start & right before it
        at_s = max(0, int((orig_st - 12) / hop_ms))
        at_e = min(n4, int((orig_st + 64) / hop_ms) + 1)
        at_mean = float(rms4[at_s:at_e].mean().item()) if at_e > at_s else onset_thresh

        refined = orig_st
        gap_before = orig_st - prev_core_end

        if at_mean < min(onset_thresh * 0.65, max(noise_floor * 1.4, line_pk * 0.06)):
            # Line currently triggers in silence: snap forward to true sustained vocal onset
            fwd_lo = max(0, int(orig_st / hop_ms))
            fwd_hi = min(n4 - 1, int(min(line_end - 45, orig_st + 900) / hop_ms))
            run = 0
            for fi in range(fwd_lo, fwd_hi + 1):
                if float(rms4[fi].item()) >= onset_thresh:
                    run += 1
                    if run >= 3:
                        refined = int(max(0, (fi - 3) * hop_ms))
                        break
                else:
                    run = 0
        elif gap_before >= 190:
            # Pause before line: check if MMS_FA lagged after true consonant/vowel onset
            srch_lo_ms = max(prev_core_end + 35, orig_st - 320)
            srch_lo = max(0, int(srch_lo_ms / hop_ms))
            srch_hi = min(n4 - 1, int(min(line_end - 45, orig_st + 90) / hop_ms))
            if srch_hi > srch_lo + 8:
                # Find quietest pre-line dip inside [srch_lo .. orig_st/hop]
                dip_hi = min(srch_hi, max(srch_lo + 1, int((orig_st - 16) / hop_ms)))
                sub_dip = rms4[srch_lo : dip_hi + 1]
                min_val = float(sub_dip.min().item())
                if min_val < onset_thresh * 0.60:
                    dip_rel = int(torch.argmin(sub_dip).item())
                    scan_from = srch_lo + dip_rel
                    run = 0
                    for fi in range(scan_from, srch_hi + 1):
                        if float(rms4[fi].item()) >= onset_thresh:
                            run += 1
                            if run >= 3:
                                candidate = int(max(srch_lo_ms, (fi - 3) * hop_ms))
                                if abs(candidate - orig_st) <= 320:
                                    refined = candidate
                                break
                        else:
                            run = 0

        refined = max(prev_core_end + 20 if gap_before >= 40 else orig_st, min(line_end - 40, refined))
        if abs(refined - orig_st) >= 8:
            ln["time_ms"] = refined
            words[0]["start_ms"] = refined
            words[0]["end_ms"] = max(refined + 25, words[0]["end_ms"])
            for wi in range(1, len(words)):
                if words[wi]["start_ms"] < words[wi - 1]["start_ms"] + 15:
                    words[wi]["start_ms"] = words[wi - 1]["start_ms"] + 15
                words[wi]["end_ms"] = max(words[wi]["start_ms"] + 25, words[wi]["end_ms"])
            words[-1]["end_ms"] = max(words[-1]["start_ms"] + 35, words[-1]["end_ms"])

        prev_core_end = max(prev_core_end, cur_core_end)

    # Ensure previous line's trailing end tag never overlaps refined next line start
    for k in range(1, len(vocal_indices)):
        prev_ln = aligned_lines[vocal_indices[k - 1]]
        cur_ln = aligned_lines[vocal_indices[k]]
        if prev_ln["words"][-1]["end_ms"] > cur_ln["time_ms"] - 20:
            prev_ln["words"][-1]["end_ms"] = max(prev_ln["words"][-1]["start_ms"] + 25, cur_ln["time_ms"] - 20)


def _trim_leading_dead_silence_ms(
    rms_env: torch.Tensor, ws_ms: int, max_advance_ms: int, floor_val: float, hop_ms: float = 10.0
) -> int:
    start_f = max(0, int(ws_ms / hop_ms))
    limit_f = min(int(rms_env.numel()) - 1, int(max_advance_ms / hop_ms))
    for fi in range(start_f, limit_f + 1):
        if float(rms_env[fi].item()) >= floor_val:
            return max(ws_ms, int(max(0, fi - 12) * hop_ms))
    return ws_ms


def align_track(
    stem_wav: pathlib.Path,
    coarse_items: list[dict],
    model,
    tokenizer,
    aligner,
    vocab: dict[str, int],
    device: str,
) -> tuple[list[dict], dict]:
    wav_np, sr = sf.read(str(stem_wav), dtype="float32")
    if wav_np.ndim > 1:
        wav_np = wav_np.mean(axis=1)
    if sr != 16000:
        raise ValueError(f"Expected 16kHz wav, got {sr}")
    waveform = torch.from_numpy(wav_np).unsqueeze(0)
    dur_ms = int(round(waveform.size(1) * 1000.0 / 16000.0))
    rms_env = build_rms_envelope(waveform)
    global_peak = float(rms_env.max().item()) if rms_env.numel() else 0.1
    silence_thresh = max(global_peak * 0.045, 0.0025)
    digital_silence_floor = max(global_peak * 0.0025, 0.0004)

    cues = [it for it in coarse_items if it["is_cue"]]
    vocal_lines = [it for it in coarse_items if not it["is_cue"]]
    track_offset_ms = _detect_static_intro_offset_ms(rms_env, vocal_lines, global_peak)
    blocks = split_vocal_blocks(vocal_lines, dur_ms, rms_env)

    star_id = vocab["*"]
    aligned_lines: list[dict] = []
    word_scores: list[float] = []
    prev_aligned_end_ms = 0

    for bi, blk in enumerate(blocks):
        grp = blk["lines"]
        raw_c_first = grp[0]["time_ms"]
        raw_c_last = grp[-1]["time_ms"]
        has_next = bi + 1 < len(blocks)
        raw_nxt_c = blocks[bi + 1]["lines"][0]["time_ms"] if has_next else dur_ms

        c_first = max(0, min(dur_ms - 500, raw_c_first + track_offset_ms))
        c_last = max(c_first, min(dur_ms - 500, raw_c_last + track_offset_ms))
        nxt_c = max(c_last + 200, min(dur_ms, raw_nxt_c + track_offset_ms)) if has_next else dur_ms

        if bi == 0:
            ws_ms = max(0, c_first - 1800)
        else:
            prev_c_last = blocks[bi - 1]["lines"][-1]["time_ms"]
            gap_before = raw_c_first - prev_c_last
            if gap_before >= 6200:
                search_lo = max(prev_aligned_end_ms + 40, c_first - 1400)
                search_hi = c_first - 200
                if search_hi > search_lo + 160:
                    ws_ms = find_quiet_cut_ms(rms_env, search_lo, search_hi)
                else:
                    ws_ms = max(prev_aligned_end_ms + 25, min(search_lo, c_first - 140))
            elif gap_before >= 2200:
                search_lo = max(prev_aligned_end_ms + 25, c_first - 850)
                search_hi = c_first - 120
                if search_hi > search_lo + 120:
                    ws_ms = find_quiet_cut_ms(rms_env, search_lo, search_hi)
                else:
                    ws_ms = max(prev_aligned_end_ms + 10, min(search_lo, c_first - 100))
            else:
                search_lo = max(prev_aligned_end_ms - 25, c_first - 520)
                search_hi = c_first - 50
                if search_hi > search_lo + 80:
                    ws_ms = find_quiet_cut_ms(rms_env, search_lo, search_hi)
                else:
                    ws_ms = max(0, min(search_lo, c_first - 50))
                ws_ms = max(prev_aligned_end_ms - 25, ws_ms)

        ws_ms = _trim_leading_dead_silence_ms(
            rms_env, ws_ms, min(dur_ms - 500, c_first + 1800), digital_silence_floor
        )

        if not has_next:
            we_ms = min(dur_ms, c_last + 18000)
        else:
            gap_after = raw_nxt_c - raw_c_last
            if gap_after >= 6200:
                cap_end = min(nxt_c - 220, c_last + 9500)
                search_lo = max(c_last + 850, nxt_c - 2200)
                search_hi = min(nxt_c - 220, cap_end)
                if search_hi > search_lo + 180:
                    we_ms = find_quiet_cut_ms(rms_env, search_lo, search_hi)
                else:
                    we_ms = cap_end
            elif gap_after >= 2200:
                cap_end = min(nxt_c - 150, c_last + 5500)
                search_lo = max(c_last + 550, nxt_c - 1100)
                search_hi = min(nxt_c - 150, cap_end)
                if search_hi > search_lo + 140:
                    we_ms = find_quiet_cut_ms(rms_env, search_lo, search_hi)
                else:
                    we_ms = cap_end
            else:
                search_lo = max(c_last + 300, nxt_c - 480)
                search_hi = min(dur_ms - 50, nxt_c + 180)
                if search_hi > search_lo + 90:
                    we_ms = find_quiet_cut_ms(rms_env, search_lo, search_hi)
                else:
                    we_ms = min(dur_ms, nxt_c + 100)

        # Ensure sufficient acoustic frames even for ultra-dense rap lines
        word_records = []
        sub_tokens: list[list[int]] = [[star_id]]
        tok_cursor = 1

        for line in grp:
            disp_words = line["text"].split()
            line_word_indices = []
            for dw in disp_words:
                sub = normalize_word_tokens(dw, vocab)
                if not sub:
                    continue
                t_start_idx = tok_cursor
                for st in sub:
                    sub_tokens.append([vocab[ch] for ch in st])
                    tok_cursor += 1
                t_end_idx = tok_cursor - 1
                line_word_indices.append(len(word_records))
                word_records.append({
                    "display": dw,
                    "t0": t_start_idx,
                    "t1": t_end_idx,
                    "line": line,
                })
            if not line_word_indices:
                continue

        if len(sub_tokens) <= 1:
            continue
        sub_tokens.append([star_id])

        min_needed_ms = max(1400, sum(len(t) for t in sub_tokens) * 35)
        we_ms = max(ws_ms + min_needed_ms, we_ms)
        if has_next and (raw_nxt_c - raw_c_last) >= 2400:
            we_ms = min(we_ms, max(ws_ms + min_needed_ms, nxt_c - 150))
        we_ms = min(dur_ms, we_ms)
        if we_ms - ws_ms < min_needed_ms:
            ws_ms = max(0, we_ms - min_needed_ms)

        s0 = max(0, int(ws_ms * 16))
        s1 = min(waveform.size(1), int(we_ms * 16))
        chunk = waveform[:, s0:s1]
        if chunk.size(1) < 3200:
            continue

        with torch.inference_mode():
            emission, _ = model(chunk.to(device))
        em = emission[0].cpu()
        frame_ms = (chunk.size(1) / float(max(1, em.size(0)))) / 16.0

        if em.size(0) <= sum(len(t) for t in sub_tokens):
            raise RuntimeError(f"Window {ws_ms}..{we_ms}ms too short for {len(sub_tokens)} tokens")

        spans = aligner(em, sub_tokens)

        # Extract word boundaries
        blk_words = []
        blk_scores = []
        for wr in word_records:
            first_char_span = spans[wr["t0"]][0]
            last_char_span = spans[wr["t1"]][-1]
            st_ms = int(round(ws_ms + first_char_span.start * frame_ms))
            en_ms = int(round(ws_ms + last_char_span.end * frame_ms))
            avg_score = sum(
                sum(sp.score for sp in spans[ti]) / max(1, len(spans[ti]))
                for ti in range(wr["t0"], wr["t1"] + 1)
            ) / float(wr["t1"] - wr["t0"] + 1)
            word_scores.append(avg_score)
            blk_scores.append(avg_score)
            blk_words.append({
                "text": wr["display"],
                "start_ms": st_ms,
                "end_ms": max(st_ms + 50, en_ms),
                "core_end_ms": max(st_ms + 50, en_ms),
                "line_id": id(wr["line"]),
                "line_text": wr["line"]["text"],
                "coarse_ms": wr["line"]["time_ms"] + track_offset_ms,
            })

        # Extend trailing held singing notes using clean vocal RMS envelope without colliding with next word
        blk_s_idx = max(0, int(ws_ms / 10))
        blk_e_idx = min(int(rms_env.numel()), int(we_ms / 10) + 1)
        blk_peak = float(rms_env[blk_s_idx:blk_e_idx].max().item()) if blk_e_idx > blk_s_idx else global_peak
        hold_floor = max(silence_thresh, blk_peak * 0.085)

        for idx, bw in enumerate(blk_words):
            next_start = blk_words[idx + 1]["start_ms"] - 25 if idx + 1 < len(blk_words) else min(we_ms, dur_ms - 40)
            is_phrase_end = (idx + 1 == len(blk_words)) or (blk_words[idx + 1]["line_id"] != bw["line_id"]) or (next_start - bw["end_ms"] > 350)
            if is_phrase_end and next_start > bw["end_ms"] + 60:
                max_hold = min(next_start, bw["end_ms"] + 4200)
                f0 = max(0, int(bw["end_ms"] / 10))
                f_max = min(int(rms_env.numel()) - 1, int(max_hold / 10))
                ext_f = f0
                quiet_run = 0
                for fi in range(f0, f_max + 1):
                    if float(rms_env[fi].item()) >= hold_floor:
                        ext_f = fi
                        quiet_run = 0
                    else:
                        quiet_run += 1
                        if quiet_run >= 6:  # >60ms true vocal drop
                            break
                bw["end_ms"] = min(next_start, max(bw["end_ms"], ext_f * 10 + 30))

        if blk_words:
            prev_aligned_end_ms = max(prev_aligned_end_ms, blk_words[-1].get("core_end_ms", blk_words[-1]["end_ms"]))

        # Regroup into lines maintaining monotonic order
        cur_id = None
        cur_words = []
        for bw in blk_words:
            if cur_id != bw["line_id"]:
                if cur_words:
                    aligned_lines.append({
                        "time_ms": cur_words[0]["start_ms"],
                        "text": cur_words[0]["line_text"],
                        "coarse_ms": cur_words[0]["coarse_ms"],
                        "is_cue": False,
                        "words": cur_words,
                    })
                cur_id = bw["line_id"]
                cur_words = [bw]
            else:
                cur_words.append(bw)
        if cur_words:
            aligned_lines.append({
                "time_ms": cur_words[0]["start_ms"],
                "text": cur_words[0]["line_text"],
                "coarse_ms": cur_words[0]["coarse_ms"],
                "is_cue": False,
                "words": cur_words,
            })

    # Re-align any multi-line block outlier sequentially using core_end_ms (not reverb holds)
    prev_end_ms = 0
    for idx, ln in enumerate(aligned_lines):
        if ln["is_cue"] or not ln["words"]:
            continue
        nxt_c = next((x["coarse_ms"] for x in aligned_lines[idx + 1 :] if not x["is_cue"]), dur_ms)
        c_ms = ln["coarse_ms"]
        prev_ln = next((x for x in reversed(aligned_lines[:idx]) if not x["is_cue"] and x["words"]), None)
        overshot_prev = prev_end_ms > c_ms + 300
        if abs(ln["time_ms"] - c_ms) > 800 or ln["time_ms"] < prev_end_ms or overshot_prev:
            ws_floor = min(prev_end_ms + 15, c_ms - 220) if overshot_prev else (prev_end_ms + 15)
            ws = max(0, max(ws_floor, c_ms - 750))
            we = min(dur_ms, max(ws + 1500, min(nxt_c + 200, c_ms + 5500)))
            s_toks: list[list[int]] = [[star_id]]
            s_recs = []
            tc = 1
            for dw in ln["text"].split():
                sub = normalize_word_tokens(dw, vocab)
                if not sub:
                    continue
                t0 = tc
                for st in sub:
                    s_toks.append([vocab[ch] for ch in st])
                    tc += 1
                s_recs.append({"display": dw, "t0": t0, "t1": tc - 1})
            if s_recs and len(s_toks) > 1:
                s_toks.append([star_id])
                need_ms = max(1400, sum(len(t) for t in s_toks) * 35)
                we = min(dur_ms, max(ws + need_ms, we))
                if we - ws < need_ms:
                    ws = max(0, we - need_ms)
                ch = waveform[:, int(ws * 16) : int(we * 16)]
                if ch.size(1) >= 3200:
                    with torch.inference_mode():
                        em1, _ = model(ch.to(device))
                    em1 = em1[0].cpu()
                    if em1.size(0) > sum(len(t) for t in s_toks):
                        fm1 = (ch.size(1) / float(max(1, em1.size(0)))) / 16.0
                        sp1 = aligner(em1, s_toks)
                        new_words = []
                        sc_list = []
                        for wr in s_recs:
                            st1 = int(round(ws + sp1[wr["t0"]][0].start * fm1))
                            en1 = int(round(ws + sp1[wr["t1"]][-1].end * fm1))
                            wsc = sum(sum(sp.score for sp in sp1[ti]) / max(1, len(sp1[ti])) for ti in range(wr["t0"], wr["t1"] + 1)) / float(wr["t1"] - wr["t0"] + 1)
                            sc_list.append(wsc)
                            new_words.append({
                                "text": wr["display"],
                                "start_ms": st1,
                                "end_ms": max(st1 + 50, en1),
                                "core_end_ms": max(st1 + 50, en1),
                                "line_id": id(ln),
                                "line_text": ln["text"],
                                "coarse_ms": c_ms,
                            })
                        mean_sc = sum(sc_list) / max(1, len(sc_list))
                        # If low confidence rock/chant alignment still drifted far, trust coarse + RMS anchor directly
                        if new_words and mean_sc < 0.20 and abs(new_words[0]["start_ms"] - c_ms) > 500:
                            anchor_st = max(min(prev_end_ms + 20, c_ms - 80), min(dur_ms - 500, c_ms))
                            coarse_dur = max(650, min(4200, (nxt_c - c_ms) - 40)) if nxt_c > c_ms + 250 else 2200
                            span_end = min(nxt_c - 30 if nxt_c > anchor_st + 250 else anchor_st + coarse_dur, anchor_st + coarse_dur)
                            n_w = len(new_words)
                            step = max(70, (span_end - anchor_st) // max(1, n_w))
                            for wi, nw in enumerate(new_words):
                                w0 = anchor_st + wi * step
                                nw["start_ms"] = w0
                                nw["core_end_ms"] = w0 + max(50, step - 20)
                                nw["end_ms"] = nw["core_end_ms"]
                        elif new_words:
                            max_h = min(min(we, nxt_c - 30 if nxt_c > new_words[-1]["end_ms"] + 60 else we), new_words[-1]["end_ms"] + 3800)
                            f0 = max(0, int(new_words[-1]["end_ms"] / 10))
                            fmax = min(int(rms_env.numel()) - 1, int(max_h / 10))
                            ext_f = f0
                            qrun = 0
                            for fi in range(f0, fmax + 1):
                                if float(rms_env[fi].item()) >= silence_thresh:
                                    ext_f = fi
                                    qrun = 0
                                else:
                                    qrun += 1
                                    if qrun >= 6:
                                        break
                            new_words[-1]["end_ms"] = min(max(new_words[-1]["end_ms"], ext_f * 10 + 30), max(new_words[-1]["end_ms"], nxt_c - 25))
                        if new_words:
                            if prev_ln is not None:
                                min_start = prev_ln["words"][0]["start_ms"] + 60
                                if new_words[0]["start_ms"] < min_start:
                                    shift_up = min_start - new_words[0]["start_ms"]
                                    for nw in new_words:
                                        nw["start_ms"] += shift_up
                                        nw["end_ms"] += shift_up
                                        nw["core_end_ms"] += shift_up
                            ln["words"] = new_words
                            ln["time_ms"] = new_words[0]["start_ms"]
                            if prev_ln is not None and prev_ln["words"][-1]["end_ms"] > ln["time_ms"] - 20:
                                cap = max(prev_ln["words"][0]["start_ms"] + 40, ln["time_ms"] - 20)
                                for pw in prev_ln["words"]:
                                    pw["start_ms"] = min(pw["start_ms"], cap - 25)
                                    pw["end_ms"] = min(pw["end_ms"], cap)
                                    pw["core_end_ms"] = min(pw.get("core_end_ms", pw["end_ms"]), cap)
        prev_end_ms = max(
            ln["time_ms"] + 50,
            max((w.get("core_end_ms", w["end_ms"]) for w in ln["words"]), default=ln["words"][-1]["end_ms"]),
        )

    _refine_lines_with_vocal_onset(aligned_lines, waveform, global_peak)

    # Re-insert structural cues ([00:00.00] Intro / Interlude / Drum Break) without shifting sung lines
    for cue in cues:
        aligned_lines.append({
            "time_ms": min(dur_ms - 500, max(0, cue["time_ms"])),
            "text": cue["text"],
            "is_cue": True,
            "words": [],
        })
    aligned_lines.sort(key=lambda x: x["time_ms"])

    avg_conf = sum(word_scores) / max(1, len(word_scores))
    stats = {
        "duration_ms": dur_ms,
        "aligned_lines": len(aligned_lines),
        "aligned_words": len(word_scores),
        "mean_word_score": round(avg_conf, 3),
    }
    return aligned_lines, stats


def render_enhanced_lrc(title: str, artist: str, album: str, aligned_lines: list[dict]) -> str:
    out = [
        f"[ti:{title}]",
        f"[ar:{artist}]",
        f"[al:{album}]",
        "[re:MusicPlayer-MMS-FA-Demucs]",
    ]
    for item in aligned_lines:
        t0 = fmt_lrc_ts(item["time_ms"])
        if item["is_cue"] or not item["words"]:
            out.append(f"[{t0}] {item['text']}")
            continue
        word_parts = [f"<{fmt_lrc_ts(w['start_ms'])}>{w['text']}" for w in item["words"]]
        line_end = fmt_lrc_ts(item["words"][-1]["end_ms"])
        out.append(f"[{t0}] {' '.join(word_parts)} <{line_end}>")
    return "\n".join(out) + "\n"
