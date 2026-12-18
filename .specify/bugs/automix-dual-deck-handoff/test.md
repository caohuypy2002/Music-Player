# Bug Verification: Smart AutoMix Dual-Deck Handoff, ReplayGain Mismatch, and Pause Desync

- **Slug**: automix-dual-deck-handoff
- **Tested**: 2026-11-24T22:59:20+07:00
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

The fixes resolved cold-launch `m_fadePlayer` silence, outgoing ReplayGain leakage during dual-deck transitions, and crossfade pause/seek desynchronization, with zero regressions across the `31/31` C++ test suite (`TC-ENG-01..13`, `TC-DSP-01..09`, Hyper-Analog `9/9`) and `TC-UX-01`.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Reproduction (post-fix) + New test (`TC-ENG-13`) | `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` | pass | `Src=1`, `OutVol=0.180` (independent of Track B `1.40f` gain), `Freeze=1` (`EXIT=0`). |
| Core Engine Regression (`TC-ENG-01..12`) | `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` | pass | All 12 existing engine checks pass; `TC-ENG-05` 35/35 synced, `TC-ENG-12` Catalog=35. |
| DSP & Hyper-Analog Regression (`18/18` + `TC-UX-01`) | `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` | pass | `DSP_SUITE_RESULT=1`, `ANALOG_SUITE_RESULT=1`, `QML_ERROR_COUNT=0`. |
| CMake / QML Build | `C:/Qt/Tools/CMake_64/bin/cmake.exe --build build/Desktop_Qt_6_9_3_llvm_mingw_64_bit-Debug` | pass | Clean build & link (`EXIT=0`). |

## Output Excerpts

```text
TC-ENG-12 (Smart AutoMix MIR Catalog, Camelot Wheel & Vocal Cue): PASS (Catalog=35, Cue=248270/252470ms)
TC-ENG-13 (Dual-Deck AutoMix Pre-Warm, Outgoing ReplayGain & Pause Freeze): PASS (Src=1, OutVol=0.180, Freeze=1)
DSP_SUITE_RESULT=1
TC-UX-01 (Turntable Z-Order & Circular ContainmentMask): PASS
ANALOG_SUITE_RESULT=1
QML_ERROR_COUNT=0
```

## Residual Risks

- Outgoing deck (`m_fadePlayer`) still bypasses active EQ / Tube / Vocal-Cut (`#4`) during crossfade until Upgrade Roadmap `P1` moves dual-deck PCM decoding directly inside `AudioDspEngine`.
- Real-time audible crossfade across two consecutive full-length songs was verified structurally via `TC-ENG-13` state diagnostics rather than an automated multi-minute real-clock listening run.

## Recommendation

Close the bug — verified across build, C++ regression suite, and dual-deck invariant checks. Open `/speckit-specify` when ready to implement Upgrade Roadmap `P1` (True Dual-Deck C++ PCM Mixer & WSOLA Keylock).
