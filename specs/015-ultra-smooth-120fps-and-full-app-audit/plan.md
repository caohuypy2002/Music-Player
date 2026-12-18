# Implementation Plan — `specs/015-ultra-smooth-120fps-and-full-app-audit`

## Architecture & File Changes
1. **Build & C++ Engine Optimization:**
   - `CMakeLists.txt`: Apply `-O2 -fno-math-errno` (`GNU|Clang`) / `/O2` (`MSVC`) to `appASSIGMENT_MusicPlayer`.
   - `customimage.cpp`: Pre-set `256x256` `textureSize` during continuous resize before calling `QQuickPaintedItem::geometryChange`; restore `QSize()` on `m_resizeTimer` settle for items `<= 512px`.
   - `audiodspengine.h/.cpp`: Expose `dspTimerIntervalMs()`; wake `ensureActiveDspRate()` in `setCueEngaged`, `updateScratchVelocity`, `triggerBackspin`; use `240ms` idle interval when paused, zero platter speed, decayed meters, and zero ambient levels.
   - `musicloader.h/.cpp`: Gate `m_highResTimer` strictly to playing/crossfading; expose `isHighResTimerActive()` & `runIdleAndStageDiagnostics(QObject*)`; add `TC-ENG-24` and `TC-PERF-03`.
2. **GPU Backdrop & VSync Frame Pacing:**
   - `FrostedSurface.qml`: Switch `ShaderEffectSource` to `live: false` + `66ms` (`~15 Hz`) `Timer` calling `scheduleUpdate()` only while visible, un-occluded, `liveRefreshAllowed`, and not resizing; force immediate `scheduleUpdate()` on geometry settle/show.
   - `DesktopLyricBar.qml`: Replace `20ms` `Timer` with `FrameAnimation` and guard `wordRow` overflow with `clip: true` + `scale`.
   - `Main.qml`: Guard `root.shaderTime += dt` behind `!root.isWindowResizing`.
3. **UI Contrast (`Braun Daylight`) & Null-Safety Audit:**
   - `ProgressBar.qml`, `CustomButton.qml`, `VolumeBar.qml`, `ControlConsolePanel.qml`, `LiveLyricsStage.qml`, `CoverGalleryStage.qml`, and `Main.qml` compact view.
   - `MiniDockWindow.qml` & `LyricShareModal.qml`: Hidden `0x0` `CustomImage` holders for empty `QPixmap`.
4. **Feature & Shortcut Parity:**
   - `Main.qml`, `MoreMenu.qml`, `CommandPalette.qml`, `KeyboardFunction.qml`.
5. **Verification:**
   - Full CMake build, `run_diag.py` (`46/46 PASS`), and `verify_015_shots.py` (5 PNGs, `TOTAL_QML_ERRORS=0`).
