"""Safely back up old The Wonder Of You and master the full 02:32.69 Official Audio version."""

from __future__ import annotations

import json
import pathlib
import shutil
import sys
import numpy as np
import soundfile as sf
import torch
import torchaudio
from mutagen.id3 import ID3

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env
from align_lyrics_mms import align_track, parse_synced_lrc_text, render_enhanced_lrc
from run_mastering_and_sync import measure_ebur128, write_clean_id3
from run_mastering_batch2 import measure_silent_starts

ROOT = pathlib.Path(__file__).resolve().parent.parent

COARSE_LRC_WONDER_V2 = """[00:00.50] (Instrumental Intro)
[00:07.00] Oh, oh, oh
[00:14.40] When no one else can understand me
[00:19.80] When everything I do is wrong
[00:25.00] You give me hope and consolation
[00:30.20] You give me strength to carry on
[00:34.20] And you're always there
[00:37.30] To lend a hand in everything I do
[00:45.10] That's the wonder
[00:49.50] The wonder of you
[00:53.80] (Wonder of you)
[00:56.80] And when you smile, the world is brighter
[01:02.20] You touch my hand, and I'm a king
[01:07.40] Your kiss to me is worth a fortune
[01:12.70] Your love for me is everything
[01:16.80] I guess I'll never know
[01:19.80] The reason why
[01:22.60] You love me as you do
[01:27.40] That's the wonder
[01:31.80] The wonder of you
[01:36.80] (Instrumental Interlude)
[01:42.20] Oh, oh, oh, oh
[01:47.30] Oh, oh, oh, oh
[01:52.50] Oh, oh, oh, oh
[01:58.60] I guess I'll never know the reason why
[02:04.60] You love me as you do
[02:09.50] That's the wonder
[02:13.80] The wonder of you
"""

SPEC = {
    "dst_stem": "The Wonder Of You",
    "title": "The Wonder Of You",
    "artist": "Elvis Presley",
    "album": "On Stage",
    "year": "1970",
    "genre": "Pop / Rock",
    "composer": "Baker Knight",
    "track_no": "31/35",
}


def main() -> int:
    tools, env = build_tool_env()
    ffmpeg = tools["ffmpeg"]
    music_dir = ROOT / "Music"
    mp3_path = music_dir / "The Wonder Of You.mp3"
    lrc_path = music_dir / "The Wonder Of You.lrc"
    inbox_mp3 = ROOT / "tools" / "review_sources" / "inbox" / "The Wonder of You (Official Audio).mp3"
    stem_wav = ROOT / "tools" / "stems" / "vocals16k" / "The Wonder of You (Official Audio).wav"

    if not inbox_mp3.exists() or not stem_wav.exists():
        print("ERROR: Missing inbox MP3 or Demucs vocal stem", file=sys.stderr)
        return 1

    # 1. Reversible backup of old cut inside _backup_music_orig/ (preserve original backup if already created)
    backup_dir = ROOT / "_backup_music_orig" / "20261123_223900_wonder_of_you_old"
    backup_dir.mkdir(parents=True, exist_ok=True)
    if mp3_path.exists() and not (backup_dir / mp3_path.name).exists():
        shutil.copy2(mp3_path, backup_dir / mp3_path.name)
    if lrc_path.exists() and not (backup_dir / lrc_path.name).exists():
        shutil.copy2(lrc_path, backup_dir / lrc_path.name)

    # Extract existing verified 1024x1024 APIC cover art before replacing audio
    cover_bytes = None
    old_mp3 = backup_dir / mp3_path.name
    if old_mp3.exists():
        old_tags = ID3(str(old_mp3))
        for k, frame in old_tags.items():
            if k.startswith("APIC"):
                cover_bytes = frame.data
                break
    if not cover_bytes:
        print("ERROR: Could not extract existing 1024x1024 APIC cover art", file=sys.stderr)
        return 1

    # Inspect 0..14s RMS on the new vocal stem
    wav, sr = sf.read(str(stem_wav), dtype="float32")
    if wav.ndim > 1:
        wav = np.mean(wav, axis=1)
    hop = int(sr * 0.5)
    print("=== NEW STEM INTRO RMS (0..15s) ===")
    for idx in range(0, 30):
        seg = wav[idx * hop : (idx + 1) * hop]
        rms = float(np.sqrt(np.mean(seg ** 2) + 1e-12))
        if rms > 0.01 or idx in (0, 26, 27, 28):
            print(f"  t={idx * 0.5:4.1f}s rms={rms:.4f}")

    # 2. Replace Music/The Wonder Of You.mp3 with Official Audio copy
    shutil.copy2(inbox_mp3, mp3_path)

    # 3. MMS_FA acoustic word-level alignment
    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"Loading torchaudio MMS_FA acoustic aligner on {device}...")
    bundle = torchaudio.pipelines.MMS_FA
    model = bundle.get_model().to(device).eval()
    tokenizer = bundle.get_tokenizer()
    aligner = bundle.get_aligner()
    vocab = bundle.get_dict()

    coarse_items = parse_synced_lrc_text(COARSE_LRC_WONDER_V2)
    aligned_lines, stats = align_track(stem_wav, coarse_items, model, tokenizer, aligner, vocab, device)
    elrc_text = render_enhanced_lrc(SPEC["title"], SPEC["artist"], SPEC["album"], aligned_lines)

    # 4. Measure EBU R128 ReplayGain and embed clean ID3v2.3 + .lrc
    rg_gain_db, rg_peak = measure_ebur128(ffmpeg, env, mp3_path)
    lrc_path.write_text(elrc_text, encoding="utf-8")
    write_clean_id3(mp3_path, SPEC, cover_bytes, rg_gain_db, rg_peak, elrc_text)

    silent_starts = measure_silent_starts(stem_wav, aligned_lines)
    print(
        f"[OK] {mp3_path.name} | RG={rg_gain_db:+.2f}dB Peak={rg_peak:.3f} | "
        f"Cover={len(cover_bytes)//1024}KB | Lines={stats['aligned_lines']} Words={stats['aligned_words']} "
        f"Score={stats['mean_word_score']:.2f} | SilentStarts={silent_starts}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
