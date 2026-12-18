# VynilPlayer Ultra Update Design Specification ("The Adaptive Daily Companion")

**Date:** 2026-11-15  
**Status:** Approved by user (`OK làm theo đề xuất`)  
**Target Codebase:** `ASSIGMENT_MusicPlayer` (Qt 6.9.3 C++ / Qt Quick QML, Windows)

---

## 1. Product Goal & Design Principles

Transform the existing turntable music player from a rich single-window vinyl studio into an effortless **"Adaptive Daily Companion"** that delights four distinct user personas without cluttering the cockpit:

1. **Multitasking Desktop Users:** Dynamic-Island Always-on-Top Floating Mini Dock + Windows System Tray (`QSystemTrayIcon`) eliminate Alt-Tab friction.
2. **Focus / Study Listeners & Practice Musicians:** Real acoustic Waveform Seekbar (`QAudioDecoder`), 2-point `[A]-[B]` Loop, real-time procedural Ambient Soundscapes (Rain / Cafe / Fireplace), and Pomodoro Focus Timer.
3. **Casual / Party / Karaoke Users:** 1-Tap Vibe Scenes (`Deep Focus`, `Late Night`, `Karaoke Party`, `Audiophile Pure`) + synced live lyric bar in Mini Dock + Command Palette (`Ctrl+K`).
4. **Audiophiles:** Transparent live Signal Path HUD + clean Direct Pass-Through in `Audiophile Pure` mode + zero-artifact DSP mixing.

### Non-Goals (Already Implemented — Reuse, Never Duplicate)
The existing codebase already implements Dual-Deck Crossfade (`0..12s`), Sleep Timer (`1..240m`), `-14 LUFS` Loudness Normalization, Line-by-Line LRC Sync (`LiveLyricsStage.qml`), 5-Band Biquad EQ, 32-Band FFT, McIntosh Dual VU Meters, Tri-Drive Motor Physics, DJ Scratch, RIAA/Cartridge/12AX7 Tube Warmth, `Play Next`, Favorites, and Multi-Field Search. All new features integrate directly with these existing primitives.

---

## 2. Global Constraints & Safety Requirements

1. **Dependencies (`CMakeLists.txt`):**
   - Add `Qt6::Widgets` (`find_package` and `target_link_libraries`) to enable `QApplication` + `QSystemTrayIcon` + `QMenu` in `main.cpp`.
   - Use `QAudioDecoder` from existing `Qt6::Multimedia` for offline track waveform scanning (no external binaries or third-party codecs required).
2. **Audio Quality & Thread Safety (`AudioDspEngine`):**
   - Never open a second competing `QAudioSink` for ambient sounds. Mix procedural stereo Rain / Cafe / Fireplace directly inside `AudioDspEngine::processStereoDspSample()`, placed **post-`-14 LUFS` AGC** and **pre-`std::tanh` soft limiter**, using lock-free `std::atomic<float>` level controls or queued main-thread setters.
   - Zero `NaN` / `Inf`, peak amplitude bounded `<= 0.60` when ambient soloed, and `isAudibleDspActive()` MUST return `true` whenever any ambient level `> 0.005f` (while returning `false` in `Audiophile Pure` so direct playback routes cleanly).
3. **Tray Close vs Headless Diagnostics (`main.cpp` & `Main.qml`):**
   - In normal interactive execution, closing the main window (`✕`) hides the window to System Tray (`quitOnLastWindowClosed = false`) unless explicitly quit via Tray `Quit`, `MoreMenu -> Quit`, or `Ctrl+Q`.
   - When diagnostic or screenshot CLI flags (`--screenshot`, `--run-dsp-tests`, `--run-analog-tests`) are active, `quitOnLastWindowClosed` MUST remain standard or exit cleanly on `QCoreApplication::quit()` without blocking, and tray popups/messages MUST guard `QSystemTrayIcon::isSystemTrayAvailable()` for `-platform offscreen` safety.
4. **UI Cleanliness & Responsiveness:**
   - Main window continues to work cleanly down to `minimumWidth: 540`, `minimumHeight: 270` with zero overlapping controls and zero `QML_ERROR:` runtime warnings.
   - New QML files (`MiniDockWindow.qml`, `CommandPalette.qml`) are registered in `CMakeLists.txt` under `qt_add_qml_module(appASSIGMENT_MusicPlayer ... QML_FILES ...)`.

---

## 3. Architecture by Pillar

### Pillar 1: Dynamic-Island Floating Mini Dock & Windows System Tray

- **Files:** `CMakeLists.txt`, `main.cpp`, `traycontroller.h`, `traycontroller.cpp`, `MiniDockWindow.qml`, `Main.qml`, `MoreMenu.qml`, `KeyboardFunction.qml`.
- **C++ `TrayController` (`traycontroller.h/.cpp`):**
  - Wraps `QSystemTrayIcon` + `QMenu` cleanly; exposed as QML context property `trayController`.
  - Exposes `Q_PROPERTY(bool systemTrayAvailable READ systemTrayAvailable CONSTANT)`.
  - Menu actions:
    1. Disabled status header (`currentTrackDisplay` updated on track change).
    2. `Play` / `Pause` (synced with `MusicLoader::playStateChanged`).
    3. `Previous Track` / `Next Track`.
    4. `Show / Hide Main Window`.
    5. `Toggle Floating Mini Dock` (checkable, synced via `miniDockVisible` property/signal).
    6. `Quit` -> emits `quitRequested()` -> Main sets `forceQuitApp = true` and quits cleanly.
  - Tray icon double/single trigger emits `activateMainWindowRequested()`.
- **Main Window Close & Dock Switch (`Main.qml`):**
  - `property bool forceQuitApp: false` + `function requestFullQuit()`.
  - `onClosing: (close) =>`: if interactive desktop run (`trayController && trayController.systemTrayAvailable && !root.forceQuitApp && !root.isDiagnosticRun`), sets `close.accepted = false`, hides `root`, and calls `trayController.notifyMinimizedOnce()`.
  - Opening Mini Dock (`openMiniDock()`) shows `MiniDockWindow` and hides `root` (per user option `2A`). Restoring from Mini Dock (`restoreMainWindow()`) raises/shows `root` and hides `MiniDockWindow`.
- **Floating Mini Dock (`MiniDockWindow.qml`):**
  - Frameless Always-on-Top translucent pill window (`Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint`, `width: 460`, `height: 70`, default bottom-right desktop edge).
  - Visual content (`3A`): Spinning circular 44×44 album art (`musicLoader.albumArt`), Track Title + Artist, **1 live synced Lyric line** bound to `musicLoader.currentLyricLine` (with smooth opacity fade and subtle fallback `"♪ " + currentArtist` when track has no timed LRC), `Prev / Play-Pause / Next / Restore(↗) / Close(✕)` icon buttons.
  - Smooth drag-anywhere relocation via delta tracking + double-click restores Main Window.

### Pillar 2: Acoustic Waveform Seekbar & A-B Loop

- **Files:** `musicloader.h`, `musicloader.cpp`, `ProgressBar.qml`.
- **Synced Lyric String in C++ (`MusicLoader`):**
  - Add `Q_PROPERTY(QString currentLyricLine READ currentLyricLine NOTIFY currentLyricLineChanged)`.
  - Parses `[mm:ss.xx]` timestamps and `[offset:...]` from `SongMeta::lyrics`, strips inline `<mm:ss.xx>` karaoke word tags identically to `LiveLyricsStage.qml` (`TC-ENG-05`), and updates efficiently on `positionChanged` / `precisePositionMsChanged` / track switch.
- **Background Waveform Extraction (`MusicLoader`):**
  - `static constexpr int kWaveformBins = 96;`
  - `Q_PROPERTY(QVariantList currentWaveform READ currentWaveform NOTIFY currentWaveformChanged)`
  - Background worker on a dedicated `QThread` using `QAudioDecoder` decodes the active track (`requestWaveformForFile(filePath)`), computes RMS/peak amplitude per bin normalized into `[0.08, 1.0]` with `std::pow(v, 0.68)` dynamic compression, and caches in `QHash<QString, QVariantList> m_waveformCache`.
  - Staleness cancellation: skips stale decode work immediately if `currentFilePath()` changed.
  - Deterministic fallback envelope: if `QAudioDecoder` fails/times out (`> 3500 ms` or unsupported codec in offscreen tests), computes a seeded smooth acoustic contour so the seekbar never renders blank.
- **A-B Loop Engine (`MusicLoader`):**
  - `Q_PROPERTY(qint64 loopStartMs READ loopStartMs NOTIFY abLoopChanged)` (`-1` unset)
  - `Q_PROPERTY(qint64 loopEndMs READ loopEndMs NOTIFY abLoopChanged)` (`-1` unset)
  - `Q_PROPERTY(bool abLoopActive READ abLoopActive NOTIFY abLoopChanged)`
  - `Q_INVOKABLE void toggleAbLoopStep()` (Unset -> sets A; A set -> sets B clamped to `>= A + 500ms`; Both set -> clears both).
  - `Q_INVOKABLE void setAbLoopPoints(qint64 startMs, qint64 endMs)` / `clearAbLoop()`.
  - Enforced in position tick with `150ms` jump debounce (`m_abLoopLastJumpMs`) so loop playback restarts crisply at `loopStartMs` without double-seeking; cleared automatically when switching tracks.
- **`ProgressBar.qml` Visual Upgrade:**
  - Renders 96 vertical rounded waveform bars inside track bounds (`height: 28`), colored with `accentColor` for played portion, subtle light translucent slate for unplayed, and hover highlight bar at cursor X.
  - Highlights active `[loopStartMs, loopEndMs]` band + displays crisp `[A]` and `[B]` bracket markers + compact clickable `[A-B]` pill toggle beside timestamps (also controllable via hotkey `L` -> keep `L` for Lyrics! Use `B` or `]` — `[/]` already shifts lyric offset! Use `K` or `Ctrl+B` / `A`? Let's assign **`G`** or **`Ctrl+L`** for A-B Loop step so existing shortcuts `L`, `P`, `E`, `M`, `S`, `R`, `F`, `Space`, `[`, `]` stay 100% intact!). Wait — let's pick **`Shift+B`** or **`Ctrl+Shift+B`** or **`B`** (`B` is unused in `KeyboardFunction.qml`! Let's verify free keys before finalizing keymap).

### Pillar 3: 1-Tap Vibe Scenes, Real-Time Ambient Mixer, Pomodoro Focus & Signal Path HUD

- **Files:** `audiodspengine.h`, `audiodspengine.cpp`, `musicloader.h`, `musicloader.cpp`, `Main.qml`, `MoreMenu.qml`, `EqualizerView.qml`.
- **Procedural Stereo Ambient Synthesizer (`AudioDspEngine`):**
  - Properties (persisted in `QSettings` `ambient/*`, clamping `0.0 .. 1.0`):
    - `ambientRainLevel`
    - `ambientCafeLevel`
    - `ambientFireplaceLevel`
  - Generator architecture inside `processStereoDspSample(float &left, float &right)`:
    - Independent fast xorshift32 PRNG per channel/generator (audio-thread local, zero heap allocation).
    - **Rain:** One-pole pinking filter + soft 2.2kHz air shimmer + subtle stochastic droplet impulses scaled by `0.15f * rain`.
    - **Cafe:** Warm brownian low murmur (`~420Hz` one-pole smoothed noise modulated by slow `0.17Hz` organic breath envelope + rare ultra-soft cup-tink impulse) scaled by `0.14f * cafe`.
    - **Fireplace:** Deep rumble (`~110Hz` one-pole brown noise) + soft mid-band crackle/pop impulses with exponential envelope decay scaled by `0.18f * fireplace`.
  - Update `isAudibleDspActive()` to check `m_rainLevel > 0.005f || m_cafeLevel > 0.005f || m_fireplaceLevel > 0.005f`.
- **Vibe Scenes (`MusicLoader`):**
  - `Q_PROPERTY(int activeSceneIndex READ activeSceneIndex NOTIFY activeSceneChanged)` (`-1 = Custom`, `0 = Deep Focus`, `1 = Late Night`, `2 = Karaoke Party`, `3 = Audiophile Pure`).
  - `Q_INVOKABLE void applyVibeScene(int sceneIndex)`:
    - **0 (`Deep Focus`):** Theme `0`, EQ Preset `4` (Vocal clarity), Crossfade `4s`, `tubeWarmth = 0.0`, `vocalRemovalLevel = 0.0`, `loudnessNormalization = true`, `ambientRainLevel = 0.35`, `ambientCafeLevel = 0.15`, `ambientFireplaceLevel = 0.0`, auto-starts Pomodoro (`25/5`) if inactive.
    - **1 (`Late Night`):** Theme `1` (Vintage Amber), EQ Preset `1` (Bass Boost), Crossfade `6s`, `tubeWarmth = 0.65`, `vocalRemovalLevel = 0.0`, `loudnessNormalization = true`, `ambientRainLevel = 0.20`, `ambientCafeLevel = 0.0`, `ambientFireplaceLevel = 0.40`.
    - **2 (`Karaoke Party`):** Theme `2` (Sport Carbon), EQ Preset `3` (Pop), Crossfade `2s`, `tubeWarmth = 0.15`, `vocalRemovalLevel = 0.85`, `ambient* = 0.0` (and Main QML reacts cleanly to open `isLyricsStageActive = true`).
    - **3 (`Audiophile Pure`):** EQ Preset `0` (Flat), `riaaMode = false`, `tubeWarmth = 0.0`, `vinylCrackle = 0.0`, `vocalRemovalLevel = 0.0`, `loudnessNormalization = false`, `ambient* = 0.0`.
- **Pomodoro Focus Timer (`MusicLoader`):**
  - `Q_PROPERTY(int pomodoroMode READ pomodoroMode NOTIFY pomodoroChanged)` (`0=Off`, `1=Focus`, `2=Break`)
  - `Q_PROPERTY(int pomodoroRemainingSec READ pomodoroRemainingSec NOTIFY pomodoroChanged)`
  - `Q_INVOKABLE void startPomodoro(int focusMinutes = 25, int breakMinutes = 5)` / `stopPomodoro()`
  - Emits `pomodoroPhaseCompleted(int finishedMode)` when countdown completes and auto-switches Focus <-> Break while notifying Windows Tray if available.
- **Signal Path HUD (`AudioDspEngine` / `MusicLoader` + `EqualizerView.qml` & compact chip):**
  - `Q_PROPERTY(QStringList signalPathNodes READ signalPathNodes NOTIFY signalPathChanged)`: dynamically summarizes active audio nodes from source format through EQ, RIAA/Cartridge, Tube, Vocal Reduction, Ambient Mixer, `-14 LUFS` AGC, and Soft Limiter -> Output Device (or `Bit-Clean Direct Pass-Through` when uncolored).
- **UI Placement:**
  - Slim **Vibe Scene Pill Bar** in Main top status zone (collapses gracefully to single active Vibe pill below `740px` width).
  - **Ambient Mixer** (Rain / Cafe / Fireplace / Crackle sliders) & **Pomodoro Controls** accessible inside `MoreMenu.qml` (and quick toggle badge) + **Signal Path HUD** tab/footer in `EqualizerView.qml`.

### Pillar 4: Command Palette (`Ctrl+K`) & Smart Library / Up Next Tabs

- **Files:** `musicloader.h`, `musicloader.cpp`, `CommandPalette.qml`, `PlaylistView.qml`, `Main.qml`, `KeyboardFunction.qml`, `CMakeLists.txt`.
- **Library Query Helpers (`MusicLoader`):**
  - `Q_INVOKABLE QVariantList getUpNextList() const`: returns ordered upcoming `{ index, title, artist, album }` dictionaries starting after `currentIndex` (following either `m_shuffleBag` when Shuffle is active or sequential wrap when Repeat All is active).
  - `Q_INVOKABLE QVariantList getLibraryGroups(const QString &groupBy) const`: groups `m_musicFiles` by `"album"`, `"artist"`, or `"genre"` returning sorted `{ name, count, trackIndices, coverPath }`.
  - `Q_INVOKABLE void playGroup(const QVariantList &trackIndices)`: plays the first track of the selected group.
- **Command Palette (`CommandPalette.qml`):**
  - Modal overlay invoked via `Ctrl+K` (or header command pill).
  - Case-insensitive query filtering both built-in **Commands & Scenes** (`Deep Focus`, `Late Night`, `Karaoke Party`, `Audiophile Pure`, `Toggle Mini Dock`, `Toggle Lyrics`, `Set/Clear A-B Loop`, `Start Pomodoro 25m`, `Stop Pomodoro`, `Equalizer`, `Playlist`, EQ Presets, Sleep Timers) and **Library Tracks**.
  - Keyboard navigation (`Up`/`Down`/`Enter`/`Esc`) with zero focus trapping regressions.
- **Playlist Smart Tabs (`PlaylistView.qml`):**
  - Upgrades filter bar into segmented tabs: **`All | Up Next | Favorites | Albums | Artists | Genres`**.
  - `Up Next` displays exact live queue after the active song; `Albums / Artists / Genres` renders clean collapsible/clickable group cards showing track count + `Play` + expandable inline tracks with `Play Next`.

---

## 4. Verification Plan

1. **Automated C++ Test Cases (`--run-dsp-tests`, `--run-analog-tests`):**
   - `TC-ENG-06`: LRC live single-line sync & inline tag stripping verification (`currentLyricLine`).
   - `TC-ENG-07`: A-B Loop step cycling, minimum gap clamping, track-switch auto-reset.
   - `TC-ENG-08`: Up Next Queue & Album/Artist/Genre grouping counts.
   - `TC-ENG-09`: Vibe Scene preset state matrix, Pomodoro phase transitions, Signal Path list.
   - `TC-DSP-07`: Procedural Rain / Cafe / Fireplace audio math tests (zero NaN/Inf, bounded RMS, frequency differentiation).
   - Existing `TC-ENG-01..05`, `TC-DSP-01..06`, `TC-PHYS-01A/B/C`, `TC-AUDIO-01/02`, `TC-PERF-01` MUST remain 100% PASS.
2. **Offscreen Visual Verification (`QT_QPA_PLATFORM=offscreen`):**
   - Capture & inspect screenshots at `1280x800`, `540x270`, Mini Dock (`460x70`), Command Palette (`1280x800`), Equalizer Signal Path (`520x440`), and Playlist Tabs (`430x520`), asserting `QML_ERR_COUNT=0`.
