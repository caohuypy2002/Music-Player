# VynilPlayer Ultra Update Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Deliver the complete 4-pillar Ultra Update ("The Adaptive Daily Companion") combining Dynamic-Island Floating Mini Dock & Windows System Tray, Real Acoustic Waveform Seekbar & A-B Loop, 1-Tap Vibe Scenes & Real-Time Procedural Ambient Mixer + Pomodoro Focus + Signal Path HUD, and Command Palette (`Ctrl+K`) + Smart Library / Up Next Tabs.

**Architecture:** Extend existing `MusicLoader` and `AudioDspEngine` C++ backbones with thread-safe background `QAudioDecoder` waveform extraction, C++ single-line LRC sync, A-B loop state machine, lock-free stereo Rain/Cafe/Fireplace procedural DSP synthesis mixed post-AGC and pre-limiter, Vibe Scene orchestration, Pomodoro timer, and `TrayController` (`QSystemTrayIcon`). Layer compact, responsive QML views (`MiniDockWindow.qml`, `CommandPalette.qml`, upgraded `ProgressBar.qml`, `MoreMenu.qml`, `EqualizerView.qml`, `PlaylistView.qml`, `Main.qml`) with zero regressions down to `540x270`.

**Tech Stack:** C++17, Qt 6.9.3 (`llvm-mingw_64`), `Qt6::Core`, `Qt6::Quick`, `Qt6::QuickControls2`, `Qt6::Multimedia` (`QMediaPlayer`, `QAudioDecoder`, `QAudioSink`), `Qt6::Widgets` (`QApplication`, `QSystemTrayIcon`, `QMenu`), QML / JavaScript Canvas.

**Spec:** `docs/superpowers/specs/2026-11-15-ultra-update-design.md`

## Global Constraints

- **Qt6::Widgets Link:** `CMakeLists.txt` adds `Qt6::Widgets` and `main.cpp` constructs `QApplication` instead of `QGuiApplication`.
- **Single Sink Audio Purity:** Ambient Rain/Cafe/Fireplace synthesis executes lock-free inside `AudioDspEngine::processStereoDspSample()`, mixed post-`-14 LUFS` AGC and pre-`std::tanh` limiter, never opening a second concurrent `QAudioSink`.
- **Audible DSP Routing Trigger:** `AudioDspEngine::isAudibleDspActive()` returns `true` whenever any ambient level `> 0.005f` (or existing DSP effects active), and `false` in pure bypass.
- **Zero Headless Hang:** When `--screenshot`, `--run-dsp-tests`, or `--run-analog-tests` is passed, `quitOnLastWindowClosed` stays default/explicitly exits and `TrayController` guards `QSystemTrayIcon::isSystemTrayAvailable()` so `-platform offscreen` exits cleanly with zero errors.
- **No Unintended Overlap / QML Errors:** Zero `QML_ERROR:` warnings in `test_run.log`; clean rendering down to `540x270`.

## Review Focus

- **Waveform decode on missing/corrupt/slow audio or offscreen run:** A track decode failure or `> 3500 ms` timeout must fall back to a deterministic seeded non-empty `96`-bin waveform envelope on the `MusicLoader` signal and never leave `ProgressBar.qml` empty or crash on app exit.
- **Rapid track skipping during background decode or active A-B Loop:** Changing tracks cancels stale waveform results (`filePath != currentFilePath()`), resets `loopStartMs`/`loopEndMs` to `-1`, and debounces A-B loop seeks (`>= 150 ms`) so playback never rapid-loops or hangs.
- **Main window close `✕` with Mini Dock or System Tray:** Closing the main window in interactive mode minimizes to tray (`close.accepted = false`) only when tray is available and `forceQuitApp == false`; Tray `Quit`, `Ctrl+Q`, `MoreMenu -> Quit`, and headless diagnostic runs always terminate the process.
- **Ambient DSP math safety & settings restoration:** Rain/Cafe/Fireplace generators must remain finite (`std::isfinite`), bounded (`RMS in [0.005, 0.25]`, peak `<= 0.60`), and silent (`RMS < 1e-5`) at `0.0`; `runDspDiagnostics()` must restore original user settings after testing.
- **Keyboard shortcut focus isolation (`Ctrl+K`, `B`, `D`, `Ctrl+Q`):** Single-key shortcuts (`B`, `D`) only fire in global `KeyboardFunction.qml` when no text input (`CommandPalette` search, `PlaylistView` search, `SongInfoDialog` editor) holds focus; `Esc` closes overlays cleanly.

---

### Task 1: Foundation — `Qt6::Widgets`, `QApplication`, `TrayController` & Diagnostic CLI Scaffolding

**Files:**
- Modify: `CMakeLists.txt`
- Modify: `main.cpp`
- Create: `traycontroller.h`
- Create: `traycontroller.cpp`
- Modify: `musicloader.h`
- Modify: `musicloader.cpp` (`runEngineDiagnostics`)

**Interfaces:**
- Produces `TrayController`: `Q_PROPERTY(bool systemTrayAvailable READ systemTrayAvailable CONSTANT)`, `Q_PROPERTY(bool miniDockVisible READ miniDockVisible WRITE setMiniDockVisible NOTIFY miniDockVisibleChanged)`, slots `updateTrackInfo(title, artist)`, `updatePlayState(playing)`, `notifyMinimizedOnce()`, `requestMainWindowToggle()`, signals `playPauseRequested()`, `nextTrackRequested()`, `prevTrackRequested()`, `toggleMainWindowRequested()`, `showMainWindowRequested()`, `miniDockToggledRequested(bool)`, `quitRequested()`.
- Produces `main.cpp` CLI options: `--mini-dock`, `--cmd-palette`, `--playlist-tab <int>`, `--vibe <int>` alongside existing screenshot/diagnostic args.

- [ ] **Step 1: Add `TC-ENG-06` tray-controller & LRC sync diagnostic scaffold check plan**
  Ensure `TrayController` works deterministically under `QT_QPA_PLATFORM=offscreen` and reports `systemTrayAvailable` accurately without native crash.
- [ ] **Step 2: Create `traycontroller.h` and `traycontroller.cpp`**
  Implement `TrayController(QObject *parent)` lazily initializing `QSystemTrayIcon` + `QMenu` only if `QSystemTrayIcon::isSystemTrayAvailable()` is true; connect tray actions cleanly and expose properties/signals to QML & `MusicLoader`.
- [ ] **Step 3: Update `CMakeLists.txt` and `main.cpp`**
  Link `Qt6::Widgets`, add `traycontroller.h`/`traycontroller.cpp` and planned QML files (`MiniDockWindow.qml`, `CommandPalette.qml`), replace `QGuiApplication` with `QApplication`, wire `TrayController` signals cleanly, set `app.setQuitOnLastWindowClosed(false)` only in interactive mode, and add `--vibe`, `--mini-dock`, `--cmd-palette`, `--playlist-tab` CLI args for offscreen verification.
- [ ] **Step 4: Build and smoke-verify (`--run-dsp-tests`)**
  Run `cmake --build ...` and offscreen `--run-dsp-tests`; assert `EXIT=0` and zero crash in `-platform offscreen`.

---

### Task 2: C++ Audio & Core Engine Upgrades (`AudioDspEngine` Ambient + `MusicLoader` Lyrics/Waveform/A-B Loop/Vibe/Pomodoro/Library)

**Files:**
- Modify: `audiodspengine.h`
- Modify: `audiodspengine.cpp`
- Modify: `musicloader.h`
- Modify: `musicloader.cpp`

**Interfaces:**
- Produces on `AudioDspEngine`:
  - `ambientRainLevel`, `ambientCafeLevel`, `ambientFireplaceLevel` (`qreal 0.0..1.0`)
  - Procedural Rain/Cafe/Fireplace filters in `processStereoDspSample(float &left, float &right)` + updated `isAudibleDspActive()`
  - `runDspDiagnostics()` `TC-DSP-07` validating finite bounded RMS for Rain/Cafe/Fireplace and silence invariance
- Produces on `MusicLoader`:
  - `currentLyricLine` (`QString`) parsed cleanly with LRC `[mm:ss.xx]` binary search & `<mm:ss.xx>` tag stripping
  - `currentWaveform` (`QVariantList` of `96` normalized `[0.08..1.0]` floats decoded via background `QThread` + `QAudioDecoder` with `3500 ms` timeout and seeded fallback, cached in `m_waveformCache`)
  - `loopStartMs`, `loopEndMs`, `abLoopActive`, `toggleAbLoopStep()`, `setAbLoopPoints()`, `clearAbLoop()`, enforced in position ticks with `150 ms` cooldown and cleared on track change
  - `activeSceneIndex` (`-1..3`), `applyVibeScene(int sceneIndex)`, `signalPathNodes` (`QStringList`)
  - `pomodoroMode` (`0=Off,1=Focus,2=Break`), `pomodoroRemainingSec`, `startPomodoro(focusMins, breakMins)`, `stopPomodoro()`, `pomodoroPhaseCompleted(int)`
  - `getUpNextList()`, `getLibraryGroups(groupBy)`, `playGroup(trackIndices)`
  - Diagnostics `TC-ENG-06`, `TC-ENG-07`, `TC-ENG-08`, `TC-ENG-09` in `runEngineDiagnostics()`

- [ ] **Step 1: Add procedural ambient state, setters, QSettings persistence, and `TC-DSP-07` in `AudioDspEngine`**
  Implement atomic/thread-safe stereo Rain, Cafe, Fireplace generators inside `audiodspengine.h/.cpp` and add `TC-DSP-07` test assertions in `runDspDiagnostics()`.
- [ ] **Step 2: Implement C++ `currentLyricLine`, background `WaveformWorker` (`QThread` + `QAudioDecoder`), and A-B Loop in `MusicLoader`**
  Implement LRC parser/binary search matching `TC-ENG-05`, sequential abort-on-switch waveform decoder with fallback contour + clean thread shutdown in `~MusicLoader()`, and A-B Loop state machine & position jump enforcement.
- [ ] **Step 3: Implement Vibe Scenes (`0..3`), Pomodoro Timer, `signalPathNodes`, and Library Group/Up-Next queries + `TC-ENG-06..09` in `MusicLoader`**
  Connect scene switching across Theme, EQ preset, Crossfade, Analog Warmth, Vocal Removal, Normalization, Ambient levels, and Pomodoro; implement `getUpNextList()` and `getLibraryGroups("album"|"artist"|"genre")`.
- [ ] **Step 4: Build & run `--run-dsp-tests` and `--run-analog-tests`**
  Verify `TC-ENG-01..09`, `TC-DSP-01..07`, `TC-PHYS-01A/B/C`, `TC-AUDIO-01/02`, `TC-PERF-01` all output `PASS` and exit `0`.

---

### Task 3: Floating Dynamic-Island Mini Dock (`MiniDockWindow.qml`) & Tray Integration (`Main.qml`, `MoreMenu.qml`, `KeyboardFunction.qml`)

**Files:**
- Create: `MiniDockWindow.qml`
- Modify: `Main.qml`
- Modify: `MoreMenu.qml`
- Modify: `KeyboardFunction.qml`

**Interfaces:**
- Consumes `musicLoader`, `trayController`, `currentTheme`, `forceQuitApp`, `requestFullQuit()`, `openMiniDock()`, `restoreMainWindow()`.

- [ ] **Step 1: Create `MiniDockWindow.qml`**
  Frameless Always-on-Top obsidian pill (`460x70`) featuring spinning album cover, Title + Artist, **1 live synced Lyric line** bound to `musicLoader.currentLyricLine` (with crisp fallback), drag-to-move `MouseArea`, double-click restore, and `Prev / Play-Pause / Next / Restore / Close` controls.
- [ ] **Step 2: Wire `TrayController`, `MiniDockWindow`, `onClosing` hide-to-tray, and `Ctrl+Q` / `MoreMenu` Quit in `Main.qml` & `MoreMenu.qml`**
  Ensure closing Main minimizes to tray when tray available & `!forceQuitApp` & interactive mode; opening Mini Dock hides Main and restoring shows/raises Main cleanly. Update `KeyboardFunction.qml` for `B` (A-B Loop), `D` (Mini Dock), `Ctrl+K` (Command Palette trigger), `Ctrl+Q` (Quit).
- [ ] **Step 3: Build & visually verify Mini Dock screenshot (`--mini-dock`)**
  Capture offscreen screenshot of Mini Dock & Main UI; verify `QML_ERR_COUNT=0` and inspect PNGs cleanly via `read_file`.

---

### Task 4: Acoustic Waveform Seekbar & A-B Loop UI (`ProgressBar.qml`, `Main.qml`)

**Files:**
- Modify: `ProgressBar.qml`
- Modify: `Main.qml`

**Interfaces:**
- Consumes `musicLoader.currentWaveform`, `musicLoader.loopStartMs`, `musicLoader.loopEndMs`, `musicLoader.abLoopActive`, `musicLoader.toggleAbLoopStep()`, `musicLoader.clearAbLoop()`.

- [ ] **Step 1: Upgrade `ProgressBar.qml` to 96-bar Acoustic Waveform Seekbar + A-B Loop Highlight Region**
  Render real peak bars (smooth fallback bar pattern if array empty), glowing `[A..B]` loop window, `[A]`/`[B]` bracket indicators, crisp hover needle + timestamp tooltip, and smooth scrubbing without visual jitter.
- [ ] **Step 2: Add compact `[A-B]` pill & active Pomodoro indicator in `Main.qml` timestamp bar**
  Keep `540x270` responsive layout clean and non-overlapping.
- [ ] **Step 3: Build & capture `1280x800` and `540x270` screenshots**
  Inspect rendered Waveform Seekbar + A-B Loop visual quality and `QML_ERR_COUNT=0`.

---

### Task 5: 1-Tap Vibe Scenes, Ambient Soundscape Mixer, Pomodoro UI & Signal Path HUD (`Main.qml`, `MoreMenu.qml`, `EqualizerView.qml`)

**Files:**
- Modify: `Main.qml`
- Modify: `MoreMenu.qml`
- Modify: `EqualizerView.qml`

**Interfaces:**
- Consumes `musicLoader.activeSceneIndex`, `musicLoader.applyVibeScene(idx)`, `musicLoader.signalPathNodes`, `musicLoader.pomodoroMode`, `musicLoader.pomodoroRemainingSec`, `musicLoader.startPomodoro()`, `musicLoader.stopPomodoro()`, and `musicLoader.dspEngine.ambientRainLevel / ambientCafeLevel / ambientFireplaceLevel / vinylCrackle`.

- [ ] **Step 1: Add compact Vibe Scene Strip (`Focus | Night | Karaoke | Pure`) + `[Ctrl+K]` & `[Mini Dock]` pills to `Main.qml`**
  Auto-collapses cleanly when window width/height becomes compact (`<= 740px`), synced to `Karaoke` opening `LiveLyricsStage`.
- [ ] **Step 2: Add 4th Studio Tab (`AMBIENT & PATH`) in `EqualizerView.qml` + quick Pomodoro / Ambient / Quit controls in `MoreMenu.qml`**
  Provide smooth Rain/Cafe/Fireplace/Crackle sliders, Pomodoro `25/5` start/stop pill, and transparent live Signal Path node badges (`Bit-Clean` vs `Mastering Chain`).
- [ ] **Step 3: Build & capture Main Vibe + Equalizer Tab 3 (`AMBIENT & PATH`) screenshots**
  Verify rendering via `read_file` and check `QML_ERR_COUNT=0`.

---

### Task 6: Command Palette (`CommandPalette.qml`) & Smart Library / Up Next Tabs (`PlaylistView.qml`, `Main.qml`)

**Files:**
- Create: `CommandPalette.qml`
- Modify: `PlaylistView.qml`
- Modify: `Main.qml`
- Modify: `CMakeLists.txt` (ensure registered)

**Interfaces:**
- Consumes `musicLoader.playlist`, `musicLoader.getUpNextList()`, `musicLoader.getLibraryGroups(kind)`, `musicLoader.playGroup()`, `musicLoader.playAt()`, `musicLoader.playNext()`, `musicLoader.applyVibeScene()`, `musicLoader.toggleAbLoopStep()`, `musicLoader.startPomodoro()`, `root.toggleMiniDock()`.

- [ ] **Step 1: Implement `CommandPalette.qml`**
  Centered glassmorphic modal triggered by `Ctrl+K` or header search pill; instant filter across Quick Actions/Scenes + Library Tracks; `Up`/`Down`/`Enter`/`Esc` full keyboard navigation returning focus to `KeyboardFunction` on close.
- [ ] **Step 2: Upgrade `PlaylistView.qml` to 6 Smart Tabs (`All | Queue | Fav | Albums | Artists | Genres`)**
  Show live Up Next sequence in `Queue`, collapsible/clickable group cards with track counts & inline expansion in `Albums / Artists / Genres`, preserving all existing drag-reorder / favorite / context-menu behavior in `All` & `Favorites`.
- [ ] **Step 3: Full Verification Suite & Final Clean-Up**
  Rebuild clean, run `--run-dsp-tests` (`TC-ENG-01..09`, `TC-DSP-01..07`) and `--run-analog-tests` (`TC-PHYS-01A/B/C`, `TC-AUDIO-01/02`, `TC-PERF-01`), capture and visually inspect Command Palette, Playlist Smart Tabs, Mini Dock, Waveform `1280x800`, Equalizer `AMBIENT & PATH`, and `540x270` responsive screenshots, assert `QML_ERR_COUNT=0`, and remove any temporary `test_run.log` / temporary build scratch files.

---

## Plan Self-Review

1. **Spec Coverage Check:** Every section of `docs/superpowers/specs/2026-11-15-ultra-update-design.md` (Pillar 1 Tray + Mini Dock `3A` + hide-on-close `2A`, Pillar 2 `QAudioDecoder` Waveform + A-B Loop + C++ LRC sync, Pillar 3 Procedural Ambient Mixer + 4 Vibe Scenes + Pomodoro + Signal Path HUD, Pillar 4 `Ctrl+K` Command Palette + 6 Library/Queue Tabs, plus `TC-ENG-06..09` and `TC-DSP-07`) maps cleanly to Tasks 1–6.
2. **Step Scan & Type Consistency:** Signal/property names match across tasks (`TrayController`, `currentWaveform`, `currentLyricLine`, `loopStartMs`/`loopEndMs`/`abLoopActive`, `ambientRainLevel`/`ambientCafeLevel`/`ambientFireplaceLevel`, `activeSceneIndex`, `pomodoroMode`/`pomodoroRemainingSec`, `signalPathNodes`, `getUpNextList()`, `getLibraryGroups()`, `playGroup()`).
3. **Review Focus Coverage:** All 5 failure modes in Review Focus (offline/corrupt waveform fallback, stale cancel + A-B reset on track skip, interactive close-to-tray vs diagnostic clean exit, bounded finite ambient DSP & settings restore, shortcut focus isolation) have explicit implementations and verification steps in Tasks 1–6.
