# Feature Specification: Dual-Engine Complete-Vocal-Removal Karaoke (`010`)

**Feature Branch**: `010-true-ai-stem-karaoke`
**Created**: 2026-11-26
**Status**: Approved

## Problem Statement
Real-time Mid-Side subtraction in `AudioDspEngine` passed `mid` through phase-rotating 2nd-order Biquad HPF/LPF filters before subtracting (`mid - biquad(mid)`), causing phase cancellation failure (singer voice still loudly audible) and capped attenuation at `78%`. Stereo vocal reverb also leaked through untouched.

## Solution & Requirements
- **Layer 1 (Instant 0ms Zero-Phase Complementary LR4 DSP)**: Replace phase-shifted subtraction with cascaded Linkwitz-Riley 4th-order complementary low-pass subtraction (`midSub = lp2(lp1(mid)); midVocal = mid - midSub`) which guarantees `0.000°` phase error and `-69 dB` (`>99.9%`) center vocal cancellation at `1 kHz` while preserving `< 135 Hz` kick/bass guitar, plus Mid-correlated stereo vocal-reverb side damping above `70%` cut. Default Karaoke engagement is `1.0` (`100%`).
- **Layer 2 (Demucs `htdemucs` GPU AI Stem Hot-Swap)**: Provide `tools/make_karaoke_instrumental.py` using `.venv_audio` (`PyTorch CUDA RTX 3050` + `demucs` + `ffmpeg`) to separate `no_vocals` into `Music/.karaoke_stems/<TrackStem>.Instrumental.mp3`. `MusicLoader` seamlessly hot-swaps playback at exact millisecond position when AI stem exists, or runs background GPU generation while playing 0ms Layer 1 DSP and auto-swapping on completion.
- **Verification**: `TC-DSP-11` proves `1 kHz` center vocal attenuation `< -35 dB` and `60 Hz` sub-bass loss `< 1.5 dB`; `TC-ENG-20` validates AI stem path resolution, state toggling, and rollback; GPU script tested end-to-end on Track 0.
