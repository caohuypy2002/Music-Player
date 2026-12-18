# Tasks: True Dual-Deck 32-bit PCM Mixer & Stereo WSOLA Keylock

- [x] T001 [US2] Implement `StereoWsolaProcessor` (`WIN=1024`, `HOP=256`, `SEARCH=160`) and `keylockEnabled` property + persistence in `audiodspengine.h` & `audiodspengine.cpp`
- [x] T002 [US2] Wire WSOLA Keylock into `DspAudioWorker::pumpAudio()` in `audiodspengine.cpp`
- [x] T003 [US1] Implement `attachOutgoingPlayer`, `handleOutgoingAudioBuffer`, symmetric 2-way DJ Bass-Swap (`m_outAutoMixHpL/R`), and shared `mixAndProcessDualDeckBlockLocked` in `audiodspengine.h` & `audiodspengine.cpp`
- [x] T004 [US1] Wire `attachOutgoingPlayer` & `setDualDeckMixGains` into `MusicLoader` (`syncEffectiveVolume`, `finishCrossfadeTransition`, `signalPathNodes`)
- [x] T005 [US1][US2] Add `KEYLOCK` control to `StudioHudBar.qml`, `MoreMenu.qml`, and `CommandPalette.qml`
- [x] T006 [US1][US2] Add `TC-DSP-10 (Dual-Deck Symmetric Bass-Swap Bus & WSOLA Keylock Pitch Preservation)` in `audiodspengine.cpp`
- [x] T007 Verify `35/35` suite (`TC-DSP-01..10`, `TC-ENG-01..16`, Hyper-Analog `9/9`) & `upgrade_p1_p2_hud_verify.png`
