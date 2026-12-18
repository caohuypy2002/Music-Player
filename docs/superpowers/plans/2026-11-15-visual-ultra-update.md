# Visual Ultra Update — Implementation Plan

> **For agentic workers:** Execute inline task-by-task (`executing-plans`), verifying build + C++ diagnostics + zero `QML_ERROR` + rendered screenshot inspection after changes.

**Goal:** Deliver the complete Visual Ultra Update for `ASSIGMENT_MusicPlayer` covering Method A (Unified Single-Window Slide-Over Drawer & Frosted Sheet + optional Pop-out), Style 1 (Dual Hero Deck + collapsible Studio HUD + Compact `540x270` mode + Full-Window Immersive Lyrics), Zero-Jank Play/Pause & Tonearm Physics, GPU GLSL Shader Mesh + `MultiEffect` Blur, crisp Typography/SVG Icons, and Upgraded Visualizers.

**Architecture:** Extract `PlaylistPanel` and `EqualizerPanel` so the same interactive code runs seamlessly inside `Main.qml` overlays (with `MultiEffect` frosted glass) AND optional detached `PlaylistView`/`EqualizerView` windows. Move frame-by-frame turntable rotation and tonearm kinematics onto vsync-locked `FrameAnimation` + smooth C++ Pause coast-down telemetry in `AudioDspEngine`, remove Pause UI-thread stalls (`saveSessionState` debouncing + eliminating repeated 16ms WASAPI flushes), compile `shaders/ambient_mesh.frag` via `Qt6::ShaderTools`, and standardize `Segoe UI` / `Cascadia Mono` fonts + `AppIcon` SVG vectors across all QML components.

**Tech Stack:** C++20, Qt 6.9.3 (`Core`, `Quick`, `QuickControls2`, `Multimedia`, `Widgets`, `Quick.Effects`, `Quick.Shapes`, `ShaderTools`), `Ninja` / `llvm-mingw1706_64`.

---

## Global Constraints & Review Focus

1. Preserve all CLI flags (`--run-dsp-tests`, `--run-analog-tests`, `--playlist-tab`, `--eq-tab`, `--lyrics`, `--cmd-palette`, `--mini-dock`, `--micro-cam`, `--screenshot`, `--width`, `--height`, `--window-capture`) with zero regressions.
2. Zero `QML_ERROR:` / `TypeError` / binding loop warnings in stderr during offscreen & desktop execution.
3. No temporary `.png` or `.log` leftovers inside the repo root after verification (write screenshots to `<Artifact Directory Path>`).

---

### Task 1: C++ Zero-Jank Backbone, Typography, Paused Coast-Down Physics, Async Save & Live PCM Extraction

**Files:**
- Modify: `CMakeLists.txt`
- Modify: `main.cpp`
- Modify: `audiodspengine.h`
- Modify: `audiodspengine.cpp`
- Modify: `musicloader.h`
- Modify: `musicloader.cpp`

**Implementation Steps:**
1. **`audiodspengine.h` & `audiodspengine.cpp`:**
   - Add `Q_INVOKABLE QVariantList readRecentWaveformSamples(int count = 64) const;` returning normalized floats `[-1.0, 1.0]` copied safely backwards from `m_writeHead` in `m_ringBuffer` (modulo `RING_BUFFER_SIZE`).
   - Extract motor speed / wow-flutter integration into helper `void updateMotorDynamics(bool isPlaying);` and visualizer level decay into `void decayVisualizerLevels();`.
   - Fix `processDspFrame()`: when `!isPlaying`, call `decayVisualizerLevels()` AND `updateMotorDynamics(false)` (instead of returning early via `resetLevels()`), so `m_motorSpeedRatio` & `m_currentRpm` smoothly coast down according to `Direct` / `Belt` / `Mag-Lev` inertia on Pause, and DO NOT call `flushMasterDspSink()` on every 16ms paused tick. Keep `resetLevels()` callable from `setEnabled(false)` / shutdown without breaking `m_masterDspSink`.
   - Extend `runHyperAnalogDiagnostics()` with:
     - `TC-PHYS-02`: Simulated Pause coast-down check verifying `m_currentRpm` smoothly decays monotonically (non-zero midway, finite, no negative snap on Belt/Mag-Lev).
     - `TC-PCM-01`: Push known synthetic wave values into ring buffer via `pushSample()` (guarded/restored or non-destructive check) and assert `readRecentWaveformSamples(32)` returns `32` finite bounded values matching non-zero amplitude.
2. **`musicloader.h` & `musicloader.cpp`:**
   - Add `QTimer *m_saveStateTimer = nullptr;` (`400ms` single-shot) initialized in `MusicLoader::MusicLoader`.
   - Add `void scheduleSaveSessionState();` and replace hot-path blocking `saveSessionState()` calls inside `pauseMusic()`, `setPosition()`, `setVolume()`, `setMuted()`, `setShuffle()` with `scheduleSaveSessionState()`.
   - Flush `saveSessionState()` synchronously inside `~MusicLoader()` if `m_saveStateTimer && m_saveStateTimer->isActive()` so closed sessions never lose resume position.
3. **`main.cpp`:**
   - Configure default application font cleanly before loading QML:
     ```cpp
     QFont appFont;
     appFont.setFamilies({QStringLiteral("Segoe UI"), QStringLiteral("Bahnschrift"), QStringLiteral("Microsoft Sans Serif"), QStringLiteral("sans-serif")});
     appFont.setStyleHint(QFont::SansSerif);
     app.setFont(appFont);
     ```
   - Ensure screenshot CLI helper also exposes quick flags (`--hero-cover`, `--studio-hud`) if passed so every single state can be deterministically automated cleanly.
4. **`CMakeLists.txt`:**
   - Add `ShaderTools` to `find_package(Qt6 REQUIRED COMPONENTS ...)`, link `Qt6::ShaderTools`, register `shaders/ambient_mesh.frag` via `qt_add_shaders(...)`, and list new QML components (`AppIcon.qml`, `FrostedSurface.qml`, `PlaylistPanel.qml`, `EqualizerPanel.qml`).

**Verification:**
- Reconfigure with CMake + build (`BUILD_EXIT=0`).
- Run `appASSIGMENT_MusicPlayer.exe --run-dsp-tests` and `appASSIGMENT_MusicPlayer.exe --run-analog-tests` -> assert all old tests + `TC-PHYS-02` + `TC-PCM-01` PASS cleanly.

---

### Task 2: Live GLSL Shader Mesh + Unified SVG Vector Icons + `FrameAnimation` & Reverse-Safe Kinematics in `Main.qml`

**Files:**
- Create: `shaders/ambient_mesh.frag`
- Create: `AppIcon.qml`
- Create: `FrostedSurface.qml`
- Modify: `Main.qml`

**Implementation Steps:**
1. **`shaders/ambient_mesh.frag`:**
   - Qt 6 RHI Vulkan-style GLSL 440 fragment shader (`layout(location = 0) in vec2 qt_TexCoord0; layout(location = 0) out vec4 fragColor; layout(std140, binding = 0) uniform buf { mat4 qt_Matrix; float qt_Opacity; vec4 colorPrimary; vec4 colorSecondary; vec4 colorAccent; float uTime; float uEnergy; float uPlaying; };`) drawing slow breathing fluid organic color clouds derived from album art colors, mild subtle noise dither preventing banding, and dark vignette framing.
2. **`AppIcon.qml`:**
   - Vector-sharp `Shape` (`QtQuick.Shapes`, `preferredRendererType: Shape.CurveRenderer` or multisampled smooth `ShapePath`) mapping icon keys (`play`, `pause`, `next`, `prev`, `shuffle`, `repeat`, `repeatOne`, `vinyl`, `cover`, `hud`, `lyrics`, `eq`, `queue`, `search`, `popout`, `close`, `volumeHigh`, `volumeLow`, `volumeMute`, `microcam`, `fx`, `folder`, `heart`, `heartFilled`, `pin`) onto normalized `24x24` viewbox vector paths scaled to `size`. Zero bitmap blur, zero unicode fallback issues!
3. **`FrostedSurface.qml`:**
   - Reusable translucent surface component hosting an internal dark-tinted acrylic base + subtle inner specular border + optional `MultiEffect` Gaussian backdrop blur sourced from `backdropSource` + `backdropRect`.
4. **`Main.qml` (Shader + Zero-Jank + Style 1 Progressive Disclosure):**
   - Replace static gradient circles in `omniCockpitBackground` with GLSL `ShaderEffect { fragmentShader: "qrc:/shaders/ambient_mesh.frag.qsb"; ... }` smoothly interpolating `colorPrimary` / `colorSecondary` / `colorAccent` via `Behavior on ... { ColorAnimation { duration: 900 } }`.
   - Replace `vinylTimer` + Pause `syncVinylToPosition()` snaps with vsync-locked `FrameAnimation`:
     - Continuously integrate `vinylRotation = (vinylRotation + frameTime * activeRpm * 6.0) % 360.0` (supporting negative backspin cleanly too).
     - Smooth critically damped or fast spring interpolation on `armElevation` (`0.0` seated -> `1.0` lifted) toward `targetArmElevation = isPlaying ? 0.0 : 1.0` (continuous, zero `PauseAnimation`, reversing mid-flight seamlessly if toggled rapidly!).
     - Zero `500ms+` hard-mute blocking during `armElevation > 0.15` — start playback smoothly immediately on Play press (`armElevation` drops continuously onto spinning vinyl).
   - **Unified Tonearm Assembly:**
     - Compute `targetArmAngle` cleanly between rest (`78.0°` when stopped/at start paused) and playing groove (`90.0° + 28.0 * smoothArmProgress`) using smooth spring/exponential damping inside `FrameAnimation` (NO `Behavior on rotation` fighting frame updates).
     - Lock pivot, arm wand, counterweight, headshell, cartridge, and ruby stylus tip into a unified elevation geometry (zero 4px Y disconnection) + layered soft drop shadow underneath responding smoothly to `armElevation`.
   - **Style 1 Dual Hero & Studio HUD & Compact `540x270`:**
     - Add `heroMode` (`"vinyl"` vs `"cover"`) 1-click pill toggle. In `"cover"` mode, display razor-sharp Hero Album Artwork (`radius: 16`) with soft drop shadow, glass edge highlight, and subtle partially peeking vinyl edge disc.
     - Collapse `CREST / HDRM / RMS / STROBE`, `33/45 RPM`, `Direct/Belt/Mag-Lev`, `Pitch`, `ReplayGain`, `Crossfade`, `Repair` strip behind `hudExpanded` (`Studio HUD` toggle) using `Cascadia Mono` fixed tabular metrics.
     - Replace 64-ray stroboscope (`128` items + `~192` `Behavior`s) with a clean single lightweight static rim dot ring / lightweight Canvas strobe indicator.
     - Dedicate clean responsive `isCompactLayout = width <= 620 || height <= 340` branch hiding peripheral chrome cleanly at `540x270`.

**Verification:** Build cleanly, launch offscreen test capturing Main (`1280x800`), Cover Mode, Studio HUD open, Compact (`540x270`), inspect screenshots & confirm zero `QML_ERROR`.

---

### Task 3: Unified Single-Window Panels (`PlaylistPanel` + `EqualizerPanel`) & Upgraded Visualizers + `MiniDockWindow` / `CommandPalette`

**Files:**
- Create: `PlaylistPanel.qml`
- Create: `EqualizerPanel.qml`
- Modify: `PlaylistView.qml` (thin Window wrapper around `PlaylistPanel`)
- Modify: `EqualizerView.qml` (thin Window wrapper around `EqualizerPanel`)
- Modify: `Main.qml` (integrate Slide-Over Right Drawer & Frosted Equalizer Sheet + Pop-out actions + CLI tab sync)
- Modify: `ProgressBar.qml`
- Modify: `SpectrumVisualizer.qml`
- Modify: `VuMeterVisualizer.qml`
- Modify: `StylusMicroCamView.qml`
- Modify: `CommandPalette.qml`
- Modify: `MiniDockWindow.qml`

**Implementation Steps:**
1. **Single-Window Workspace + Pop-out (`PlaylistPanel` & `EqualizerPanel`):**
   - Factor all UI inside `PlaylistView.qml` & `EqualizerView.qml` into `PlaylistPanel.qml` and `EqualizerPanel.qml` using clean `AppIcon` vectors instead of raw emoji badges.
   - Integrate both inside `Main.qml`:
     - **Right Slide-Over Playlist Drawer:** Smooth slide-in (`x` / `opacity`) on the right side with `FrostedSurface`, dim scrim, Pop-out button (`-> PlaylistView.showPoppedOut()`), Close button.
     - **Frosted Equalizer Studio Sheet:** Centered modal/frosted sheet with `FrostedSurface`, tab switcher (`EQ & Curves`, `32-Band FFT`, `Dual VU`, `Ambient & Path`), Pop-out button (`-> EqualizerView.showPoppedOut()`), Close button.
   - Ensure `--playlist-tab N` and `--eq-tab N` open the single-window drawer/sheet on tab `N` cleanly by default.
2. **Upgraded Visualizers:**
   - `ProgressBar.qml`: Replace `96`-bar 60fps `Behavior` objects with crisp lightweight waveform rendering + GPU-clipped continuous smooth sub-pixel fill + hover ghost scrub tooltip (`Cascadia Mono` time readout).
   - `SpectrumVisualizer.qml`: Apply logarithmic bass headroom damping curve on low bins (`< 120 Hz`) so bass pulses expressively instead of slamming against ceiling; rounded smooth pills + crisp falling peak caps.
   - `VuMeterVisualizer.qml`: Analog champagne face + warm rim vignette + high-contrast arc ticks + damped dual needles (`vuLeft` / `vuRight`) + needle drop shadow + top glass reflection overlay.
   - `StylusMicroCamView.qml`: Feed real normalized ring-buffer PCM samples via `dspEngine.readRecentWaveformSamples(64)` when active + playing/coasting; settle smoothly when paused and stop redraw timer (`running: active && visible && (playing || Math.abs(currentRpm) > 0.1)`) so paused idle CPU cost is 0%.
3. **`CommandPalette.qml` & `MiniDockWindow.qml`:**
   - Enhance `CommandPalette.qml` with `FrostedSurface` backing, `AppIcon` search/shortcut icons, subtle glow focus border.
   - Enhance `MiniDockWindow.qml` with `AppIcon` transport controls, `Segoe UI` crisp typography, glass border depth, and a crisp bottom 2px smooth progress hairline.

**Verification:** Build cleanly, capture screenshots of Playlist Drawer (`1280x800`), Equalizer Sheet tabs 0/1/2/3, Micro-Cam active, Command Palette, Mini Dock; verify zero `QML_ERROR`.

---

### Task 4: Immersive Full-Window `LiveLyricsStage.qml` + `SongInfoDialog.qml` Font Fix + Full End-to-End Verification

**Files:**
- Modify: `LiveLyricsStage.qml`
- Modify: `SongInfoDialog.qml`
- Modify: `Main.qml` (ensure Split vs Full-Window lyrics toggle integrates cleanly)

**Implementation Steps:**
1. **`LiveLyricsStage.qml` & `SongInfoDialog.qml` Font Cleanliness:**
   - Replace broken CSS font strings (`"Segoe UI, -apple-system, Roboto, sans-serif"`) with valid QML `font.family: "Segoe UI"`.
2. **Apple Music–Class Immersive Lyrics (`LiveLyricsStage.qml`):**
   - Clean backdrop fusing GLSL shader / blurred album art (`MultiEffect`) behind high-contrast lyrics column.
   - Top bar: Mini rounded album thumbnail, Title/Artist in crisp hierarchy, Split / Full-Window mode toggle (`AppIcon`), Close button.
   - Remove boxy rectangular borders around inactive/active lyric lines; highlight active lyric phrase with subtle luminous glow (`MultiEffect` / soft glow text halo) + clean scale/opacity transition + optional `MultiEffect` optical distance blur on far non-active lines (`distance >= 2`), plus spring-smoothed scrolling tracking `musicLoader.precisePositionMs`.
   - Zero `Behavior` storms across hundreds of lines; compute optical distance smoothly only for visible/nearby delegates.
3. **Final End-to-End Verification:**
   - Full CMake build (`BUILD_EXIT=0`).
   - Run `appASSIGMENT_MusicPlayer.exe --run-dsp-tests` -> verify 100% PASS.
   - Run `appASSIGMENT_MusicPlayer.exe --run-analog-tests` -> verify 100% PASS (including new `TC-PHYS-02` and `TC-PCM-01`).
   - Capture final verification suite screenshots to artifact directory covering all modes:
     - `v2_main_vinyl_1280x800.png`
     - `v2_main_cover_1280x800.png`
     - `v2_main_hud_1280x800.png`
     - `v2_compact_540x270.png`
     - `v2_playlist_drawer_1280x800.png`
     - `v2_eq_sheet_tab0_1280x800.png`
     - `v2_eq_sheet_tab1_fft_1280x800.png`
     - `v2_eq_sheet_tab2_vu_1280x800.png`
     - `v2_eq_sheet_tab3_ambient_1280x800.png`
     - `v2_lyrics_full_1280x800.png`
     - `v2_palette_1280x800.png`
     - `v2_microcam_1280x800.png`
     - `v2_minidock.png`
   - Visually inspect all screenshots via `read_file`, fix any alignment/clipping/contrast blemishes discovered, re-build and re-test if any edits occur, and remove any temporary root log/PNG files.
