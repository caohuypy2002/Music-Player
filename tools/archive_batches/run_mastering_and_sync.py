"""End-to-end audio mastering metadata/cover embedder + MMS_FA word-level ELRC generator."""

from __future__ import annotations

import json
import pathlib
import re
import shutil
import subprocess
import sys
import urllib.request
from PIL import Image
import io
import mutagen
from mutagen.id3 import APIC, COMM, ID3, TALB, TCOM, TCON, TDRC, TIT2, TPE1, TRCK, TXXX, USLT
import torch
import torchaudio

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from media_common import build_tool_env
from align_lyrics_mms import align_track, parse_synced_lrc_text, render_enhanced_lrc

HEADERS = {"User-Agent": "MusicPlayerStudio/1.0 (https://github.com/caohuypy2002/Music-Player)"}

TRACK_SPECS = [
    {
        "src_file": "01. Snake Eater.mp3",
        "dst_stem": "Snake Eater",
        "title": "Snake Eater",
        "artist": "Cynthia Harrell",
        "album": "Metal Gear Solid 3: Snake Eater (Original Soundtrack)",
        "year": "2004",
        "genre": "Game / Soundtrack",
        "composer": "Norihiko Hibino",
        "track_no": "1/10",
        "lyric_source": "local",
        "cover_urls": [
            "https://coverartarchive.org/release/a89861c9-de1b-4985-9859-ac6056703714/9037880649-1200.jpg",
            "https://is1-ssl.mzstatic.com/image/thumb/Music114/v4/94/81/c2/9481c21c-cdfa-71a3-255c-4a44986d0e46/007527_4988602168211.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Can't Help Falling in Love.mp3",
        "dst_stem": "Can't Help Falling in Love",
        "title": "Can't Help Falling in Love",
        "artist": "Elvis Presley",
        "album": "Blue Hawaii",
        "year": "1961",
        "genre": "Rock & Roll / Pop",
        "composer": "Hugo Peretti, Luigi Creatore, George David Weiss",
        "track_no": "2/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music211/v4/dc/79/4c/dc794ce3-b5e3-5cbe-ccf8-c10e695a38e8/886445009798.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Get Back.mp3",
        "dst_stem": "Get Back",
        "title": "Get Back",
        "artist": "Ludacris",
        "album": "The Red Light District",
        "year": "2004",
        "genre": "Hip-Hop / Rap",
        "composer": "Christopher Bridges, Craig Lawson, Bobby Sandimanie",
        "track_no": "3/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music126/v4/2d/9d/57/2d9d5764-283f-4958-dc24-6be192e5dcf9/06UMGIM23924.rgb.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Invisible.mp3",
        "dst_stem": "Invisible",
        "title": "Invisible",
        "artist": "Duran Duran",
        "album": "FUTURE PAST",
        "year": "2021",
        "genre": "Synth-pop / New Wave",
        "composer": "Duran Duran, Erol Alkan, Graham Coxon",
        "track_no": "4/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/08/40/42/08404205-b30b-7e3a-eec1-b05322ba01f9/4050538693584.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Last Christmas.mp3",
        "dst_stem": "Last Christmas",
        "title": "Last Christmas",
        "artist": "Wham!",
        "album": "Music from the Edge of Heaven",
        "year": "1984",
        "genre": "Pop / Holiday",
        "composer": "George Michael",
        "track_no": "5/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/6e/c3/66/6ec3666f-7b4d-49b8-808f-9e40774443e3/mzi.ynkcpjdq.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Leave The Door Open.mp3",
        "dst_stem": "Leave The Door Open",
        "title": "Leave The Door Open",
        "artist": "Bruno Mars, Anderson .Paak, Silk Sonic",
        "album": "An Evening with Silk Sonic",
        "year": "2021",
        "genre": "R&B / Soul",
        "composer": "Bruno Mars, Brandon Anderson, Dernst Emile II, Christopher Brody Brown",
        "track_no": "6/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music116/v4/4e/b2/25/4eb22575-99e3-8c06-7446-51a99add8b0f/075679754585.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Oh Lord - Foxy Shazam (Lyric Video) HBO Max's -Peacemaker Season 2- Song.mp3",
        "dst_stem": "Oh Lord",
        "title": "Oh Lord",
        "artist": "Foxy Shazam",
        "album": "Foxy Shazam",
        "year": "2010",
        "genre": "Glam Rock",
        "composer": "Eric Sean Nally, Loren Turner, Daisy Caplan, Sky White, Alex Nauth, Aaron McVeigh",
        "track_no": "7/10",
        "lyric_source": "local",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music/40/02/61/mzi.tuqkeirp.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "September.mp3",
        "dst_stem": "September",
        "title": "September",
        "artist": "Earth, Wind & Fire",
        "album": "The Best of Earth, Wind & Fire, Vol. 1",
        "year": "1978",
        "genre": "Disco / Funk / Soul",
        "composer": "Maurice White, Al McKay, Allee Willis",
        "track_no": "8/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/5c/8e/19/5c8e191d-b458-fc29-54ef-bd9367835044/886447618547.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "The Wonder Of You.mp3",
        "dst_stem": "The Wonder Of You",
        "title": "The Wonder Of You",
        "artist": "Elvis Presley",
        "album": "On Stage",
        "year": "1970",
        "genre": "Pop / Rock",
        "composer": "Baker Knight",
        "track_no": "9/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music114/v4/c3/ad/90/c3ad9091-cc16-a4d3-adef-4de81e159795/886445540468.jpg/1200x1200bb.jpg",
        ],
    },
    {
        "src_file": "Unchained Melody.mp3",
        "dst_stem": "Unchained Melody",
        "title": "Unchained Melody",
        "artist": "Elvis Presley",
        "album": "Moody Blue",
        "year": "1977",
        "genre": "Pop / Ballad",
        "composer": "Alex North, Hy Zaret",
        "track_no": "10/10",
        "lyric_source": "lrclib",
        "cover_urls": [
            "https://is1-ssl.mzstatic.com/image/thumb/Music124/v4/2e/38/cd/2e38cd65-97e0-b45a-0111-83bcfe5adbf4/078635242829.jpg/1200x1200bb.jpg",
        ],
    },
]


def download_and_prepare_cover(urls: list[str], cache_path: pathlib.Path) -> bytes | None:
    if cache_path.exists() and cache_path.stat().st_size > 8000:
        return cache_path.read_bytes()
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    for url in urls:
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read()
            im = Image.open(io.BytesIO(raw)).convert("RGB")
            if max(im.size) > 1024:
                im.thumbnail((1024, 1024), Image.Resampling.LANCZOS)
            buf = io.BytesIO()
            im.save(buf, format="JPEG", quality=93, subsampling=0, optimize=True)
            data = buf.getvalue()
            cache_path.write_bytes(data)
            return data
        except Exception as exc:
            print(f"  Cover fallback check failed for {url}: {exc}")
    return None


def measure_ebur128(ffmpeg_exe: str, env: dict[str, str], mp3_path: pathlib.Path) -> tuple[float, float]:
    proc = subprocess.run(
        [ffmpeg_exe, "-hide_banner", "-nostats", "-i", str(mp3_path), "-af", "ebur128=peak=true", "-f", "null", "-"],
        env=env,
        text=True,
        capture_output=True,
        check=True,
    )
    txt = proc.stderr + "\n" + proc.stdout
    lufs_m = re.findall(r"I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", txt)
    peak_m = re.findall(r"Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", txt)
    lufs = float(lufs_m[-1]) if lufs_m else -14.0
    peak_db = float(peak_m[-1]) if peak_m else 0.0
    peak_lin = min(2.0, max(0.01, 10.0 ** (peak_db / 20.0)))
    gain_db = round(-14.0 - lufs, 2)
    return gain_db, round(peak_lin, 6)


def write_clean_id3(
    mp3_path: pathlib.Path,
    spec: dict,
    cover_bytes: bytes | None,
    rg_gain_db: float,
    rg_peak: float,
    elrc_text: str,
) -> None:
    try:
        tags = ID3(str(mp3_path))
    except Exception:
        tags = ID3()

    existing_apic = None
    for k in list(tags.keys()):
        if k.startswith("APIC") and existing_apic is None:
            existing_apic = tags[k].data

    # Rebuild tags cleanly as ID3v2.3 UTF-16/UTF-8 compatible frames without touching audio bitstream
    new_tags = ID3()
    new_tags.add(TIT2(encoding=3, text=spec["title"]))
    new_tags.add(TPE1(encoding=3, text=spec["artist"]))
    new_tags.add(TALB(encoding=3, text=spec["album"]))
    new_tags.add(TDRC(encoding=3, text=spec["year"]))
    new_tags.add(TCON(encoding=3, text=spec["genre"]))
    new_tags.add(TCOM(encoding=3, text=spec["composer"]))
    new_tags.add(TRCK(encoding=3, text=spec["track_no"]))
    new_tags.add(COMM(encoding=3, lang="eng", desc="Source", text="Mastered Metadata & Acoustic ELRC Sync (MusicPlayer Studio)"))
    new_tags.add(TXXX(encoding=3, desc="REPLAYGAIN_TRACK_GAIN", text=f"{rg_gain_db:+.2f} dB"))
    new_tags.add(TXXX(encoding=3, desc="REPLAYGAIN_TRACK_PEAK", text=f"{rg_peak:.6f}"))
    new_tags.add(USLT(encoding=3, lang="eng", desc="Lyrics", text=elrc_text))

    art_data = cover_bytes or existing_apic
    if art_data:
        new_tags.add(APIC(encoding=3, mime="image/jpeg", type=3, desc="Cover", data=art_data))

    new_tags.save(str(mp3_path), v2_version=3)


def main() -> int:
    tools, env = build_tool_env()
    ffmpeg = tools["ffmpeg"]
    music_dir = pathlib.Path("Music")
    covers_dir = pathlib.Path("tools/review_sources/covers")
    sources = {
        it["file"]: it
        for it in json.loads(pathlib.Path("tools/review_sources/track_sources.json").read_text(encoding="utf-8"))
    }

    device = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"Loading torchaudio MMS_FA acoustic aligner on {device}...")
    bundle = torchaudio.pipelines.MMS_FA
    model = bundle.get_model().to(device).eval()
    tokenizer = bundle.get_tokenizer()
    aligner = bundle.get_aligner()
    vocab = bundle.get_dict()

    report_rows = []
    for spec in TRACK_SPECS:
        src_name = spec["src_file"]
        src_mp3 = music_dir / src_name
        if not src_mp3.exists():
            alt_mp3 = music_dir / f"{spec['dst_stem']}.mp3"
            if alt_mp3.exists():
                src_mp3 = alt_mp3
            else:
                raise FileNotFoundError(f"Missing MP3: {src_mp3}")

        src_stem = pathlib.Path(src_name).stem
        stem_wav = pathlib.Path("tools/stems/vocals16k") / f"{src_stem}.wav"
        backup_lrc = pathlib.Path("_backup_music_orig/20261116_165907") / f"{src_stem}.lrc"
        src_lrc = backup_lrc if (spec["lyric_source"] == "local" and backup_lrc.exists()) else src_mp3.with_suffix(".lrc")
        if not src_lrc.exists():
            src_lrc = music_dir / f"{src_stem}.lrc"

        src_info = sources.get(src_name, {})
        if spec["lyric_source"] == "lrclib" and src_info.get("lrclib_synced_raw"):
            raw_coarse = src_info["lrclib_synced_raw"]
        else:
            raw_coarse = src_lrc.read_text(encoding="utf-8", errors="replace")

        coarse_items = parse_synced_lrc_text(raw_coarse)
        # Drop empirically verified non-voiced ghost lines (dead-zero vocal stem RMS on this audio cut)
        if spec["dst_stem"] == "The Wonder Of You":
            coarse_items = [it for it in coarse_items if not (it["time_ms"] < 10000 and it["text"].lower().startswith("oh oh"))]
        elif spec["dst_stem"] == "Last Christmas":
            coarse_items = [it for it in coarse_items if not (it["time_ms"] > 259000 and it["text"].lower() == "someone")]
        elif spec["dst_stem"] == "Oh Lord":
            # Peacemaker Season 2 Lyric Video cut (236.28s) runs -2150ms ahead of album LRCLIB across verses/chorus
            lrclib_oh = parse_synced_lrc_text(src_info.get("lrclib_synced_raw", ""))
            body_lines = []
            for idx, it in enumerate(lrclib_oh):
                if it["is_cue"] or it["time_ms"] > 220000:
                    continue
                shift = -970 if idx == 0 else -2150
                body_lines.append({
                    "time_ms": max(38240, it["time_ms"] + shift),
                    "text": it["text"],
                    "is_cue": False,
                })
            coarse_items = [
                {"time_ms": 0, "text": "(Piano Solo Intro)", "is_cue": True},
                {"time_ms": 22250, "text": "(Piano & Vocal Intro)", "is_cue": True},
                {"time_ms": 34700, "text": "(Mommy don't leave me... Yeah, Julian!)", "is_cue": False},
                *body_lines,
                {"time_ms": 152000, "text": "(Guitar & Piano Interlude)", "is_cue": True},
                {"time_ms": 223250, "text": "(Drum Break)", "is_cue": True},
                {"time_ms": 226250, "text": "La, la, la, la", "is_cue": False},
                {"time_ms": 228000, "text": "La, la, la, la", "is_cue": False},
                {"time_ms": 229350, "text": "La, la, la, la", "is_cue": False},
                {"time_ms": 231550, "text": "Yeah, yeah, yeah, yeah, yeah, yeah, yeah, yeah", "is_cue": False},
                {"time_ms": 233250, "text": "La, la, la, la", "is_cue": False},
            ]
            coarse_items.sort(key=lambda x: x["time_ms"])

        aligned_lines, stats = align_track(stem_wav, coarse_items, model, tokenizer, aligner, vocab, device)
        elrc_text = render_enhanced_lrc(spec["title"], spec["artist"], spec["album"], aligned_lines)

        cover_bytes = download_and_prepare_cover(spec["cover_urls"], covers_dir / f"{spec['dst_stem']}.jpg")
        rg_gain_db, rg_peak = measure_ebur128(ffmpeg, env, src_mp3)

        dst_mp3 = music_dir / f"{spec['dst_stem']}.mp3"
        dst_lrc = music_dir / f"{spec['dst_stem']}.lrc"

        if src_mp3 != dst_mp3:
            shutil.move(str(src_mp3), str(dst_mp3))
        if src_lrc.exists() and src_lrc.parent == music_dir and src_lrc != dst_lrc:
            quarantine = pathlib.Path("_backup_music_orig") / "renamed_old_lrc"
            quarantine.mkdir(parents=True, exist_ok=True)
            shutil.move(str(src_lrc), str(quarantine / src_lrc.name))

        dst_lrc.write_text(elrc_text, encoding="utf-8")
        write_clean_id3(dst_mp3, spec, cover_bytes, rg_gain_db, rg_peak, elrc_text)

        cover_kb = len(cover_bytes) // 1024 if cover_bytes else 0
        row = {
            "track": dst_mp3.name,
            "rg_gain_db": rg_gain_db,
            "rg_peak": rg_peak,
            "cover_kb": cover_kb,
            **stats,
        }
        report_rows.append(row)
        print(
            f"[OK] {dst_mp3.name:28s} | RG={rg_gain_db:+5.2f}dB Peak={rg_peak:.3f} | "
            f"Cover={cover_kb:3d}KB | Lines={stats['aligned_lines']:2d} Words={stats['aligned_words']:3d} "
            f"Score={stats['mean_word_score']:.2f}"
        )

    out_report = pathlib.Path("tools/review_sources/alignment_summary.json")
    out_report.write_text(json.dumps(report_rows, indent=2, ensure_ascii=False), encoding="utf-8")
    print("MASTERING_AND_SYNC_COMPLETE=True")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
