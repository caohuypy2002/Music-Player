# Visual Ultra Update — Flagship Polish & Zero-Jank Architecture Design Spec

**Date:** 2026-11-15  
**Target Project:** `ASSIGMENT_MusicPlayer` (`c:\Users\Asus\Downloads\CRANES\FPTPROJECT\MusicPlayer`)  
**Target Stack:** Qt 6.9.3 (`QtQuick`, `QtQuick.Effects`, `Qt6::ShaderTools`, C++20 `AudioDspEngine` / `MusicLoader`)  
**Status:** User-approved (`OK theo đề xuất`)

---

## 1. Goals & Visual Benchmarks

Elevate `ASSIGMENT_MusicPlayer` from a prototype Hi-Fi vinyl utility to flagship visual quality comparable to Apple Music / Spotify Desktop, while **preserving and sharpening its unique Hi-Fi Vinyl Cockpit identity**:

1. **Zero-Jank Mechanics & Physical Believability:** Eliminate Play/Pause platter snap, frozen motor RPM on Pause, ~500ms silent playback during needle drop, fighting `Behavior on rotation` animations, detached headshell elevation gap, synchronous UI-thread Registry writes during Pause, and 60fps binding storms.
2. **Unified Flagship Workspace (Method A):** Replace disjointed pop-up windows for routine listening flows with an integrated single-window workspace (Right Slide-Over Playlist/Queue Drawer + Frosted Equalizer/Studio Sheet), while preserving an explicit **Pop-out** toggle and full CLI backward compatibility (`--playlist-tab`, `--eq-tab`, etc.).
3. **Dual Hero Stage with Progressive Disclosure (Style 1):** Keep the **Vinyl Turntable + Tonearm** as the default hero centerpiece with a clean 1-click switch to **Sharp Hero Album Cover**, collapse advanced `CREST / HDRM / RMS / STROBE` telemetry & 6-button utility strip into an expandable `Studio HUD`, provide a true **Full-Window Immersive Lyrics** view, and adapt cleanly into a distraction-free **Compact Mini Mode** (`<= 620x340`, e.g., `540x270`).
4. **Live GPU Shader Mesh, Real Frosted Glass, Crisp Typography & Vector Iconography:** Real-time GLSL album-reactive mesh background (`Qt6::ShaderTools` + `ShaderEffect`), `QtQuick.Effects.MultiEffect` frosted glass blur & lyrics DOF blur, unified `Segoe UI` / `Cascadia Mono` font setup (fixing offscreen serif fallback and broken CSS font strings), and cohesive vector SVGs replacing stray Unicode emojis.

---

## 2. Architecture Decisions

### 2.1 Workspace Architecture — Unified Single-Window Flagship + Pop-Out Option (Method A)

| Component | Default Single-Window Mode | Optional Pop-Out Mode | CLI Compatibility |
|---|---|---|---|
| **Playlist & Up Next Queue** | Extracted reusable `PlaylistPanel.qml` hosted inside a Right Slide-Over Drawer in `Main.qml` (`width: Math.min(400, parent.width * 0.42)`) with `MultiEffect` glass backing and scrim | `PlaylistView.qml` wraps `PlaylistPanel.qml` inside a native `Window` when popped out | `--playlist-tab <N>` opens the drawer on tab `N` (or activates pop-out window) cleanly |
| **Cockpit Studio DSP (EQ / FFT / VU / Ambient & Path)** | Extracted reusable `EqualizerPanel.qml` hosted inside a centered Frosted Overlay Sheet in `Main.qml` (`width: Math.min(760, parent.width - 64)`) | `EqualizerView.qml` wraps `EqualizerPanel.qml` inside a native `Window` when popped out | `--eq-tab <N>` opens the frosted sheet on tab `N` cleanly |
| **Lyrics Stage** | Integrated overlay / split-panel (`LiveLyricsStage.qml`) with header toggle between **Split** and **Full-Window Immersive** | N/A | `--lyrics` opens `LiveLyricsStage` immediately |
| **Command Palette & Mini Dock** | `CommandPalette.qml` gains backdrop blur & refined focus rings; `MiniDockWindow.qml` gains frosted card surface + bottom hairline progress | Floating always-on-top mini dock retained | `--cmd-palette`, `--mini-dock` preserved |

### 2.2 Stage Focus — Dual Hero Deck + Progressive Disclosure (Style 1)

- **Showcase Default (`1280x800`):**
  - Calm top header bar with app badge (SVG), track source pill, View mode pills (`Vinyl` / `Cover`, `HUD`, `Lyrics`, `EQ`, `Queue`, `Palette`).
  - **Left/Center Stage (`~55%` width in Showcase):**
    - `heroMode === "vinyl"`: Matte anodized aluminum plinth, machined bevel platter, high-DPI vinyl record with micro-specular groove shimmer, **1-layer clean radial rim ticks** (replacing 64×2 heavy DOM rectangles), center label with crisp artwork, unified continuous tonearm assembly, and optional collapsible **Micro-Cam PiP** when needle is lowered.
    - `heroMode === "cover"`: Sharp square Hero Album Cover (`radius: 16`) with soft multi-stop drop shadow, top-edge glass bevel reflection, and a subtle partially peeking vinyl sleeve disc on the right edge (`+18px` peek, subtly rotating only while playing).
  - **Right Column (`~45%` width in Showcase) / Split Lyrics:**
    - Track title, artist/album metadata, technical format pill (`FLAC / 24-bit / 96 kHz` or sample rate / bitrate in tabular mono), interactive smooth Progress Bar, primary transport controls (`Shuffle`, `Prev`, crisp `Play/Pause` tactile morph button, `Next`, `Loop`), volume capsule + output mode pill.
    - Inline compact synchronized lyrics preview card (tappable to expand to **Full-Window Immersive Lyrics**).
- **Studio HUD Drawer (`hudExpanded` toggle, collapsed by default):**
  - Cleanly houses `CREST / HDRM / RMS / RPM / STROBE` telemetry strip (strictly `Cascadia Mono` tabular numbers), motor torque selector (`Direct` / `Belt` / `Mag-Lev`), 33/45 RPM switch, pitch slider, and secondary utilities (ReplayGain, Crossfade, Micro-Cam, Audio Repair, Mini Dock).
- **Compact Mini Mode (`isCompactLayout = width <= 620 || height <= 340`):**
  - Verified at `540x270`: Hides plinth ornamentation, radial strobe rays, Studio HUD, and inline lyrics preview; renders a focused horizontal card with square cover/mini spinning disc on left, sharp title/artist + Play/Pause/Prev/Next + smooth full-width progress bar on right.

---

## 3. Detailed Pillar Specifications

### 3.1 Pillar 1 — Zero-Jank Mechanics, Tonearm Physics & Audio Sync

1. **Pausing & Motor Coast-Down (`audiodspengine.h/.cpp`):**
   - Remove the early return at `processDspFrame()` line `467` that skipped motor physics while paused.
   - Instead: when `!isPlaying`, run `decayVisualizerLevels()` (smoothly decaying spectrum/VU/RMS to `0`) while **continuing** `updateMotorDynamics(isPlaying)` so `m_motorSpeedRatio` & `m_currentRpm` smoothly coast down according to `motorMode` inertia (`Direct` fast brake, `Belt` smooth coast, `Mag-Lev` long flywheel coast) and spin smoothly back up on Play.
   - Stop calling `flushMasterDspSink()` inside the 16ms `resetLevels()` timer loop; flush only on explicit state transitions (`pauseMusic()`, `seek`, track change) guarded against redundant flushes.
   - Maintain 100% compatibility with `runHyperAnalogDiagnostics()` (`--run-analog-tests`) by keeping exact motor parameter APIs intact and adding explicit diagnostics for pause deceleration.

2. **Reversible Non-Blocking Cueing & Instant Audio Micro-Ramp (`musicloader.h/.cpp`, `Main.qml`):**
   - Remove `armElevation > 0.15` hard mute in `Main.qml` / `MusicLoader` that caused ~500ms silent playback after `playMusic()`.
   - When pressing Play: start playback immediately (or with an ultra-brief <= `45ms` linear micro-fade-in inside WASAPI/sink gain so there are zero pops/clicks) while the tonearm fluidly lowers from its **current** elevation (avoiding jump to `1.0` if Play is pressed mid-lift).
   - Remove `PauseAnimation { duration: 220 }` + hardcoded `from: 1.0` in `needleDropSequence` / `needleLiftSequence`. Use a single frame-driven critically damped spring / velocity-continuous interpolator `armElevation` (`0.0` seated in groove -> `1.0` lifted in cueing height) driven by `FrameAnimation`.
   - Defer/debounce `saveSessionState()` in `musicloader.cpp` using a `QTimer` (`400ms` single-shot) on Pause/volume/seek changes, plus synchronous flush on app destruction (`~MusicLoader`), removing Registry I/O stalls from the Pause click frame.

3. **Frame-Locked Turntable & Unified Tonearm Geometry (`Main.qml`):**
   - Replace `Timer { interval: 16 }` + `syncVinylToPosition` on Pause (`onPlayStateChanged` & `onPositionChanged` when `!playing`) with `FrameAnimation` integrating delta-angle strictly from `frameTime * currentRpm * 6.0` (deg/sec = `rpm / 60 * 360 = rpm * 6`). Only snap `vinylRotation` on explicit user seek (`Math.abs(deltaPos) > 600 || deltaPos < -50`) when **not** simply pausing!
   - Remove `Behavior on rotation` from `tonearmArmWand` (which restarted 60x/sec when bound to `smoothArmProgress`). Compute `tonearmAngle` directly every frame from smoothed track progress + unified park interpolation (`~76°` rest cradle when stopped/at 0ms & paused, `90° -> 118°` across track duration).
   - Lock wand shaft, counterweight, gimbal collar, headshell, cartridge, and stylus needle inside one shared transform hierarchy where **lift elevation** scales/translates uniformly along the Z-lift axis (`y` lift offset = `0` for pivot base, interpolated smoothly along the arm length so headshell aligns 100% flush with the wand tube end at all elevations with **zero 4px disconnection**), paired with a dynamic soft drop shadow widening & offsetting as `armElevation` increases.

4. **Eliminate 60fps Binding & Allocation Storms:**
   - Replace the 64-ray stroboscope (`128` items + `~192` restarting `Behavior`s) with a lightweight single-Layer `Canvas` or GPU ring / throttled static ticks.
   - Replace the 32 JS-trig `photonParticles` repeater bindings with an optional subtle GPU shader glow or lightweight low-allocation particle loop.
   - Replace `96`-bar `Behavior` storm in `ProgressBar.qml` with a clean dual-layer static+active waveform/rail using clip + smooth sub-pixel fill width.
   - Lock telemetry numbers (`RPM`, `CREST`, `HDRM`, `RMS`, `00:00`) to `Cascadia Mono` (`font.family: "Cascadia Mono"`) so counters never horizontally jitter.

5. **Real Ring-Buffer PCM for Micro-Cam (`audiodspengine.h/.cpp`, `StylusMicroCamView.qml`):**
   - Expose `QVariantList readRecentWaveformSamples(int count = 128)` (or `Q_INVOKABLE`) reading recent left/right mono-summed normalized samples safely from `m_ringBuffer` behind `m_writeHead`.
   - `StylusMicroCamView.qml` renders real audio groove vibration displacement when playing/coasting, smoothly settles to a resting microscopic groove geometry when paused, and stops `requestPaint()` / 60fps timers whenever hidden or completely idle.

### 3.2 Pillar 2 — Live GPU GLSL Shader Mesh & `QtQuick.Effects` Frosted Glass

- **Shader Pipeline (`CMakeLists.txt`, `shaders/ambient_mesh.frag`):**
  - Add `ShaderTools` to `find_package(Qt6 REQUIRED COMPONENTS ... ShaderTools)` and link `Qt6::ShaderTools` if required; compile `shaders/ambient_mesh.frag` via `qt_add_shaders(appASSIGMENT_MusicPlayer "ambient_shaders" PREFIX "/shaders" FILES shaders/ambient_mesh.frag)`.
  - Fragment shader blends 4 organic radial metaball/simplex-warped lobes using smoothly interpolated album palette uniforms (`colorPrimary`, `colorSecondary`, `colorAccent`, `uTime`, `uEnergy`, `uPlaying`), subtle film grain dithering (preventing 8-bit dark banding), and dark obsidian base vignetting for high WCAG contrast.
- **Real Backdrop Blur (`MultiEffect`):**
  - Host underlying `ShaderEffect` / stage layer as blur `source` for reusable `FrostedSurface` helper component (`MultiEffect { blurEnabled: true; blur: 0.72; blurMax: 48; saturation: 0.15 }`) powering the Right Playlist Drawer, Frosted Equalizer Sheet, Command Palette, Header Nav Pill, and Mini Dock.
  - Note on offscreen / software RHI safety: `QtQuick.Effects.MultiEffect` and `qt_add_shaders` compiled to SPIR-V/HLSL/GLSL via `qsb` run cleanly on both D3D11/D3D12 hardware and offscreen Qt Quick RHI fallback.

### 3.3 Pillar 3 — Crisp Typography & Unified Vector Iconography

- **`main.cpp`:** Before loading QML, configure `QFont defaultFont; defaultFont.setFamilies({"Segoe UI", "Bahnschrift", "Microsoft Sans Serif", "sans-serif"}); defaultFont.setHintingPreference(QFont::PreferNoHinting); app.setFont(defaultFont);` so both desktop Win32 and `--offscreen` screenshot rendering use razor-sharp clean UI sans typography instead of falling back to serif display fonts.
- **Fix Invalid QML CSS Font Lists:** Replace `"Segoe UI, -apple-system, Roboto, sans-serif"` in `LiveLyricsStage.qml` and `SongInfoDialog.qml` with `"Segoe UI"`.
- **Cohesive Vector SVG Icon System:** Create crisp SVG icons under `icons/` (registered in `Resource.qrc` & `CMakeLists.txt` if needed) or clean vector helper `AppIcon.qml` covering: Play, Pause, Next, Prev, Shuffle, Repeat, Vinyl, Album Cover, HUD/Sliders, Lyrics, Equalizer/DSP, Queue/Playlist, Command Search, Pop-out, Close, Pin, Volume High/Low/Mute, Micro-Cam, Sparkle/FX — replacing scattered raw emoji glyphs in primary UI chrome.

### 3.4 Pillar 4 — Smarter Visualizers & Immersive Full-Window Lyrics

- **Sub-pixel Smooth `ProgressBar.qml`:** Smooth GPU-clipped filled groove + static pre-rendered waveform bars (drawn once per track / resize via Canvas or lightweight Repeater without per-bar 60fps `Behavior`), crisp glowing playhead dot scaling smoothly on hover, and floating timestamp tooltip pill.
- **Calibrated `SpectrumVisualizer.qml`:** Apply gentle logarithmic dB roll-off on sub-bass (`<120 Hz`) + headroom scaling so kick drums pulse dynamically without flattening all low bars at 100% ceiling; crisp rounded pill bars with falling peak hold markers.
- **Refined `VuMeterVisualizer.qml`:** Warm analog champagne backlight vignette, arc scale ticks rendered cleanly with high contrast, needle cast shadow offset + smooth physics damping (`vuLeft`/`vuRight`), subtle glass specular sheen overlay.
- **Immersive `LiveLyricsStage.qml`:**
  - Can run either **Docked/Split** beside artwork or **Full-Window Immersive** filling the workspace over the live blurred album art & GLSL shader mesh.
  - Apple Music–style distance fade & optical blur on distant lines (`MultiEffect` / layered opacity + subtle scale spring) without hard rectangular box borders around every line; glowing active line with smooth karaoke/phrase sweep & spring-damped `contentY` tracking.
  - Top bar includes mini album thumbnail, track/artist header, and Split / Full-Window / Close buttons.

---

## 4. Verification Criteria

1. **Clean Build:** `cmake` configure (re-configuring cleanly for `Qt6::ShaderTools` & new QML/shader assets) + `cmake --build ...` succeeds with exit code `0`.
2. **Existing + New Automated C++ & QML Diagnostics (100% Pass):**
   - `--run-dsp-tests` (`TC-ENG-01..09`, `TC-DSP-01..08`) all PASS.
   - `--run-analog-tests` (`TC-PHYS-01A/B/C`, `TC-AUDIO-01/02`, `TC-PERF-01`) all PASS, plus **new C++ unit assertions**:
     - Paused motor inertia coast-down (`m_currentRpm` smoothly decays >0 -> toward 0 across simulated ticks instead of freezing or snapping).
     - Live `readRecentWaveformSamples(64)` returns non-empty valid bounded floats `[-1.0, 1.0]` reflecting written ring-buffer PCM data.
     - Debounced session state persistence doesn't stall Pause path.
   - **Zero `QML_ERROR:` warnings** across offscreen QML startup & UI state probes.
3. **Visual Multi-State Screenshot Audit (all saved to artifacts & inspected via `read_file`):**
   - Main Vinyl Showcase (`1280x800`) — clean typography, unified tonearm flush at rest/groove, calm spacing, GLSL mesh glow.
   - Hero Album Cover mode (`1280x800`) — sharp cover + subtle sleeve peek.
   - Studio HUD expanded (`1280x800`) — tabular `Cascadia Mono` telemetry strip + utility dock visible cleanly.
   - Compact Mini Mode (`540x270`) — balanced layout without strobe/clutter overflow.
   - Right Playlist Slide-Over Drawer (`1280x800`) + frosted backdrop blur.
   - Frosted Equalizer Studio Sheet tabs (`0: EQ & Curves`, `1: 32-Band FFT`, `2: Dual VU`, `3: Ambient & Path`).
   - Full-Window Immersive Lyrics (`1280x800`) — crisp `Segoe UI` typography, glow active line, optical blur on far lines, no boxy borders.
   - Command Palette (`1280x800`) & Mini Dock (`--mini-dock`) & Micro-Cam active (`--micro-cam`).
