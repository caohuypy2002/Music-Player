"""Master ID3 tags, 1024x1024 cover art, -14.0 LUFS ReplayGain & MMS_FA word-synced ELRC for batch 3 tracks (28/34..34/34)."""

from __future__ import annotations

import argparse
import json
import pathlib
import sys
import torch
import torchaudio

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env
from align_lyrics_mms import align_track, parse_synced_lrc_text, render_enhanced_lrc
from run_mastering_and_sync import measure_ebur128, write_clean_id3
from run_mastering_batch2 import measure_silent_starts

BATCH3_COARSES: dict[str, str] = {
    "A Horse With No Name": """[00:07.80] On the first part of the journey
[00:12.06] I was looking at all the life
[00:16.02] There were plants and birds and rocks and things
[00:20.24] There was sand and hills and rings
[00:24.28] The first thing I met was a fly with a buzz
[00:28.04] And the sky with no clouds
[00:32.04] The heat was hot and the ground was dry
[00:35.66] But the air was full of sound
[00:39.78] I've been through the desert on a horse with no name
[00:43.28] It felt good to be out of the rain
[00:46.90] In the desert you can remember your name
[00:50.78] 'Cause there ain't no one for to give you no pain
[00:55.42] La, la, la, la la, la, la, la, la, la
[01:03.06] La, la, la, la la, la, la, la, la, la
[01:10.30] After two days in the desert sun
[01:14.20] My skin began to turn red
[01:18.00] After three days in the desert fun
[01:21.66] I was looking at a river bed
[01:25.54] And the story it told of a river that flowed
[01:29.72] Made me sad to think it was dead
[01:33.30] You see, I've been through the desert on a horse with no name
[01:37.00] It felt good to be out of the rain
[01:40.72] In the desert you can remember your name
[01:44.66] Because there ain't no one for to give you no pain
[01:49.00] La, la, la, la la, la, la, la, la, la
[01:56.52] La, la, la, la la, la, la, la, la, la
[02:03.50] (Guitar Interlude)
[02:19.66] After nine days I let the horse run free
[02:23.16] 'Cause the desert had turned to sea
[02:27.36] There were plants and birds and rocks and things
[02:31.28] There was sand and hills and rings
[02:35.42] The ocean is a desert with its life underground
[02:38.90] And a perfect disguise above
[02:42.68] Under the cities lies a heart made of ground
[02:46.40] But the humans will give no love
[02:50.24] You see, I've been through the desert on a horse with no name
[02:54.24] It felt good to be out of the rain
[02:58.08] In the desert you can remember your name
[03:01.84] 'Cause there ain't no one for to give you no pain
[03:06.20] La, la, la, la la, la, la, la, la, la
[03:13.60] La, la, la, la la, la, la, la, la, la
[03:21.34] La, la, la, la la, la, la, la, la, la
[03:28.98] La, la, la, la la, la, la, la, la, la
[03:37.06] La, la, la, la la, la, la, la, la, la
[03:44.32] La, la, la, la la, la, la, la, la, la
[03:52.40] La, la, la, la la, la, la, la, la, la
""",

    "Out of Touch": """[00:00.50] (Instrumental Intro)
[00:40.28] Shake it up is all that we know
[00:44.22] Using bodies up as we go
[00:48.40] I'm waking up to fantasy
[00:52.08] The shades all around aren't the colors we used to see
[00:56.78] Broken ice still melts in the sun
[01:00.54] And ties that are broken can often be one again
[01:04.96] We're soul alone
[01:06.70] And soul really matters to me
[01:10.54] Take a look around
[01:12.64] You're out of touch
[01:14.80] I'm out of time (time)
[01:17.12] But I'm out of my head when you're not around
[01:20.54] You're out of touch
[01:23.26] I'm out of time (time)
[01:24.70] But I'm out of my head when you're not around
[01:29.50] Oh, oh-oh-oh, oh-oh-oh
[01:35.38] Reaching out for something to hold
[01:39.02] Looking for a love where the climate is cold
[01:43.82] Manic moves and drowsy dreams
[01:47.24] Living in the middle between the two extremes
[01:52.12] Smoking guns hot to the touch
[01:55.44] Would cool down if we didn't use them so much, yeah
[02:00.14] We're soul alone
[02:02.18] And soul really matters to me
[02:05.68] Too much
[02:08.12] You're out of touch
[02:10.20] I'm out of time (time)
[02:12.46] But I'm out of my head when you're not around
[02:16.00] You're out of touch
[02:17.96] I'm out of time (time)
[02:20.08] But I'm out of my head when you're not around
[02:24.36] Oh, oh-oh-oh, oh-oh-oh
[02:29.80] Ooh, ooh-ooh-ooh-ooh
[02:33.12] Oh, oh-oh-oh, oh-oh-oh
[02:44.48] (Out of touch, out of touch)
[02:53.74] You're out of touch
[02:55.70] I'm out of time
[02:57.90] But I'm out of my head when you're not around
[03:02.10] (You're out of touch)
[03:03.88] I'm out of time (time)
[03:06.50] (But I'm out of my head when you're not around) around
[03:10.08] (You're out of touch) we're soul alone, girl
[03:12.80] (I'm out of time)
[03:14.48] But I'm out of my head when you're not around (not around)
[03:19.12] (You're out of touch)
[03:20.64] (I'm out of time) out of touch
[03:22.76] (But I'm out of my head when you're not around) out of time, girl
[03:26.86] (You're out of touch)
[03:28.60] Reach out for something to hold (time)
[03:31.40] (But I'm out of my head when you're not around) too cold, girl
[03:35.20] (You're out of touch) too cold, girl
[03:37.50] (I'm out of time) too cold, girl
[03:40.20] Yeah, hope you will listen (not around)
[03:44.20] (You're out of touch) out of touch
[03:46.70] (I'm out of time) out of time, out of touch
[03:48.90] (But I'm out of my head when you're not around)
[03:52.70] (You're out of touch) yeah
[03:54.40] I'm out of time (time)
[03:56.50] (But I'm out of my head when you're not around)
""",

    "Bohemian Rhapsody": """[00:02.08] Is this the real life?
[00:05.74] Is this just fantasy?
[00:09.22] Caught in a landslide, no escape from reality
[00:16.72] Open your eyes, look up to the skies and see
[00:26.80] I'm just a poor boy, I need no sympathy
[00:32.68] Because I'm easy come, easy go, little high, little low
[00:40.04] Any way the wind blows doesn't really matter to me, to me
[00:57.40] Mama, just killed a man
[01:03.80] Put a gun against his head, pulled my trigger, now he's dead
[01:10.92] Mama, life had just begun
[01:17.22] But now I've gone and thrown it all away
[01:24.40] Mama, ooh, didn't mean to make you cry
[01:34.20] If I'm not back again this time tomorrow
[01:39.20] Carry on, carry on as if nothing really matters
[01:46.50] (Instrumental Break)
[01:56.70] Too late, my time has come
[02:03.16] Sends shivers down my spine, body's aching all the time
[02:10.20] Goodbye, everybody, I've got to go
[02:16.68] Gotta leave you all behind and face the truth
[02:23.84] Mama, ooh (any way the wind blows)
[02:30.20] I don't wanna die
[02:33.50] I sometimes wish I'd never been born at all
[02:43.50] (Instrumental Guitar Solo)
[03:07.92] I see a little silhouetto of a man
[03:10.72] Scaramouche, Scaramouche, will you do the Fandango?
[03:14.54] Thunderbolt and lightning, very, very frightening me
[03:18.50] (Galileo) Galileo, (Galileo) Galileo, Galileo Figaro, magnifico
[03:24.50] I'm just a poor boy, nobody loves me
[03:27.82] He's just a poor boy from a poor family
[03:30.80] Spare him his life from this monstrosity
[03:35.80] Easy come, easy go, will you let me go?
[03:38.64] Bismillah! No, we will not let you go (let him go)
[03:42.40] Bismillah! We will not let you go (let him go)
[03:45.60] Bismillah! We will not let you go (let me go)
[03:48.56] Will not let you go (let me go)
[03:50.08] Never, never, never, never let me go
[03:53.50] No, no, no, no, no, no, no
[03:55.80] Oh, mamma mia, mamma mia
[03:57.66] Mamma mia, let me go
[03:59.26] Beelzebub has a devil put aside for me, for me, for me
[04:09.50] (Instrumental Hard Rock Interlude)
[04:16.80] So you think you can stone me and spit in my eye?
[04:22.48] So you think you can love me and leave me to die?
[04:27.32] Oh, baby, can't do this to me, baby
[04:34.28] Just gotta get out, just gotta get right outta here
[04:40.50] (Instrumental Bridge)
[04:57.00] Ooh, ooh yeah, ooh yeah
[05:04.84] Ooh, ooh
[05:13.72] Nothing really matters, anyone can see
[05:20.70] Nothing really matters
[05:24.72] Nothing really matters to me
[05:45.00] Any way the wind blows
""",

    "Don't Stop Me Now": """[00:02.58] Tonight I'm gonna have myself a real good time
[00:09.88] I feel alive
[00:12.24] And the world I'll turn it inside out, yeah
[00:22.46] I'm floating around in ecstasy
[00:27.52] So, (don't stop me now)
[00:32.50] (Don't stop me)
[00:34.38] 'Cause I'm having a good time, having a good time
[00:38.00] I'm a shooting star leaping through the sky like a tiger
[00:41.44] Defying the laws of gravity
[00:45.28] I'm a racing car passing by like Lady Godiva
[00:49.20] I'm gonna go, go, go, there's no stopping me
[00:54.04] I'm burnin' through the sky, yeah
[00:57.66] 200 degrees, that's why they call me Mister Fahrenheit
[01:01.94] I'm travelling at the speed of light
[01:04.80] I wanna make a supersonic man out of you
[01:08.38] (Don't stop me now)
[01:10.66] I'm having such a good time
[01:13.24] I'm having a ball
[01:14.66] (Don't stop me now)
[01:16.58] If you wanna have a good time
[01:18.92] Just give me a call
[01:20.74] (Don't stop me now)
[01:22.68] 'Cause I'm having a good time
[01:24.04] (Don't stop me now)
[01:25.88] Yes, I'm havin' a good time
[01:27.00] I don't want to stop at all, yeah
[01:31.00] I'm a rocket ship on my way to Mars on a collision course
[01:35.48] I am a satellite I'm out of control
[01:38.64] I am a sex machine ready to reload like an atom bomb
[01:43.42] About to oh, oh, oh, oh, oh, explode
[01:47.98] I'm burnin' through the sky, yeah
[01:51.18] 200 degrees, that's why they call me Mister Fahrenheit
[01:55.88] I'm travelling at the speed of light
[01:58.20] I wanna make a supersonic woman of you
[02:03.28] (Don't stop me, don't stop me, don't stop me) Hey, hey, hey
[02:06.58] (Don't stop me, don't stop me, ooh, ooh, ooh) I like it
[02:09.38] (Don't stop me, don't stop me) Have a good time, good time
[02:12.78] (Don't stop me, don't stop me) Woah
[02:16.10] Let loose, honey, all right
[02:19.50] (Instrumental Guitar Solo)
[02:31.40] Oh, I'm burnin' through the sky, yeah
[02:35.50] 200 degrees, that's why they call me Mister Fahrenheit (hey)
[02:39.50] I'm travelling at the speed of light
[02:42.50] I wanna make a supersonic man out of you (hey, hey)
[02:46.10] (Don't stop me now)
[02:47.50] I'm having such a good time
[02:50.44] I'm having a ball
[02:52.46] (Don't stop me now)
[02:54.24] If you wanna have a good time (ooh, alright)
[02:56.90] Just give me a call
[02:58.86] (Don't stop me now)
[03:00.20] 'Cause I'm having a good time (hey, hey)
[03:00.86] (Don't stop me now)
[03:02.72] Yes, I'm havin' a good time
[03:04.40] I don't want to stop at all
[03:10.50] Ah, da, da, da, da
[03:13.50] Da, da, ah, ah
[03:16.14] Ah, da, da, ah, ah, ah
[03:21.00] Ah, da, da
[03:24.00] Ah, da, da, ah, ah
[03:28.00] Ooh, ooh-ooh, ooh-ooh
""",

    "Father to Son": """[00:00.50] (Instrumental Intro)
[00:23.08] A word in your ear
[00:26.22] From father to son
[00:30.26] Hear the word that I say
[00:35.74] I fought with you
[00:38.88] Fought on your side
[00:42.58] Long before you were born
[00:47.44] Joyful the sound
[00:50.48] The word goes around
[00:52.95] From father to son to son
[01:00.50] And the voice is so clear
[01:03.60] Time after time it keeps
[01:06.30] Calling you, calling you on
[01:12.90] Don't destroy what you see
[01:16.36] Your country to be
[01:18.12] Just keep building on the ground
[01:21.64] That's been won
[01:25.08] Kings will be crowned
[01:28.05] And the word goes around
[01:31.14] From father to son to son
[01:36.80] (Instrumental Break)
[01:48.28] Won't you hear us sing
[01:54.30] Our family song?
[01:58.20] (Ba, ba, ba, ba) ooh, yeah
[02:01.80] (Ba, ba, ba, ba)
[02:05.80] Now we hand it on
[02:12.20] But I've heard it all before
[02:19.62] Take this letter that I give you
[02:25.66] Take it, sonny, hold it high
[02:30.92] You won't understand a word that's in it
[02:36.20] But you'll write it all again before you die
[02:50.50] (Instrumental Guitar Solo)
[04:05.18] A word in your ear
[04:10.12] From father to son
[04:12.90] Funny you don't hear
[04:15.80] A single word that I say
[04:21.30] But my letter to you
[04:24.80] Will stay by your side
[04:26.75] Through the years
[04:28.72] Till the loneliness is gone
[04:34.76] Sing if you will
[04:39.04] But the air you breathe
[04:43.76] I live to give you
[04:48.20] Father to son
[04:51.46] Father to son, to son
[04:56.60] Joyful the sound
[05:00.78] Word goes around
[05:03.98] Father to son to son
[05:10.50] Kings will be crowned
[05:13.82] Earth goes around
[05:16.60] Father to son to son
[05:23.88] Joyful the sound
[05:26.50] Word goes around
[05:29.90] Father to son to son
[05:36.40] Kings will be crowned
[05:39.29] Earth goes around
[05:44.10] Father to son to son
[05:49.28] Joyful the sound
[05:52.56] Word goes around
[05:55.68] Father to son to son
[06:02.86] Kings will be crowned
[06:04.96] Earth goes around
[06:08.44] Father to son to son
""",

    "A Cruel Angel's Thesis": """[00:03.70] Zankoku na tenshi no you ni
[00:10.00] Shounen yo shinwa ni nare
[00:18.90] (Instrumental Break)
[00:25.42] Aoi kaze ga ima mune no doa o tataitemo
[00:32.80] Watashi dake o tada mitsumete
[00:36.60] Hohoenderu anata
[00:40.90] Sotto fureru mono motomeru koto ni muchuu de
[00:47.48] Unmei sae mada shiranai itaikena hitomi
[00:54.74] Dakedo itsuka kizuku deshou sono senaka ni wa
[01:02.54] Haruka mirai mezasu tame no hane ga aru koto
[01:10.28] Zankoku na tenshi no teeze
[01:14.00] Madobe kara yagate tobitatsu
[01:17.80] Hotobashiru atsui patosu de
[01:21.40] Omoide o uragiru nara
[01:25.40] Kono sora o daite kagayaku
[01:29.10] Shounen yo shinwa ni nare
[01:33.50] (Instrumental Interlude)
[02:18.34] Zutto nemutteru watashi no ai no yurikago
[02:24.74] Anata dake ga yume no shisha ni yobareru asa ga kuru
[02:33.20] Hosoi kubisuji o tsukiakari ga utsushiteru
[02:39.76] Sekaijuu no toki o tomete tojikometai kedo
[02:47.42] Moshimo futari aeta koto ni imi ga aru nara
[02:54.90] Watashi wa sou jiyuu o shiru tame no baiburu
[03:02.48] Zankoku na tenshi no teeze
[03:06.12] Kanashimi ga soshite hajimaru
[03:10.10] Dakishimeta inochi no katachi
[03:13.38] Sono yume ni mezameta toki
[03:17.30] Dare yori mo hikari o hanatsu
[03:21.16] Shounen yo shinwa ni nare
[03:25.06] Hito wa ai o tsumuginagara rekishi o tsukuru
[03:32.38] Megami nante narenai mama watashi wa ikiru
[03:39.38] Zankoku na tenshi no teeze
[03:43.70] Madobe kara yagate tobitatsu
[03:47.60] Hotobashiru atsui patosu de
[03:51.40] Omoide o uragiru nara
[03:55.38] Kono sora o daite kagayaku
[03:59.00] Shounen yo shinwa ni nare
""",

    "Hyouri Ittai": """[00:14.62] Woo-woo-woo
[00:24.06] Woo-woo-woo
[00:30.56] Woo-woo-woo
[00:51.56] Asa o musabori yoru o hakidashi
[00:55.00] Ikan to suru waga saga
[00:58.20] Wakitatsu kono kanjou wa
[01:01.60] Shiro ka kuro ka
[01:04.00] Mezasu mirai to oitekebori ni shite kita kako
[01:10.50] Nejire nagara guruguru to
[01:14.10] Tsunagatte iru
[01:17.00] Sugiyuku rasen ni me o hosomete
[01:23.00] Fushigi na yume kara mi o noridashita
[01:31.84] Hyouri ittai yubi de hajiku koin ga chuu ni mau
[01:38.14] Boku wa ittai docchi no ketsumatsu negau
[01:44.12] Hyouri ittai hikari kagayaku hodo koku naru kage
[01:49.72] Naraba doko e to mukatte yuku
[01:55.38] Kasanatta futatsu no mirai
[02:01.50] Woo-woo-woo
[02:07.44] Woo-woo-woo
[02:14.76] Guuzen o kataru hitsuzen
[02:18.20] Tsunagaru wakaremichi
[02:21.20] Dokomademo itsumademo
[02:24.14] Tsuite kuru kage
[02:26.40] Nomikomu no ka terashidasu no ka
[02:29.38] Aragau no ka subete o yurusu no ka
[02:32.94] Hikari kurayami
[02:34.50] Aijou zouo
[02:36.20] Onaji ne o motsu tsuyoi kanjou
[02:39.50] Kioku no kanata ni te o nobashite
[02:44.90] Kimi no iru basho e to sotto izanatte
[02:53.00] Hyouri ittai yagate subete kieyuku sadame to shitta
[02:59.12] Yue ni zettai kono te dake wa hanasanai
[03:05.00] Jousha hissui aka ni somaru usuake iro no shoudou
[03:11.00] Kusari o tachikitte mezameru ima
[03:16.50] Mirun da tashika na sekai
[03:23.30] (Instrumental Guitar & Synth Solo)
[03:50.80] In to you no hazama de
[03:58.00] Kodou dake o kiite iru
[04:05.10] Ten to sen yo tsunagare
[04:11.24] Ushinatta hibi no rekuiemu
[04:24.50] Hyouri ittai yubi de hajiku koin ga chuu ni mau
[04:30.80] Boku wa ittai docchi no ketsumatsu negau
[04:36.80] Hyouri ittai hikari kagayaku hodo koku naru kage
[04:43.00] Kesenai kako sae hitomi sorasanai
[04:49.66] Kieyuku rasen ni me o korashite
[04:55.60] Kousa shita hikari to kage isshun no mabataki
[05:02.34] Isso kono mama ni toki o tojite
[05:08.34] Kasanatta futatsu no mirai
[05:15.26] Woo-woo-woo
[05:21.28] Woo-woo-woo
[05:27.00] Woo-woo-woo
[05:33.26] Woo-woo-woo
""",
}

BATCH3_SPECS = [
    {
        "stem": "A Horse With No Name",
        "title": "A Horse With No Name",
        "artist": "America",
        "album": "America",
        "year": "1971",
        "genre": "Folk Rock",
        "composer": "Dewey Bunnell",
        "track_no": "28/34",
    },
    {
        "stem": "Out of Touch",
        "title": "Out of Touch",
        "artist": "Daryl Hall & John Oates",
        "album": "Big Bam Boom",
        "year": "1984",
        "genre": "Synth-Pop / Pop Rock",
        "composer": "Daryl Hall, John Oates",
        "track_no": "29/34",
    },
    {
        "stem": "Bohemian Rhapsody",
        "title": "Bohemian Rhapsody",
        "artist": "Queen",
        "album": "A Night at the Opera",
        "year": "1975",
        "genre": "Progressive Rock",
        "composer": "Freddie Mercury",
        "track_no": "30/34",
    },
    {
        "stem": "Don't Stop Me Now",
        "title": "Don't Stop Me Now",
        "artist": "Queen",
        "album": "Jazz",
        "year": "1978",
        "genre": "Rock",
        "composer": "Freddie Mercury",
        "track_no": "31/34",
    },
    {
        "stem": "Father to Son",
        "title": "Father to Son",
        "artist": "Queen",
        "album": "Queen II",
        "year": "1974",
        "genre": "Hard Rock",
        "composer": "Brian May",
        "track_no": "32/34",
    },
    {
        "stem": "A Cruel Angel's Thesis",
        "title": "A Cruel Angel's Thesis",
        "artist": "Yoko Takahashi",
        "album": "Evangelion Finally",
        "year": "1995",
        "genre": "Anime / J-Pop",
        "composer": "Hidetoshi Sato",
        "track_no": "33/34",
    },
    {
        "stem": "Hyouri Ittai",
        "title": "Hyouri Ittai",
        "artist": "Yuzu",
        "album": "Hyouri Ittai",
        "year": "2013",
        "genre": "Anime / J-Pop",
        "composer": "Yujin Kitagawa, Koji Iwasawa, Kenichi Maeyamada",
        "track_no": "34/34",
    },
]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", nargs="*", help="Only process specified track stems.")
    args = parser.parse_args()
    only_set = set(args.only) if args.only else None

    tools, env = build_tool_env()
    ffmpeg = tools["ffmpeg"]
    music_dir = pathlib.Path("Music")
    covers_dir = pathlib.Path("tools/review_sources/covers_batch3")
    stems_dir = pathlib.Path("tools/stems/vocals16k")

    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"Loading torchaudio MMS_FA acoustic aligner on {device}...")
    bundle = torchaudio.pipelines.MMS_FA
    model = bundle.get_model().to(device).eval()
    tokenizer = bundle.get_tokenizer()
    aligner = bundle.get_aligner()
    vocab = bundle.get_dict()

    out_path = pathlib.Path("tools/review_sources/batch3_sync_report.json")
    existing_by_stem = {}
    if only_set and out_path.exists():
        for rec in json.loads(out_path.read_text(encoding="utf-8")):
            existing_by_stem[rec["stem"]] = rec

    report_rows = []
    for spec in BATCH3_SPECS:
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

        coarse_items = parse_synced_lrc_text(BATCH3_COARSES[stem])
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
            "silent_notes": silent_notes[:8],
            **stats,
        }
        report_rows.append(row)
        print(
            f"[OK] {stem:28s} | lines={stats['aligned_lines']:3d} words={stats['aligned_words']:4d} "
            f"score={stats['mean_word_score']:.3f} | silent={n_silent} | RG={rg_gain_db:+.2f}dB Pk={rg_peak:.3f}"
        )
        for note in silent_notes[:5]:
            print(f"     ! {note}")

    out_path.write_text(json.dumps(report_rows, ensure_ascii=False, indent=2), encoding="utf-8")
    print("MASTERED BATCH 3 COMPLETE ->", out_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
