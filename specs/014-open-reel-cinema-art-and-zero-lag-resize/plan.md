# Implementation Plan: 014 — Open-Reel Studio Deck, Cinema 4 Art Modes & Zero-Lag Resize

## Architecture & File Map
1. **Resize & Runtime Optimization (`TC-PERF-02`):**
   - `AmbientBackdrop.qml`: Fixed `192×192` GPU-scaled `CrossfadeArt` inside `artWashLayer` (`scale = Math.max(w, h) * 1.45 / 192`).
   - `CinemaStageOverlay.qml`: Fixed `192×192` GPU-scaled backdrop `CrossfadeArt` + fixed `640×160` GPU-scaled `cinemaRibbonCanvas` container.
   - `CrossfadeArt.qml`: `visible: opacity > 0.005` on `layerA` / `layerB`.
   - `customimage.h` / `customimage.cpp`: `FastFBOResizing`, `setMipmap(true)`, bounded static `256×256` thumbnail cache for small targets (`<= 280px`), `512×512` `setTextureSize` cap on large items, immediate first-polish `update()`, and `65ms` resize coalescing `QTimer`.
   - `FrostedSurface.qml`: Synchronous initial geometry commit + `75ms` settle debounce pausing `capturedBackdrop.live` and mask FBO churn during active resize; `backdropMaskRect.layer.enabled: root.visible && root.backdropSource !== null`.
   - `HeroDeckStage.qml`: Fixed `440×440` GPU-scaled `coverScaleStage` in `coverHeroView`, `layer.enabled: coverHeroView.visible && !deckRoot.isCompact` on both `MultiEffect` shadows.
   - `Main.qml`, `CoverGalleryStage.qml`, `LiveLyricsStage.qml`, `WeatherParticlesOverlay.qml`: Defer offscreen `coverGalleryStage` geometry updates and lazy model population until opened; `65ms` grid width settle timer; disable distant lyric `MultiEffect` blur while `isWindowResizing`; fixed `640×400` GPU-scaled `weatherCanvas`.
   - `musicloader.h` / `musicloader.cpp` / `Main.qml`: `MusicLoader::runWindowResizeBenchmark(QObject *)` implementing `TC-PERF-02`.
2. **Upgraded Cassette & 10.5" Open-Reel (`CassetteDeckView.qml`):**
   - GPU-scaled `468×332` `deckChassis`, `[C-90 | 10.5" REEL]` pill, Smoked-Window C-90 mode + Studer/Revox 10.5" Open-Reel mode.
3. **Cinema 360° Radial Halo & 4 Art Modes (`CinemaStageOverlay.qml` + `Main.qml` hooks):**
   - Mode pill in `cinemaDock`, 64-bar GPU-scaled `radialHaloCanvas`, glowing `crtScopeCanvas`, and Swiss/Japanese editorial layout + obi sleeve.
