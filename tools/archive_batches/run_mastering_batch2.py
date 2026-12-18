"""Master metadata, 1024x1024 cover art, EBU R128 ReplayGain (-14 LUFS), and MMS_FA+4ms LRC sync for batch 2 tracks."""

from __future__ import annotations

import argparse
import json
import pathlib
import re
import soundfile as sf
import torch
import torchaudio

from align_lyrics_mms import align_track, build_rms_envelope, parse_synced_lrc_text, render_enhanced_lrc
from media_common import build_tool_env
from run_mastering_and_sync import measure_ebur128, write_clean_id3

TRACK_SPECS = [
    {
        "stem": "Beat It",
        "title": "Beat It",
        "artist": "Michael Jackson",
        "album": "Thriller",
        "year": "1982",
        "genre": "Pop / Rock",
        "composer": "Michael Jackson",
        "track_no": "11/27",
        "lrc_id": 17616727,
        "extra_cues": [(0, "(Instrumental Intro)"), (165000, "(Guitar Solo Interlude)")],
    },
    {
        "stem": "Blinding Lights",
        "title": "Blinding Lights",
        "artist": "The Weeknd",
        "album": "After Hours",
        "year": "2019",
        "genre": "Synth-Pop / R&B",
        "composer": "Abel Tesfaye, Ahmad Balshe, Jason Quenneville, Max Martin, Oscar Holter",
        "track_no": "12/27",
        "lrc_id": 26334151,
        "extra_cues": [(0, "(Synth Intro)")],
    },
    {
        "stem": "Corazón Sin Cara",
        "title": "Corazón Sin Cara",
        "artist": "Prince Royce",
        "album": "Prince Royce",
        "year": "2010",
        "genre": "Bachata / Latin Pop",
        "composer": "Geoffrey Royce Rojas",
        "track_no": "13/27",
        "lrc_id": 39952119,
        "extra_cues": [(0, "(Guitar Intro)")],
    },
    {
        "stem": "Cruel World",
        "title": "Cruel World",
        "artist": "Josh Homme",
        "album": "The Music of Red Dead Redemption 2 (Original Soundtrack)",
        "year": "2019",
        "genre": "Acoustic / Americana",
        "composer": "Daniel Lanois",
        "track_no": "14/27",
        "lrc_id": 26439416,
        "shift_all_ms": 750,
        "extra_cues": [(0, "(Acoustic Guitar Intro)")],
    },
    {
        "stem": "Enter Sandman",
        "title": "Enter Sandman",
        "artist": "Metallica",
        "album": "Metallica (Remastered)",
        "year": "1991",
        "genre": "Heavy Metal",
        "composer": "James Hetfield, Lars Ulrich, Kirk Hammett",
        "track_no": "15/27",
        "lrc_id": 27249256,
        "extra_cues": [(0, "(Guitar Intro)"), (180000, "(Guitar Solo Interlude)")],
    },
    {
        "stem": "Everything",
        "title": "Everything",
        "artist": "Michael Bublé",
        "album": "Call Me Irresponsible",
        "year": "2007",
        "genre": "Pop / Vocal Jazz",
        "composer": "Michael Bublé, Alan Chang, Amy Foster-Gillies",
        "track_no": "16/27",
        "lrc_id": 21085392,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
    {
        "stem": "Father Figure",
        "title": "Father Figure",
        "artist": "George Michael",
        "album": "Faith",
        "year": "1987",
        "genre": "Pop / R&B",
        "composer": "George Michael",
        "track_no": "17/27",
        "lrc_id": 39352119,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
    {
        "stem": "Hero",
        "title": "Hero",
        "artist": "Michael Kiwanuka",
        "album": "KIWANUKA",
        "year": "2019",
        "genre": "Psychedelic Soul",
        "composer": "Michael Kiwanuka, Brian Burton, Dean Josiah Cover",
        "track_no": "18/27",
        "lrc_id": 15941008,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
    {
        "stem": "Love Dramatic",
        "title": "Love Dramatic",
        "artist": "Masayuki Suzuki feat. Rikka Ihara",
        "album": "Love Dramatic",
        "year": "2019",
        "genre": "J-Pop / R&B",
        "composer": "Yoshiki Mizuno",
        "track_no": "19/27",
        "lrc_id": 15812976,
        "extra_cues": [],
    },
    {
        "stem": "Love Grows (Where My Rosemary Goes)",
        "title": "Love Grows (Where My Rosemary Goes)",
        "artist": "Edison Lighthouse",
        "album": "Love Grows (Where My Rosemary Goes)",
        "year": "1970",
        "genre": "Pop Rock",
        "composer": "Tony Macaulay, Barry Mason",
        "track_no": "20/27",
        "lrc_id": 14367535,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
    {
        "stem": "Ma Chérie",
        "title": "Ma Chérie ～愛しい君へ～",
        "artist": "MALICE MIZER",
        "album": "Ma Chérie ～愛しい君へ～",
        "year": "1996",
        "genre": "Visual Kei / Rock",
        "composer": "Mana",
        "track_no": "21/27",
        "lrc_id": 36044743,
        "extra_cues": [(0, "(Instrumental Intro)"), (97000, "(Instrumental Interlude)"), (248000, "(Instrumental Outro)")],
    },
    {
        "stem": "Out of Time",
        "title": "Out of Time",
        "artist": "The Weeknd",
        "album": "Dawn FM",
        "year": "2022",
        "genre": "City Pop / R&B",
        "composer": "Abel Tesfaye, Daniel Lopatin, Tomoko Aran, Tetsuro Oda",
        "track_no": "22/27",
        "lrc_id": 8837912,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
    {
        "stem": "Ride It",
        "title": "Ride It",
        "artist": "Jay Sean",
        "album": "My Own Way",
        "year": "2008",
        "genre": "R&B",
        "composer": "Jay Sean, Alan Sampson",
        "track_no": "23/27",
        "lrc_id": 12109069,
        "extra_cues": [(0, "(Instrumental Intro)"), (145000, "(Instrumental Interlude)")],
    },
    {
        "stem": "Smooth Criminal",
        "title": "Smooth Criminal",
        "artist": "Michael Jackson",
        "album": "Bad",
        "year": "1987",
        "genre": "Pop / Dance-Rock",
        "composer": "Michael Jackson",
        "track_no": "24/27",
        "lrc_id": 25416458,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
    {
        "stem": "Thunderstruck",
        "title": "Thunderstruck",
        "artist": "AC/DC",
        "album": "The Razors Edge",
        "year": "1990",
        "genre": "Hard Rock",
        "composer": "Angus Young, Malcolm Young",
        "track_no": "25/27",
        "lrc_id": 32782314,
        "extra_cues": [],
    },
    {
        "stem": "Uso",
        "title": "Uso (嘘)",
        "artist": "SID",
        "album": "Uso",
        "year": "2009",
        "genre": "J-Rock / Anime",
        "composer": "Yuya",
        "track_no": "26/27",
        "lrc_id": 15798454,
        "extra_cues": [(111800, "(Guitar Solo Interlude)")],
    },
    {
        "stem": "Watson",
        "title": "Watson",
        "artist": "Petite Meller feat. Oslo Green",
        "album": "Cyberpunk: Edgerunners 2 (Original Series Soundtrack)",
        "year": "2026",
        "genre": "Indie Pop / Soundtrack",
        "composer": "Petite Meller, Idan Abrahamson, Oslo Green",
        "track_no": "27/27",
        "lrc_id": 39825010,
        "extra_cues": [(0, "(Instrumental Intro)")],
    },
]


CURATED_COARSES: dict[str, list[tuple[int, str, bool]]] = {
    "Ride It": [
        (0, "(Instrumental Intro)", True),
        (30660, "It's been about a month and 20 days", False),
        (32980, "And we're going round and round just playing silly games", False),
        (35500, "Now you're saying, slow it down, not right now", False),
        (38880, "Then ya wink at me and walk away", False),
        (40740, "Let it be, let it be, let it be known", False),
        (43860, "Hold on, don't go", False),
        (46080, "Touching and teasing me, telling me no", False),
        (49180, "But this time, I need to feel you", False),
        (51840, "(Ride it) we're all alone", False),
        (54080, "(Ride it) just lose control", False),
        (56700, "(Ride it, ride it) touch my soul", False),
        (59340, "(Ride it, ride it) let me feel you", False),
        (62200, "(Ride it) turn the lights down low", False),
        (64520, "(Ride it) from head to toe", False),
        (67100, "(Ride it, ride it) touch my soul", False),
        (69780, "(Ride it, ride it) let me feel you", False),
        (72380, "Movida was the club on the Saturday", False),
        (73920, "Ya actin' like a diva sayin' you don't wanna pay", False),
        (76700, "It's gotta be ya fiesty style, raised eyebrow", False),
        (79920, "I love it when you look at me that way", False),
        (81980, "Now we're in, you order a Mojito at the bar", False),
        (84460, "You re-apply lippy 'cause it came off on the glass", False),
        (87080, "The DJ plays your favorite song, Kanye's on", False),
        (90560, "Now ya beckoning for me to dance", False),
        (92320, "Pullin' me, pullin' me, pullin' me close", False),
        (95560, "Just close your eyes girl", False),
        (98020, "Whispering, tellin' me, \"We gotta go\"", False),
        (101420, "Won't you take me home, I want to", False),
        (103800, "(Ride it) we're all alone", False),
        (106360, "(Ride it) just lose control", False),
        (108580, "(Ride it, ride it) touch my soul", False),
        (111520, "(Ride it, ride it) let me feel you", False),
        (113760, "(Ride it) turn the lights down low", False),
        (116260, "(Ride it) from head to toe", False),
        (118740, "(Ride it, ride it) touch my soul", False),
        (121240, "(Ride it, ride it) let me feel you", False),
        (123960, "Everything was right until her phone began to ring", False),
        (126340, "She takes it to the corner, that's when I start wondering", False),
        (128760, "I can hear her shouting, banging fists against the door", False),
        (131580, "Yelling \"Yo, it's over, I can't take it any more\"", False),
        (134040, "Then I walk away and act all nonchalant and chill", False),
        (136760, "I ain't tryna get all caught up in her mess for real", False),
        (139300, "But she came on out and backed me up against the wall", False),
        (141900, "She said, \"I know you heard but I'll make you forget it all\"", False),
        (145000, "(Instrumental Interlude)", True),
        (155560, "Baby, let me feel you", False),
        (157680, "(Ride it) we're all alone", False),
        (160260, "(Ride it) just lose control", False),
        (162200, "(Ride it, ride it) touch my soul", False),
        (165060, "(Ride it, ride it) let me feel you", False),
        (167960, "(Ride it) turn the lights down low", False),
        (170480, "(Ride it) from head to toe", False),
        (173000, "(Ride it, ride it) touch my soul", False),
        (175420, "(Ride it, ride it) let me feel you", False),
    ],
    "Watson": [
        (0, "(Instrumental Intro)", True),
        (29560, "Didn't mean to sound arrogant", False),
        (32360, "Suddenly, we don't feel the same", False),
        (36520, "All I needed was to get it straight", False),
        (39060, "How I feel, even complicated", False),
        (43340, "Everything that I long to be", False),
        (46420, "You and me, there's more than meets the eye", False),
        (50700, "Everything that I long to be", False),
        (53640, "I see you and I", False),
        (57500, "I'm wandering on the city harbor", False),
        (63920, "Now possibly, I will see you in Watson", False),
        (71000, "Run away with me", False),
        (74500, "You're my West Coast problem", False),
        (78280, "No, finally", False),
        (80780, "We are going home", False),
        (88180, "We are going home", False),
        (100120, "Watch the ceiling, try to manifest", False),
        (103080, "Brighter days, then I see your face", False),
        (107840, "Chewing cable on a rainy day", False),
        (110140, "You tap my shoulder like you know my name", False),
        (114640, "Is it funny how the city changed?", False),
        (117400, "People leave, they walk outside your frame", False),
        (121720, "Looking up and all you see is clear", False),
        (124460, "Who I was and what I can become", False),
        (129380, "I'm wandering on the city harbor", False),
        (135040, "Now possibly, I will see you in Watson", False),
        (142260, "Oh, once again, I'll lose it all", False),
        (149580, "Once again, I'll lose it all", False),
        (154520, "I'm waiting for this love", False),
        (157730, "Once again, I'll lose it", False),
        (160280, "Once again, I'll lose it", False),
        (163920, "Once again, I'll lose it all", False),
        (169100, "Begging for this love", False),
        (172090, "Once again, I'll lose it all", False),
        (175580, "Again, I'll lose it all", False),
        (179580, "Again, I'll lose it all", False),
    ],
}

ROMAJI_REPLACEMENTS: dict[str, list[str]] = {
    "Love Dramatic": [
        "Oh love me Mister",
        "Oh Mister",
        "Yume ja nai nara kikasete",
        "Nee Mister mou Mister",
        "Jirasareru hodo setsunai",
        "Omoi dake ga abaredasu",
        "Sono shisen ni makesou ni naru",
        "Futari dake no abunai Game",
        "Love is war, love is war, love is war",
        "Odorasete doramatikku wa kore kara",
        "Ijiwaru na koi no yokan shibireru",
        "Fureta yubi no saki ga unmei o machiwabite iru",
        "Anata ni iwasetai",
        "Kokoro no kabe o",
        "Yaburu ai no kokuhaku",
        "Oh love me Mister",
        "Oh Mister",
        "Yume ja nai nara kikasete",
        "Nee Mister mou Mister",
        "Jirasareru hodo setsunai",
        "Omoi dake ga abaredasu",
        "Sono shisen ni makesou ni naru",
        "Futari dake no abunai game",
        "Love is war, love is war, love is war",
        "Madowasete sono ki ga nai soburi de",
        "Otagai ni kakehiki o enjiteru",
        "Furui eiga no you na",
        "Yasashii ketsumatsu wa iranai",
        "Uso sae kobamanai",
        "Ai ni dakarete",
        "Motto kowarete mitai",
        "Oh love me Mister",
        "Oh Mister",
        "Kirei na yokogao misete",
        "Nee Mister mou Mister",
        "Kuchizuke made ga tookute",
        "Utsukushisa ni kakusareta",
        "Pyua na dake ja nai hitomi ni",
        "Nomikomareru abunai game",
        "Love is war, love is war, love is war",
        "Anata wa itsumade",
        "Kotae iwanai no",
        "Ai no himitsu ima sugu akashite",
        "Oh love me",
        "Oh love me Mister",
        "Oh Mister",
        "Yume ja nai nara kikasete",
        "Nee Mister mou Mister",
        "Anata no itoshii koe de",
        "Omoi wa mou tomaranai",
        "Isso subete ubaisatte",
        "Futari dake no abunai Game",
        "Love is war, love is war, love is war",
        "Love is war, love is war, love is war",
        "Love is war, love is war, love is war",
        "Wow, Mister",
        "Wow, Mister",
    ],
    "Uso": [
        "Ano hi mita sora akaneiro no sora o",
        "Nee kimi wa oboete imasu ka",
        "Yakusoku chigiri shoka no kaze ga tsutsumu",
        "Futari yorisotta",
        "Muri na egao no ura nobita kage o kakumau",
        "Dakara kizukanu you ni saisei o erabu",
        "Teeburu no ue no furuenai shirase machi tsuzukete",
        "Kuuhaku no yoru mo kuru hazu no nai asa mo",
        "Zenbu wakattetanda",
        "Ano hi mita sora akaneiro no sora mo",
        "Nee kimi wa wasureta no deshou",
        "Yakusoku chigiri shoka no kaze ni kieta",
        "Futari modorenai",
        "Oto mo iro mo ondo mo",
        "Hanbun ni natta kono heya",
        "Kyou mo chirakashite wa",
        "Yure tsukare nemuru",
        "\"Jouzu ni damashite ne, uso wa kirai de suki\" kimi no kotoba",
        "Imagoro ni natte kimochi wa itai hodo",
        "Dakara bokura sayonara",
        "Itsuka mata ne to te o furiatta kedo",
        "Mou au koto wa nai no deshou",
        "Saigo no uso wa yasashii uso deshita wasurenai",
        "Ano hi mita sora akaneiro no sora o",
        "Nee itsuka omoidasu deshou",
        "Hatasenakatta yakusoku o daite",
        "Futari arukidasu",
    ],
}


def prepare_coarse_items(spec: dict, raw_synced: str) -> list[dict]:
    stem = spec["stem"]
    if stem in CURATED_COARSES:
        return [
            {"time_ms": t_ms, "text": txt, "is_cue": is_cue}
            for t_ms, txt, is_cue in sorted(CURATED_COARSES[stem], key=lambda x: x[0])
        ]

    items = parse_synced_lrc_text(raw_synced)
    shift_all = int(spec.get("shift_all_ms", 0))
    cleaned: list[dict] = []
    vocal_texts = ROMAJI_REPLACEMENTS.get(stem)
    vocal_idx = 0

    for it in items:
        if it["is_cue"]:
            cleaned.append(it)
            continue
        t_ms = it["time_ms"] + shift_all
        txt = it["text"]
        if vocal_texts is not None:
            if vocal_idx >= len(vocal_texts):
                raise RuntimeError(f"Romaji count mismatch for {stem}: {vocal_idx} vs {len(vocal_texts)}")
            txt = vocal_texts[vocal_idx]
            vocal_idx += 1

        if stem == "Blinding Lights" and txt == "Yeah" and t_ms < 16000:
            t_ms = 13820
        elif stem == "Corazón Sin Cara":
            txt = txt.replace("Sincerly, Royce", "Sincerely, Royce")
        elif stem == "Love Grows (Where My Rosemary Goes)":
            if txt.startswith("It keeps growing"):
                t_ms = 141400
            elif txt.startswith("If you've met her"):
                t_ms = 150800
            elif txt.startswith("La, la, la, believe it"):
                t_ms = 160000
            elif txt.startswith("Nobody knows like me"):
                continue
        elif stem == "Ma Chérie":
            if "abonne-toi" in txt.lower():
                continue
            txt = txt.replace("♡♡♡ ", "")
        elif stem == "Smooth Criminal":
            if txt == "Cha" and t_ms < 25000:
                continue

        cleaned.append({"time_ms": max(0, t_ms), "text": txt, "is_cue": False})

    if vocal_texts is not None and vocal_idx != len(vocal_texts):
        raise RuntimeError(f"Romaji count unused for {stem}: used {vocal_idx} of {len(vocal_texts)}")

    for cue_ms, cue_txt in spec.get("extra_cues", []):
        cleaned.append({"time_ms": cue_ms, "text": cue_txt, "is_cue": True})

    cleaned.sort(key=lambda x: x["time_ms"])
    return cleaned


def measure_silent_starts(stem_wav: pathlib.Path, aligned_lines: list[dict]) -> tuple[int, list[str]]:
    wav_np, _ = sf.read(str(stem_wav), dtype="float32")
    if wav_np.ndim > 1:
        wav_np = wav_np.mean(axis=1)
    rms_env = build_rms_envelope(torch.from_numpy(wav_np).unsqueeze(0))
    pk = float(rms_env.max().item()) if rms_env.numel() else 0.1
    thr = max(pk * 0.025, 0.0022)
    silent = []
    for ln in aligned_lines:
        if ln["is_cue"] or not ln["words"]:
            continue
        t_ms = ln["time_ms"]
        s = max(0, int((t_ms - 10) / 10))
        e = min(int(rms_env.numel()), int((t_ms + 320) / 10))
        local_mx = float(rms_env[s:e].max().item()) if e > s else 0.0
        if local_mx < thr:
            silent.append(f"@{t_ms}ms '{ln['text'][:35]}' rms={local_mx:.4f}<{thr:.4f}")
    return len(silent), silent


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", nargs="*", help="Only process specified track stems.")
    args = parser.parse_args()
    only_set = set(args.only) if args.only else None

    tools, env = build_tool_env()
    ffmpeg = tools["ffmpeg"]
    music_dir = pathlib.Path("Music")
    covers_dir = pathlib.Path("tools/review_sources/covers_batch2")
    stems_dir = pathlib.Path("tools/stems/vocals16k")

    lrclib_dump = json.loads(pathlib.Path("tools/review_sources/batch2_lrclib_full.json").read_text(encoding="utf-8"))

    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"Loading torchaudio MMS_FA acoustic aligner on {device}...")
    bundle = torchaudio.pipelines.MMS_FA
    model = bundle.get_model().to(device).eval()
    tokenizer = bundle.get_tokenizer()
    aligner = bundle.get_aligner()
    vocab = bundle.get_dict()

    out_path = pathlib.Path("tools/review_sources/batch2_sync_report.json")
    existing_by_stem = {}
    if only_set and out_path.exists():
        for rec in json.loads(out_path.read_text(encoding="utf-8")):
            existing_by_stem[rec["stem"]] = rec

    report_rows = []
    for spec in TRACK_SPECS:
        stem = spec["stem"]
        if only_set and stem not in only_set:
            if stem in existing_by_stem:
                report_rows.append(existing_by_stem[stem])
            continue
        mp3_path = music_dir / f"{stem}.mp3"
        lrc_path = music_dir / f"{stem}.lrc"
        wav_path = stems_dir / f"{stem}.wav"
        cover_path = covers_dir / f"{stem}.jpg"

        if not mp3_path.exists():
            raise FileNotFoundError(f"Missing MP3: {mp3_path}")
        if not wav_path.exists():
            raise FileNotFoundError(f"Missing Demucs stem: {wav_path}")

        cand = next((x for x in lrclib_dump[stem] if x.get("id") == spec["lrc_id"]), None)
        if not cand or not cand.get("syncedLyrics"):
            raise RuntimeError(f"Missing LRCLIB id={spec['lrc_id']} for {stem}")

        coarse_items = prepare_coarse_items(spec, cand["syncedLyrics"])
        aligned_lines, stats = align_track(wav_path, coarse_items, model, tokenizer, aligner, vocab, device)
        elrc_text = render_enhanced_lrc(spec["title"], spec["artist"], spec["album"], aligned_lines)

        cover_bytes = cover_path.read_bytes()
        rg_gain_db, rg_peak = measure_ebur128(ffmpeg, env, mp3_path)

        lrc_path.write_text(elrc_text, encoding="utf-8")
        write_clean_id3(mp3_path, spec, cover_bytes, rg_gain_db, rg_peak, elrc_text)

        n_silent, silent_notes = measure_silent_starts(wav_path, aligned_lines)
        row = {
            "stem": stem,
            "title": spec["title"],
            "artist": spec["artist"],
            "year": spec["year"],
            "rg_gain_db": rg_gain_db,
            "rg_peak": rg_peak,
            "cover_kb": len(cover_bytes) // 1024,
            "silent_starts": n_silent,
            "silent_notes": silent_notes[:5],
            **stats,
        }
        report_rows.append(row)
        print(
            f"[OK] {stem:36s} | lines={stats['aligned_lines']:3d} words={stats['aligned_words']:4d} "
            f"score={stats['mean_word_score']:.3f} | silent={n_silent} | RG={rg_gain_db:+.2f}dB Pk={rg_peak:.3f}"
        )
        for note in silent_notes[:4]:
            print(f"     ! {note}")

    out_path = pathlib.Path("tools/review_sources/batch2_sync_report.json")
    out_path.write_text(json.dumps(report_rows, ensure_ascii=False, indent=2), encoding="utf-8")
    print("MASTERED BATCH 2 COMPLETE ->", out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
