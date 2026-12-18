# Tasks: Dual-Engine Complete-Vocal-Removal Karaoke (`010`)

- [x] Write `tools/make_karaoke_instrumental.py` and verify CUDA Demucs stem generation on Track 0.
- [x] Replace phase-shifted Mid-Side vocal cut in `audiodspengine.h/.cpp` with zero-phase LR4 complementary subtraction + side reverb ducking, add `TC-DSP-11`.
- [x] Add AI stem resolution, position-locked hot-swap, and async background Demucs `QProcess` to `musicloader.h/.cpp`, add `TC-ENG-20`.
- [x] Update Karaoke UI controls in `LiveLyricsStage.qml`, `ControlConsolePanel.qml`, `EqualizerPanel.qml`, and `QuickTourOverlay.qml`.
- [x] Build & verify `TC-ENG-01..20`, `TC-DSP-01..11`, Hyper-Analog `9/9`, and `1080x680` screenshots.
