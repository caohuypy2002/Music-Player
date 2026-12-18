# Implementation Plan: True Dual-Deck 32-bit PCM Mixer & Stereo WSOLA Keylock

**Branch**: `004-dual-deck-pcm-keylock` | **Spec**: [spec.md](./spec.md)

## Technical Context
- **DSP Worker Thread**: `DspAudioWorker` (`QThread::TimeCriticalPriority`) + FFmpeg decoder callback `handleAudioBuffer` / `handleOutgoingAudioBuffer`.

## Constitution Check
- **Principle I (DSP Integrity)**: WSOLA + dual-deck summing run completely off the GUI thread; bit-exact unity pass-through remains untouched when DSP coloring + dual-deck mixing are inactive; all state resets cleanly on transition end/skip/seek; outputs stay soft-limited & NaN-free. **PASS.**
- **Principle III (Verification)**: `TC-DSP-10` mathematically verifies both WSOLA pitch lock via 1024-pt FFT and symmetric 2-way Bass-Swap + shared Vocal Cut. **PASS.**
- **Principle V (Layered UX)**: `KEYLOCK` toggle added cleanly to `StudioHudBar`, `MoreMenu`, and `CommandPalette`. **PASS.**

## Architecture Decisions
1. **Self-Contained `StereoWsolaProcessor` (`WIN=1024`, `HOP=256`, `SEARCH=160`):** Zero external SoundTouch/RubberBand dependency, 4x Hann COLA (`0.5` normalization = exact `1.0` gain), coarse-to-fine mid-channel normalized cross-correlation keeps CPU `< 0.3%`.
2. **Pre-Sum Crossover, Post-Sum Mastering Bus:** Outgoing deck (`m_outAutoMixHpL/R`) and incoming deck (`m_autoMixHpL/R`, `m_autoMixAirL/R`) undergo complementary filtering before summing into the shared `processStereoDspSample` mastering rack (`Vocal Cut → 5-Band EQ → RIAA/Cartridge → Tube → Crackle → AGC → Ambient → Limiter`).
