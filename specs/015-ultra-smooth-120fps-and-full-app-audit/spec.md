# Specification 015 — Ultra-Smooth 120fps Optimization & Full-App Audit

## 1. Overview
Elevate AURALIS rendering, audio DSP, and QML UI responsiveness to native optimized speed (`-O2`), eliminate redundant offscreen GPU FBO re-renders and idle CPU timer wakeups, resolve all `Braun Daylight` light-mode contrast gaps and `CustomImage` null-pixmap edge cases found across the full codebase audit, and unify 6-skin, Deck (`Turntable`, `Cassette C-90`, `10.5" Open-Reel`, `Cover Art`), Cinema Art Mode, and hotkey discoverability.

## 2. Requirements
1. **Native Compiler Optimization & Zero-Overhead Resize (`CMakeLists.txt`, `customimage.cpp`):**
   - Enable `-O2 -fno-math-errno` on GCC/Clang (`/O2` on MSVC) for C++ DSP (`AudioDspEngine`), `CustomImage`, `MusicLoader`, and all 32 `qmlcachegen`-compiled QML units.
   - Lock `CustomImage::textureSize` to `256x256` during continuous resize drag (`m_resizeTimer` active) and restore native size upon settle (`65ms`), preventing per-pixel `QQuickPaintedItem` `DirtyContent` repaints.
2. **GPU Backdrop & VSync Frame Pacing (`FrostedSurface.qml`, `DesktopLyricBar.qml`, `Main.qml`):**
   - Replace continuous per-frame `ShaderEffectSource { live: true }` blur captures in `FrostedSurface` with scheduled `15 Hz` (`66ms`) `scheduleUpdate()` calls while visible, settled, and `liveRefreshAllowed`, cutting ~85% of offscreen FBO passes.
   - Upgrade `DesktopLyricBar.qml` from a `20ms` `Timer` to a VSync-locked `FrameAnimation` with `clip: true` and responsive horizontal auto-fit scaling on `wordRow`.
   - Pause `root.shaderTime` advancement during active window drag-resize in `Main.qml`.
3. **Idle CPU Wakeup Suppression (`musicloader.cpp`, `audiodspengine.cpp`):**
   - Gate `MusicLoader::m_highResTimer` (`10ms`) to run ONLY during active playback or crossfade transitions (`0 Hz` when paused/idle).
   - Relax `AudioDspEngine::m_dspTimer` from `16ms` to `240ms` when completely idle (paused, platter RPM ~ 0, meters decayed, and ambient mixers off), waking back to `16ms` immediately on playback, cueing, scratching, or backspin.
4. **Full `Braun Daylight` Light-Mode Readability & `QPixmap` Null Safety:**
   - Support `isLight` high-contrast charcoal/obsidian inks, dividers, filter pills, search inputs, wave tracks, and icons across `ProgressBar.qml`, `CustomButton.qml`, `VolumeBar.qml`, `ControlConsolePanel.qml`, `LiveLyricsStage.qml`, `CoverGalleryStage.qml`, and `Main.qml` compact mode.
   - Replace direct `: undefined` and `: null` `QPixmap` fallbacks on `CustomImage` in `MiniDockWindow.qml` and `LyricShareModal.qml` with hidden `0x0` `CustomImage` empty holders.
5. **6-Skin, Deck, Cinema & Hotkey Parity (`MoreMenu.qml`, `CommandPalette.qml`, `KeyboardFunction.qml`, `Main.qml`):**
   - Expose all 6 themes (`Cyan`, `Amber`, `Sport`, `Auto`, `Braun`, `Neon`) plus `Cassette C-90` and `10.5" Open-Reel Studio` actions in `MoreMenu.qml`.
   - Add Deck (`Vinyl`, `Cassette C-90`, `10.5" Open-Reel`, `Cover`), Skin (`Braun Daylight`, `Cyber Neon OLED`), and Cinema Art Mode commands in `CommandPalette.qml`.
   - Add `T` (cycle 4 Hero Stages), `C` (Gallery), `H` (Studio HUD), and `?` (Quick Tour) shortcuts in `KeyboardFunction.qml`.
6. **Expanded Diagnostics (`TC-ENG-24`, `TC-PERF-03` — 46 Total Checks):**
   - Verify 6-theme cycling, gallery mood filtering, listening stats, poster export path, idle timer suppression (`!isHighResTimerActive()` and `dspTimerIntervalMs() >= 200`), and 4-stage Hero cycling.
