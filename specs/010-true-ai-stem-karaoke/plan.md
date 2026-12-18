# Implementation Plan: Dual-Engine Complete-Vocal-Removal Karaoke (`010`)

1. Create `tools/make_karaoke_instrumental.py` using `.venv_audio` + `demucs --two-stems vocals` (`cuda` if available) + `ffmpeg` atomic MP3 write (no banned shell delete calls).
2. Upgrade `AudioDspEngine` (`audiodspengine.h/.cpp`) with LR4 complementary zero-phase vocal subtraction (`applyZeroPhaseVocalCancellation`) + stereo vocal-reverb side damping + `TC-DSP-11`.
3. Upgrade `MusicLoader` (`musicloader.h/.cpp`) with `m_karaokeModeEnabled`, `karaokeAiStemActive`, `karaokeAiProcessing`, `karaokeStatusBadge`, `setKaraokeModeEnabled`, `requestAiKaraokeStemForCurrentTrack`, `resolveKaraokeStemPath`, position-preserving source hot-swap, and `TC-ENG-20`.
4. Wire QML Karaoke indicators (`LiveLyricsStage`, `ControlConsolePanel`, `EqualizerPanel`, `QuickTourOverlay`) and verify build + `40/40` diagnostics + GPU stem test.
