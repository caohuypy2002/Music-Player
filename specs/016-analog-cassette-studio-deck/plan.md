# Implementation Plan — `specs/016-analog-cassette-studio-deck`

## 1. C++ Engine (`audiodspengine.h`, `audiodspengine.cpp`)
- Add `tapeMode`, `tapeDolbyB`, `tapeFoleyEnabled`, `tapeIpsMode`, `tapeWear`, `setTapeShuttleDir()`, and `playTapeMechanicalSound(int kind)`.
- Implement speed-dependent head-bump, pre-emphasis, gap/spacing loss LPF, 2× oversampled Jiles-Atherton magnetic hysteresis, 4-point Hermite fractional delay line (`kTapeDelaySize = 2048`) for Wow/Flutter/Azimuth, crosstalk + hiss, and Dynamic Sliding-Band Dolby B (`updateTapeFiltersLocked()`, `applyAnalogTapeStageLocked()`).
- Upgrade `DspAudioWorker::initScratchSink()` format negotiation + `350 ms` WASAPI tail-drain (`kScratchTailMs`), continuous `±5.2×` shuttle scrub, and `synthesizeTapeFoleyFrame()`.
- Add `TC-DSP-12`, `TC-DSP-13`, and `TC-DSP-14` to `runDspDiagnostics()`.

## 2. MusicLoader Integration (`musicloader.cpp`)
- Connect `tapeModeChanged`, `tapeDolbyBChanged`, `tapeIpsModeChanged`, and `tapeWearChanged` to `signalPathChanged`.
- Append Tape formulation + IPS + Wear + Dolby B node inside `signalPathNodes()` and reset in `applyVibeScene(3)`.
- Expand `TC-ENG-25` to verify IPS speed & wear calibration nodes.

## 3. UI & Verification (`CassetteDeckView.qml`, `HeroDeckStage.qml`, `Main.qml`)
- Wire `syncTapeIpsToDsp()`, `setTapeShuttleDir()`, and 7-pill `tapeFormulationBar` (`DIRECT`, `TYPE I`, `CrO₂ II`, `METAL IV`, `DOLBY B`, `MINT/WARM/WORN`, `SFX`) inside GPU-scaled `CassetteDeckView.qml`.
- Replace 2 FBO `MultiEffect` layers in `HeroDeckStage.qml` cover mode with zero-FBO concentric layers for `< 8 ms/step` horizontal resize.
- Build, run `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` (`51/51 PASS`, `TC-PERF-02 avg=7.83ms`), and inspect 4 `verify_016_*.png` screenshots (`TOTAL_QML_ERRORS=0`).
