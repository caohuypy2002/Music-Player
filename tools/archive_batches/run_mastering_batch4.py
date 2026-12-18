"""Master ID3v2.3 tags, 1024x1024 HD Apple Music cover, -14.0 LUFS ReplayGain & MMS_FA word-synced ELRC for Batch 4."""

from __future__ import annotations

import json
import pathlib
import sys
import torch
import torchaudio

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env
from align_lyrics_mms import align_track, parse_synced_lrc_text, render_enhanced_lrc
from run_mastering_and_sync import download_and_prepare_cover, measure_ebur128, write_clean_id3
from run_mastering_batch2 import measure_silent_starts

ROOT = pathlib.Path(__file__).resolve().parent.parent

COARSE_LRC_NHU_MOT_NGUOI_RUNG = """[00:00.50] (Instrumental Intro)
[00:14.35] (Look, it's Gaz)
[00:14.83] Từng ngày anh vẫn bên em, thế nhưng em vương vấn điều gì?
[00:18.72] Tình yêu bấy lâu nay có khiến em thôi ngừng nghĩ suy?
[00:22.47] Mỗi đêm mình anh u hoài
[00:24.25] Nên dừng lại hay yêu chẳng ngần ngại?
[00:26.59] Và anh cũng biết đau khi em nhạt phai
[00:29.30] Chờ bao tháng năm qua vẫn mong bao yêu dấu quay lại
[00:33.01] Đành buông cánh tay em khi trái tim em chẳng có anh
[00:36.82] Biết đâu em cũng chấp nhận, không ân hận
[00:39.20] Một lần khóc cho em
[00:40.95] Và quên đi tháng năm ta từng đậm sâu
[00:44.30] Uh, có lẽ anh phải rời đi (rời đi)
[00:46.18] Giờ này anh chẳng biết phải làm chi (làm chi)
[00:47.85] Lòng ôm biết bao hoài nghi
[00:49.70] Sau bao đêm thâu giày vò suy nghĩ (yeah)
[00:51.45] Giờ này trong tim em đã chẳng còn (yeah)
[00:53.50] Anh như phút giây ban đầu
[00:55.30] Những yêu dấu ngày nào còn đâu (yah, yah)
[00:58.65] Quá nhiều lần người đã hững hờ
[01:00.40] Để lại anh trong cơn mưa vẫn cứ đứng chờ
[01:02.25] Chỉ biết trách một điều rằng phải chăng anh đã quá khờ (quá khờ)
[01:06.05] Những ngày mình từng yêu điên cuồng
[01:07.70] Giờ chỉ còn thấy trong những cơn mơ
[01:09.30] Đã xa rồi, giờ chỉ còn lại anh thôi
[01:12.24] Từng ngày anh vẫn bên em, thế nhưng em vương vấn điều gì?
[01:16.04] Tình yêu bấy lâu nay có khiến em thôi ngừng nghĩ suy?
[01:19.82] Mỗi đêm mình anh u hoài
[01:21.55] Nên dừng lại hay yêu chẳng ngần ngại?
[01:23.75] Và anh cũng biết đau khi em nhạt phai
[01:26.78] Chờ bao tháng năm qua vẫn mong bao yêu dấu quay lại
[01:30.33] Đành buông cánh tay em khi trái tim em chẳng có anh
[01:34.16] Biết đâu em cũng chấp nhận, không ân hận
[01:36.50] Một lần khóc cho em
[01:38.20] Và quên đi tháng năm ta từng đậm sâu
[01:41.80] Đã không còn những phút giây mình từng đắm say
[01:44.25] Ngày còn nắm tay, giờ ôm đắng cay
[01:46.00] Mọi lời hứa trôi theo gió bay
[01:48.50] Chỉ còn những đêm dài
[01:50.40] Mình anh cứ ngóng trông em hoài
[01:52.30] Chẳng thể nào níu giữ bước chân em lại
[01:55.15] Là-là-là-là lần người nói rằng tình yêu này chẳng phai
[01:58.65] Là-là-là-là lần người nói chẳng phải anh thì chẳng ai
[02:02.20] Để giờ này tình mình đành vỡ tan
[02:04.15] Đành lỡ làng, đành dở dang, anh ngỡ ngàng
[02:06.77] Để giờ đây đường về ta rẽ ngang
[02:09.43] Từng ngày anh vẫn bên em, thế nhưng em vương vấn điều gì?
[02:13.30] Tình yêu bấy lâu nay có khiến em thôi ngừng nghĩ suy?
[02:17.17] Mỗi đêm mình anh u hoài
[02:18.90] Nên dừng lại hay yêu chẳng ngần ngại?
[02:21.15] Và anh cũng biết đau khi em nhạt phai
[02:24.02] Chờ bao tháng năm qua vẫn mong bao yêu dấu quay lại
[02:27.60] Đành buông cánh tay em khi trái tim em chẳng có anh
[02:31.46] Biết đâu em cũng chấp nhận, không ân hận
[02:33.90] Một lần khóc cho em
[02:35.60] Và quên đi tháng năm ta từng đậm sâu
[02:40.00] (Instrumental Outro)
"""

SPEC = {
    "dst_stem": "Như Một Người Rưng",
    "title": "Như Một Người Rưng",
    "artist": "OSAD & Hà An Huy",
    "album": "Như Một Người Rưng - Single",
    "year": "2026",
    "genre": "V-Pop / Pop",
    "composer": "Thanh Hưng, OSAD, Hà An Huy",
    "track_no": "35/35",
    "cover_urls": [
        "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/99/2a/fa/992afa04-272d-b2b2-b6ca-9cc06f2c94dc/196874938225.jpg/1200x1200bb.jpg",
    ],
}


def inspect_vocal_edges(stem_wav: pathlib.Path) -> None:
    import numpy as np
    import soundfile as sf

    wav, sr = sf.read(str(stem_wav), dtype="float32")
    if wav.ndim > 1:
        wav = np.mean(wav, axis=1)
    hop = int(sr * 0.5)
    print("=== VOCAL STEM RMS INTRO (0..22s) ===")
    for sec_idx in range(0, 44):
        seg = wav[sec_idx * hop : (sec_idx + 1) * hop]
        rms = float(np.sqrt(np.mean(seg ** 2) + 1e-12))
        if rms > 0.008 or sec_idx in (0, 26, 27, 28, 29, 30):
            print(f"  t={sec_idx * 0.5:5.1f}s rms={rms:.4f}")
    print("=== VOCAL STEM RMS OUTRO (142..177s) ===")
    for sec_idx in range(284, min(len(wav) // hop, 355)):
        seg = wav[sec_idx * hop : (sec_idx + 1) * hop]
        rms = float(np.sqrt(np.mean(seg ** 2) + 1e-12))
        if rms > 0.008 or sec_idx >= 316:
            print(f"  t={sec_idx * 0.5:5.1f}s rms={rms:.4f}")


def main() -> int:
    tools, env = build_tool_env()
    ffmpeg = tools["ffmpeg"]
    music_dir = ROOT / "Music"
    covers_dir = ROOT / "tools" / "review_sources" / "covers"
    covers_dir.mkdir(parents=True, exist_ok=True)

    mp3_path = music_dir / f"{SPEC['dst_stem']}.mp3"
    lrc_path = music_dir / f"{SPEC['dst_stem']}.lrc"
    stem_wav = ROOT / "tools" / "stems" / "vocals16k" / f"{SPEC['dst_stem']}.wav"

    if not mp3_path.exists() or not stem_wav.exists():
        print(f"ERROR: Missing mp3 or stem wav: {mp3_path} / {stem_wav}", file=sys.stderr)
        return 1

    inspect_vocal_edges(stem_wav)

    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"Loading torchaudio MMS_FA acoustic aligner on {device}...")
    bundle = torchaudio.pipelines.MMS_FA
    model = bundle.get_model().to(device).eval()
    tokenizer = bundle.get_tokenizer()
    aligner = bundle.get_aligner()
    vocab = bundle.get_dict()

    coarse_items = parse_synced_lrc_text(COARSE_LRC_NHU_MOT_NGUOI_RUNG)
    aligned_lines, stats = align_track(stem_wav, coarse_items, model, tokenizer, aligner, vocab, device)
    elrc_text = render_enhanced_lrc(SPEC["title"], SPEC["artist"], SPEC["album"], aligned_lines)

    cover_bytes = download_and_prepare_cover(SPEC["cover_urls"], covers_dir / f"{SPEC['dst_stem']}.jpg")
    rg_gain_db, rg_peak = measure_ebur128(ffmpeg, env, mp3_path)

    lrc_path.write_text(elrc_text, encoding="utf-8")
    write_clean_id3(mp3_path, SPEC, cover_bytes, rg_gain_db, rg_peak, elrc_text)

    silent_starts = measure_silent_starts(stem_wav, aligned_lines)
    cover_kb = len(cover_bytes) // 1024 if cover_bytes else 0
    print(
        f"[OK] {mp3_path.name} | RG={rg_gain_db:+.2f}dB Peak={rg_peak:.3f} | "
        f"Cover={cover_kb}KB | Lines={stats['aligned_lines']} Words={stats['aligned_words']} "
        f"Score={stats['mean_word_score']:.2f} | SilentStarts={silent_starts}"
    )

    # Save audit summary
    out_json = ROOT / "tools" / "review_sources" / "batch4_mastering_report.json"
    out_json.write_text(
        json.dumps(
            {
                "track": mp3_path.name,
                "rg_gain_db": rg_gain_db,
                "rg_peak": rg_peak,
                "cover_kb": cover_kb,
                "silent_starts": silent_starts,
                **stats,
            },
            indent=2,
            ensure_ascii=False,
        ),
        encoding="utf-8",
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
