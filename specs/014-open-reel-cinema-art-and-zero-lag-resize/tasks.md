# Tasks: 014 — Open-Reel 10.5" Studio Deck, Cinema 4 Art Modes & Zero-Lag Resize

- [x] Phase 1: Optimize horizontal & general resize paths (`AmbientBackdrop.qml`, `CrossfadeArt.qml`, `customimage.h`, `customimage.cpp`, `FrostedSurface.qml`, `HeroDeckStage.qml`, `CoverGalleryStage.qml`, `LiveLyricsStage.qml`, `WeatherParticlesOverlay.qml`, `Main.qml`)
- [x] Phase 2: Implement automated `TC-PERF-02` horizontal window resize benchmark in `MusicLoader` & `Main.qml` (with offscreen headless QPA isolation for pure CPU/QML/render timing without DXGI VSync block)
- [x] Phase 3: Implement Smoked-Window C-90 Cassette & 10.5" Open-Reel Studio Tape Machine (`CassetteDeckView.qml`) + `__OPEN_REEL__` hook
- [x] Phase 4: Implement 360° Radial Spectrum Halo & 4 Cinema Art Visualizer Styles (`CinemaStageOverlay.qml`) + `__CINEMA_*__` hooks
- [x] Phase 5: Build, run full diagnostic suite + `TC-PERF-02`, and visually verify 5 showcase screenshots (`TOTAL_QML_ERRORS=0`)
