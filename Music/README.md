# Local Music Library

Audio files (`*.mp3`, `*.flac`, `*.wav`, `*.m4a`, `*.ogg`, `*.aac`), album artwork, and synced lyrics (`*.lrc`) placed in this folder are excluded from Git version control via `.gitignore` so personal media libraries never leak copyrighted tracks into public repositories.

## Recommended Local Mastering Pipeline (`tools/`)
1. Place your personal audio tracks (`<Title>.mp3`) in `Music/`.
2. Run the unified AI mastering CLI (`tools/master_track.py`, powered by Demucs + `torchaudio MMS_FA`) or `tools/separate_vocals.py` to:
   - Measure EBU R128 loudness (`-14.0 LUFS`) and embed non-destructive `REPLAYGAIN_TRACK_GAIN` / `REPLAYGAIN_TRACK_PEAK` ID3v2.3 tags.
   - Fetch `1024x1024` cover artwork and uniform UTF-8 ID3v2.3 tags.
   - Align word-level Enhanced LRC timestamps (`<mm:ss.xxx>`) directly against isolated vocal stems.
   - Run `tools/analyze_automix_metadata.py` and `tools/verify_mastered_library.py` to update `Music/automix_metadata.json` and validate library parity.
