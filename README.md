<div align="center">

<img src="Icon/vinyl.png" width="96" height="96" alt="AURALIS Logo" />

# AURALIS

**Hyper-Analog Hi-Fi Turntable & 32-Bit Float Audio Studio for Desktop**

[![Qt](https://img.shields.io/badge/Qt-6.10-41CD52?style=for-the-badge&logo=qt&logoColor=white)](https://www.qt.io/)
[![C++17](https://img.shields.io/badge/C%2B%2B-17-00599C?style=for-the-badge&logo=cplusplus&logoColor=white)](https://isocpp.org/)
[![QML & GLSL](https://img.shields.io/badge/QML_%26_GLSL-SceneGraph-38BDF8?style=for-the-badge)](#architecture)
[![DSP Engine](https://img.shields.io/badge/DSP-32--Bit_Float-F59E0B?style=for-the-badge)](#core-capabilities)
[![Platform](https://img.shields.io/badge/Platform-Windows-0078D6?style=for-the-badge&logo=windows&logoColor=white)](#quick-start--build)
[![License: MIT](https://img.shields.io/badge/License-MIT-22C55E?style=for-the-badge)](LICENSE)

[Overview](#why-auralis) ·
[Visual Showcase](#visual-showcase) ·
[Architecture](#architecture) ·
[Capabilities](#core-capabilities) ·
[Shortcuts](#keyboard-shortcuts) ·
[Quick Start](#quick-start--build) ·
[Diagnostics](#automated-verification--cli-tools) ·
[Roadmap](#roadmap--v20-auralis-atelier)

<br/>

<img src="docs/screenshots/hero-dark-turntable.png" alt="AURALIS Cockpit Dark Turntable View" width="100%" />

</div>

---

## Why AURALIS?

Most desktop music players force a choice between sterile streaming wrappers and utilitarian spreadsheet UIs. **AURALIS** pairs tactile analog hardware craftsmanship with studio-grade C++17 audio engineering inside a GPU-accelerated Qt 6.10 cockpit:

- **Tactile Analog Hardware Physics:** Switch effortlessly between **Direct Drive**, **Elastic Belt Drive**, and **Mag-Lev Frictionless** turntables (with Quartz strobe ring, stylus cueing, micro-cam oscilloscope, and vinyl scratching), **C-90 Cassette**, **10.5" Open-Reel Tape**, and **3D Gatefold Cover** stages.
- **Uncompromised Signal Path (Bit-Exact Direct ↔ 32-Bit Float Studio DSP):** Play pure audio untouched (`BIT-EXACT DIRECT`) with a 1-click badge reset, or route through an isolated real-time `DspAudioWorker` WASAPI bus featuring pre-DSP ReplayGain headroom protection, 1954 RIAA phono EQ, 12AX7 triode tube warmth, Jiles-Atherton magnetic tape hysteresis, and EBU R128 loudness normalization.
- **Intelligent Playback & GPU Instrumentation:** Hardware-accelerated `QSGGeometryNode` Oscilloscope & Goniometer (`FREEZE`, `1x/2x/4x`, 72-bin Peak-Hold, live True Peak dB & Momentary LUFS), GLSL shader backdrops (`living_backdrop.frag`, `ferrofluid_stage.frag`), **4-Pillar Smart AutoMix** with WSOLA Keylock + Camelot Wheel harmonic flow, and 100 Hz word-synced Enhanced LRC karaoke.

---

## Visual Showcase

<table>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/braun-daylight-hud.png" alt="Braun Daylight Theme and Live Telemetry HUD" />
      <p align="center"><em><b>Braun Daylight Theme &amp; Live Telemetry HUD</b> — Warm anodized light mode (1-click <code>Shift+D</code> toggle) with real-time Platter RPM, Crest Factor, Headroom, RMS, and Camelot key/BPM badge.</em></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/studio-scope-gpu.png" alt="C++ GPU Phosphor Scope and Goniometer" />
      <p align="center"><em><b>C++ GPU Phosphor Scope (<code>GpuScopeItem</code>)</b> — Dual-channel Oscilloscope &amp; Goniometer with <code>FREEZE</code> hold, <code>1x / 2x / 4x</code> timebase, 72-bin polar <code>PEAK</code> envelope, Correlation meter, True Peak (dB), and Momentary LUFS.</em></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/playlist-quick-filters.png" alt="Smart Playlist with Quick Filter Chips" />
      <p align="center"><em><b>Smart Playlist &amp; Quick Filter Chips</b> — Instant filtering across <code>Tất cả</code>, <code>Yêu thích</code>, <code>Karaoke AI</code>, and <code>Sôi động &gt;115</code> with live Camelot harmonic codes, BPM badges, and album art cache.</em></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/gallery-coverflow-3d.png" alt="Interactive 3D Cover Flow Gallery" />
      <p align="center"><em><b>3D Cover Flow &amp; Album Art Wall</b> — Interactive 3D album carousel with mood filtering (<code>Sôi động</code>, <code>Chill đêm</code>, <code>Yêu thích</code>) and dynamic rotating artwork backdrop.</em></p>
    </td>
  </tr>
  <tr>
    <td colspan="2" align="center">
      <img src="docs/screenshots/cinema-ferrofluid-3d.png" alt="Fullscreen Cinema Party Stage with 3D GLSL Ferrofluid" width="78%" />
      <p align="center"><em><b>Fullscreen Cinema Party Stage (3D GLSL Ferrofluid)</b> — Audio-reactive magnetic fluid shader paired with word-synced karaoke lyrics, ambient mood toggles, and instant Lyric Poster export.</em></p>
    </td>
  </tr>
</table>

---

## Architecture

```mermaid
flowchart LR
    UI["QML Cockpit UI (Main.qml / HeroDeckStage / Panels)"] --> ML["MusicLoader (Dual-Deck / MIR AutoMix / ELRC)"]
    ML -->|Direct Bypass| QAO["QAudioOutput (Bit-Exact Direct)"]
    ML -->|DSP Routed + Pre-DSP ReplayGain| DSP["AudioDspEngine (DspAudioWorker 32-bit Float WASAPI)"]
    DSP -->|Lock-Free PCM Ring Buffer| SCOPE["GpuScopeItem (QSGGeometryNode 60fps)"]
    ML -->|Artwork & Audio Envelopes| SHADER["GLSL Shaders (living_backdrop / ambient_mesh / ferrofluid)"]
    CLI["Offline Mastering CLI (Demucs + MMS_FA)"] -->|ELRC, MIR JSON, AI Stems| ML
```

---

## Core Capabilities

### Audio Purity & 32-Bit Studio DSP (`AudioDspEngine`)
- **Bit-Exact Direct & 1-Click Signal Reset:** Clicking the console source badge (`DSP STUDIO 32-BIT` / `BIT-EXACT DIRECT`) or triggering `applyVibeScene(3)` resets all DSP, tube, EQ, and tape effects back to pure Bit-Exact playback.
- **Pre-DSP ReplayGain Headroom & Anti-Click WASAPI Guard:** ReplayGain linear scaling (`setInputReplayGain`) is applied upstream of DSP stages to protect hot-mastered tracks from internal clipping, paired with a `750 ms` WASAPI sink buffer, `150 ms` prefill, and `256`-sample fade-in ramps across Float, Int32, and Int16 output paths.
- **5-Band Biquad EQ & Sound Lab:** Precision peaking IIR filters (`60 Hz`, `230 Hz`, `910 Hz`, `3.6 kHz`, `14 kHz`, `-12 dB` to `+12 dB`) plus `Slowed + Reverb`, `Nightcore`, `Lo-Fi Radio`, and `Car Bass` acoustic modes.
- **Hyper-Analog Stage:** **1954 RIAA** phono pre-amp curve, **4-Mode Cartridge Selector** (`AUTO`, `WARM 2M Red`, `WIDE MC Shibata`, `CLUB Concorde DJ`), **12AX7 Triode** tube harmonic saturation, and **Jiles-Atherton Tape Hysteresis** (`Type I / II / IV` formulations, `15 IPS / C-90` head-bump, Wow/Flutter, Azimuth drift, Dynamic Dolby B).
- **Dual-Engine Karaoke & Ambient Soundscapes:** Combines pre-computed **Demucs** AI vocal-removal stems with a **Zero-Phase LR4** center-channel cancellation fallback, alongside procedural **Rain**, **Cafe**, **Fireplace**, and **Vinyl Crackle** ambiance and **-14 LUFS EBU R128** loudness normalization.

### 4-Pillar Smart AutoMix & MIR Intelligence (`MusicLoader`)
- **Harmonic MIR Catalog (`Music/automix_metadata.json`):** Stores analyzed BPM, musical key, **Camelot Wheel** index, beat offset, intro/outro cues, and last vocal boundary per track.
- **Dual-Deck Crossfade & Bass-Swap:** True 32-bit dual-deck PCM mixing with symmetric 2-way DJ Bass-Swap crossover, Stereo **WSOLA** pitch keylock, and Camelot Harmonic Flow playlist optimization.
- **Navigation & Discovery:** Interactive **Smart Song Map** with Chorus Jump (`J`), **4 persistent Hot Cues** (`1–4` / `Shift+1–4`), **A-B Loop**, and the **Sonic Galaxy** constellation map (`X`) with **Sonic Twins** recommendations.

### GPU Instruments & Visual Craft
- **C++ SceneGraph Oscilloscope (`GpuScopeItem`):** Dual-channel L/R Oscilloscope and polar Goniometer rendered via `QSGGeometryNode` with `FREEZE` hold, `1x / 2x / 4x` timebase zoom, 72-bin polar `PEAK` envelope hold, and live **Correlation**, **True Peak (dB)**, and **Momentary LUFS** telemetry.
- **GLSL Shader Stages:** Compiled Qt 6 shader pipeline (`shaders/living_backdrop.frag`, `shaders/ambient_mesh.frag`, `shaders/ferrofluid_stage.frag`) powering rotating blurred album-cover backdrops, frosted glass surfaces, and 3D audio-reactive ferrofluid visuals.
- **Multi-Surface Desktop Experience:** **6 Studio Themes** with instant Day/Night toggle (`Shift+D`), **100 Hz Enhanced LRC** word-synced karaoke (full Unicode & Vietnamese diacritic support), Always-on-Top **Floating Desktop Lyrics** (`G`), **Mini Dock** (`D`), **Command Palette** (`Ctrl+K`), **Quick Tour** (`?`), and **Win32 System Tray + Global Media Hotkeys**.

---

## Keyboard Shortcuts

| Shortcut | Action | Shortcut | Action |
| :--- | :--- | :--- | :--- |
| `Space` | Play / Pause | `E` | Toggle Studio DSP Suite |
| `Left` / `Right` | Previous / Next Track | `H` | Toggle Telemetry HUD |
| `Up` / `Down` | Volume ±5% | `P` | Toggle Playlist Drawer |
| `M` | Mute / Unmute | `D` | Toggle Floating Mini Dock |
| `S` / `R` | Toggle Shuffle / Cycle Repeat | `Shift + D` | Instant Day / Night Theme Toggle |
| `F` | Toggle Favorite | `G` | Toggle Floating Desktop Lyrics |
| `T` | Cycle Hero Deck Stage | `B` | Step A-B Loop (`Set A` → `Set B` → `Off`) |
| `L` | Toggle Lyrics Stage | `J` | Jump to Song Chorus |
| `C` | Toggle Cover Gallery Wall | `1–4` / `Shift+1–4` | Trigger / Clear Hot Cues `C1–C4` |
| `X` | Toggle Sonic Galaxy Map | `[` / `]` | Adjust Lyric Sync Latency ±25 ms |
| `Ctrl + K` | Open Command Palette | `?` / `Ctrl + Q` | Quick Tour / Quit Application |

---

## Quick Start & Build

### Prerequisites
- **OS:** Windows 10 / 11 (x64)
- **Toolchain:** Qt **6.10.0** (`llvm-mingw_64`), **CMake ≥ 3.16**, **Ninja**
- **Qt6 Modules:** `Core`, `Quick`, `Multimedia`, `QuickControls2`, `Widgets`, `ShaderTools`, `Svg`
- **Optional (Offline AI Mastering CLI):** Python 3.11+ with `.venv_audio` (`demucs`, `torchaudio`, `ffmpeg`)

### Configure, Build & Launch (PowerShell)

```powershell
git clone https://github.com/caohuypy2002/Music-Player.git
cd Music-Player

# Prepend Qt 6.10.0 LLVM-MinGW & build tools to PATH
$env:PATH = "C:\Qt\6.10.0\llvm-mingw_64\bin;C:\Qt\Tools\llvm-mingw1706_64\bin;C:\Qt\Tools\CMake_64\bin;C:\Qt\Tools\Ninja;" + $env:PATH

# Configure & Build (Debug or Release)
cmake -B build/Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug -G Ninja -DCMAKE_PREFIX_PATH="C:/Qt/6.10.0/llvm-mingw_64"
cmake --build build/Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug --parallel

# Run QML Static Linter
cmake --build build/Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug --target appASSIGMENT_MusicPlayer_qmllint

# Launch AURALIS
.\build\Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug\appASSIGMENT_MusicPlayer.exe
```

Place your audio tracks (`.mp3`, `.flac`, `.wav`, `.m4a`, `.aac`, `.ogg`) and optional `.lrc` lyric files in `Music/`.

---

## Automated Verification & CLI Tools

```powershell
# Run full C++ Engine, DSP, Physics & Scope diagnostic suites (logs written to test_run.log)
.\build\Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug\appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests

# Capture headless UI verification screenshots
.\build\Desktop_Qt_6_10_0_llvm_mingw_64_bit-Debug\appASSIGMENT_MusicPlayer.exe `
  --screenshot docs/screenshots/verify.png --theme 0 --eq-tab 4 --track 9 --seek 15 --width 1280 --height 760

# Optional AI Mastering, Demucs Karaoke Stem & ELRC Alignment CLI
.\.venv_audio\Scripts\python.exe tools\verify_mastered_library.py
.\.venv_audio\Scripts\python.exe tools\make_karaoke_instrumental.py --audio "Music/Track.mp3"
.\.venv_audio\Scripts\python.exe tools\master_track.py --audio "Music/New Track.mp3" --lrc "coarse.lrc" --refresh-automix --verify-library
```

<details>
<summary>Diagnostic Suites Included in <code>--run-dsp-tests --run-analog-tests</code></summary>

- **Core Engine & Parity (`TC-ENG-01`..`26`, `TC-GALAXY-01`):** Library discovery, Fisher-Yates shuffle bag, LRU cover cache, Enhanced LRC word/line sync, A-B Loop, ReplayGain peak-safe math, Dual-Deck AutoMix pre-warm, Camelot setlist optimizer, Win32 global hotkeys, 6-theme cycle, Song Map & Hot Cues.
- **32-Bit DSP Math (`TC-DSP-01`..`14`):** Sub/mid/treble frequency isolation, NaN/silence immunity, 5-band peaking IIR EQ, ambient synthesis, C1 limiter & Hermite resampler, AutoMix DJ Bass-Swap HPF, WSOLA keylock, zero-phase LR4 vocal cut, Jiles-Atherton hysteresis + Dolby B, and mechanical foley + WASAPI tail guard.
- **Hyper-Analog & SceneGraph (`TC-PHYS-*`, `TC-AUDIO-*`, `TC-SCOPE-01`, `TC-UX-01`, `TC-PERF-*`):** Direct/Belt/Mag-Lev spin-up & coasting curves, 1954 RIAA curve, 12AX7 harmonics, 4-mode cartridge response, GPU Scope `TP`/`LUFS`/correlation bounds, and layout resize latency tracking.

</details>

---

## Project Structure

```text
MusicPlayer/
├── CMakeLists.txt                   # Qt 6.10 CMake + Ninja build & shader compilation
├── Resource.qrc                     # Embedded icons & SVG assets
├── main.cpp                         # Application entry, CLI test/screenshot runner, QML setup
├── musicloader.h / .cpp             # Dual-deck controller, MIR AutoMix, ELRC parser, LRU cache
├── audiodspengine.h / .cpp          # Isolated 32-bit float WASAPI DSP worker & analog physics
├── gpuscopeitem.h / .cpp            # C++ QSGGeometryNode GPU Oscilloscope & Goniometer
├── customimage.h / .cpp             # QQuickPaintedItem & circular turntable hit mask
├── traycontroller.h / .cpp          # Win32 System Tray & Global Media Hotkeys
├── waveformworker.h / .cpp          # Asynchronous PCM waveform envelope worker
├── shaders/                         # GLSL shaders (living_backdrop, ambient_mesh, ferrofluid_stage)
├── *.qml                            # Modular cockpit views (Main, HeroDeckStage, CassetteDeckView, ...)
├── docs/screenshots/                # Verified UI showcase captures
├── tools/                           # Python AI mastering, Demucs stem separation & MMS_FA alignment CLI
├── specs/                           # Feature specifications & design records
└── .specify/                        # Spec Kit SDD memory, templates, and bug reports
```

---

## Roadmap — v2.0 "Auralis Atelier"

- [ ] **4-Stem Interactive Live Mixer:** Real-time sample-locked `Vocals / Drums / Bass / Instruments` faders and cross-deck mashups.
- [ ] **Multi-Folder SQLite Hi-Res Library:** Fast indexed scanning of external `FLAC / WAV / ALAC / M4A / MP3` folders.
- [ ] **100% GPU SceneGraph Migration:** Replace remaining QML `Canvas` gauges with `QSGGeometryNode` renderers (`< 4 ms` resize target).
- [ ] **Standalone Windows Installer:** Self-contained Release distribution with bundled Qt runtime and audio file associations.

---

## License

Released under the **MIT License** — Copyright (c) 2026 Cao Huy. See [LICENSE](LICENSE) for full terms.
