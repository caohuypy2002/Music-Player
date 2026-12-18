# Feature Specification: True Dual-Deck 32-bit PCM Mixer & Stereo WSOLA Keylock

**Feature Branch**: `004-dual-deck-pcm-keylock`  
**Created**: 2026-11-26  
**Status**: Approved for Execution  
**Input**: True Dual-Deck 32-bit PCM Mixer and Stereo WSOLA Keylock Time-Stretch (`P1`).

## User Scenarios & Testing

### User Story 1 - Dual-Deck Shared 32-bit DSP Bus & Symmetric DJ Bass-Swap (Priority: P1)
As a listener using EQ, Tube Warmth, or Karaoke Vocal Cut with Smart AutoMix, both the outgoing track (`m_fadePlayer`) and incoming track (`m_mediaPlayer`) stream into `AudioDspEngine` (`Dual-Deck 32-bit Bus`) so outgoing tracks retain active DSP effects and undergo a true symmetric 2-way Bass-Swap crossover (`20 -> 215 Hz` out, `240 -> 20 Hz` in).

**Independent Test**: `TC-DSP-10` sums center vocal + `55 Hz` bass through both decks with `vocalRemovalLevel = 0.85`: asserts Deck A owns low-end at `phase = 0.25`, Deck B owns low-end at `phase = 0.82`, and `1000 Hz` center vocal is attenuated on the shared summed bus.

### User Story 2 - Pitch-Preserving Stereo WSOLA Keylock (Priority: P2)
As a listener adjusting playback tempo (`±8.5%` Smart AutoMix bridge or manual pitch slider), enabling **Keylock** scales duration without altering vocal pitch (`440 Hz ± 6 Hz` at `+8%` speed).

**Independent Test**: `TC-DSP-10` feeds `16,384` stereo frames of `440.0 Hz` sine through `StereoWsolaProcessor` at `1.08x` tempo and asserts output length ratio `~1/1.08 (±4%)`, dominant FFT pitch locked within `440.0 ± 6.0 Hz`, zero NaNs, and smooth continuity (`maxStepJump < 0.12f`).

## Requirements & Success Criteria
- **FR-001**: `AudioDspEngine` MUST implement `StereoWsolaProcessor`, `keylockEnabled` (`Q_PROPERTY`, persisted with diagnostic guard), and `attachOutgoingPlayer` + `setDualDeckMixGains`.
- **FR-002**: `MusicLoader::syncEffectiveVolume()` MUST mute `m_fadeAudioOutput` when DSP master routing handles dual-deck mixing and reset cleanly on `finishCrossfadeTransition()`.
- **FR-003**: `StudioHudBar.qml`, `MoreMenu.qml`, `CommandPalette.qml`, and `signalPathNodes()` MUST expose `KEYLOCK` toggle and `"Dual-Deck 32-bit Bus"` / `"WSOLA Keylock"` telemetry.
- **SC-001**: `TC-DSP-01..10` (`10/10`) and `TC-ENG-01..16` (`16/16`) and Hyper-Analog (`9/9`) all `PASS` (`35/35`).
