# Specification 016 — Analog Cassette & Open-Reel Studio Deck (Package A)

## 1. Overview
Upgrade AURALIS's `CassetteDeckView` and `AudioDspEngine` into a complete, studio-grade analog tape machine featuring real-time C++ magnetic tape DSP formulations, synthesized mechanical foley acoustics, tactile piano-key transport controls, physically accurate inverse-radius spool rotation, 3D Side A/B flipping, Stereo Dual VU meters, and smart `MEM/RTZ` counter memory.

## 2. Requirements
1. **Physics-Grade C++ Analog Tape Engine & Dynamic Dolby B (`AudioDspEngine`):**
   - Expose `tapeMode` (`0 = Direct`, `1 = Type I Ferric 120µs`, `2 = Type II CrO₂ 70µs`, `3 = Type IV Metal`), `tapeDolbyB` (`bool`), `tapeFoleyEnabled` (`bool`), `tapeIpsMode` (`0 = C-90 1.875 IPS`, `1 = 7.5 IPS`, `2 = 15 IPS`), `tapeWear` (`0.15 = Mint`, `0.50 = Warm`, `0.90 = Worn`), and `setTapeShuttleDir(int dir)`.
   - Implement speed-dependent Biquad head-bump warmth, pre-emphasis, gap/spacing loss LPF, **2× oversampled Jiles-Atherton magnetic hysteresis**, **4-point Hermite fractional delay line** for Capstan Wow, Scrape Flutter, and Stereo Azimuth Drift, head crosstalk + oxide hiss, and **Dynamic Sliding-Band Dolby B** noise reduction.
2. **Bulletproof WASAPI Multi-Stage Mechanical Foley & Shuttle Scrub (`DspAudioWorker`):**
   - Negotiate hardware Float/Int16 format & sample rate in `initScratchSink()`, drain a `350 ms` tail before stopping `m_scratchSink` so brief clicks never truncate, and synthesize 4 multi-stage acoustics via `AudioDspEngine::synthesizeTapeFoleyFrame()`: Play detent click + solenoid (`150ms`), Stop latch spring snap (`115ms`), Eject/Flip damped door clack (`295ms`), and continuous `±5.2×` REW/FF reel motor whirr + scrubbed audio (`3`).
3. **Interactive Studio Deck UI (`CassetteDeckView.qml`):**
   - Top bar with clickable `7.5/15 IPS` (synced to C++ `tapeIpsMode`), `[C-90 | 10.5" REEL]` switcher, and interactive `0000` counter (`MEM` mark + `RTZ`).
   - 7-pill formulation & calibration strip (`DIRECT`, `TYPE I`, `CrO₂ II`, `METAL IV`, `DOLBY B / NR OFF`, `MINT / WARM / WORN`, `SFX`).
   - Distinct 3-shell visuals (Terracotta Type I Ferric, Smoked Chrome Type II, Brushed Aluminum Frame Type IV Metal) with 3D `SIDE A ↔ B` Y-axis flip and track-change load slide.
   - True `ω ∝ 1 / r` angular velocity integration across left/right tape packs + holdable `<< REW` / `FF >>` shuttle seeking wired to `setTapeShuttleDir`.
   - Piano-key transport row (`<< REW`, `PLAY / PAUSE`, `FF >>`, `▲ FLIP`) and Stereo Dual-Channel `VU L / R` analog meters + red `+3dB PEAK` LED in Open-Reel studio mode.
4. **Signal Path & Verification (`TC-DSP-12..14`, `TC-ENG-25`):**
   - Show active Tape Formulation, IPS speed, Wear calibration, and Dolby B node in `MusicLoader::signalPathNodes()`.
   - Reset Tape DSP cleanly on `Audiophile Pure` (`applyVibeScene(3)`).
   - Pass all **51/51** automated tests (`TC-PERF-02 < 8ms/step`) and **4** visual verification PNGs with `TOTAL_QML_ERRORS=0`.
