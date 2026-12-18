# Tasks — `specs/015-ultra-smooth-120fps-and-full-app-audit`

- [x] Create `spec.md`, `plan.md`, and `tasks.md`
- [x] Enable `-O2 -fno-math-errno` in `CMakeLists.txt` and optimize `CustomImage` resize texture locking in `customimage.cpp`
- [x] Relax idle DSP/high-res timers in `audiodspengine.h/.cpp` & `musicloader.h/.cpp` + implement `TC-ENG-24` & `TC-PERF-03`
- [x] Optimize `FrostedSurface.qml` (15 Hz scheduled backdrop) and `DesktopLyricBar.qml` (`FrameAnimation` + overflow scale)
- [x] Fix `Braun Daylight` light-mode contrast across `ProgressBar.qml`, `CustomButton.qml`, `VolumeBar.qml`, `ControlConsolePanel.qml`, `LiveLyricsStage.qml`, `CoverGalleryStage.qml`, and `Main.qml` compact layout
- [x] Fix `QPixmap` null/undefined fallback in `MiniDockWindow.qml` & `LyricShareModal.qml`
- [x] Unify 6 themes, Cassette/Open-Reel/Cinema commands & hotkeys across `Main.qml`, `MoreMenu.qml`, `CommandPalette.qml`, and `KeyboardFunction.qml`
- [x] Rebuild, run all 46 diagnostics (`run_diag.py`), and visually inspect 5 screenshots (`verify_015_shots.py`, `TOTAL_QML_ERRORS=0`)
