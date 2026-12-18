# Bug Fix: Smart AutoMix Dual-Deck Handoff, ReplayGain Mismatch, and Pause Desync

- **Slug**: automix-dual-deck-handoff
- **Fixed**: 2026-11-24T22:57:35+07:00
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Pre-warmed `m_fadePlayer` on initial track load, isolated outgoing Track A ReplayGain via `m_outgoingReplayGainLinear`, synchronized pause/resume wall-clock freeze across both playback decks, cancelled crossfade on manual user seek, guarded `saveFavorites()` on diagnostic CLI flags, and locked the fixes with integration test `TC-ENG-13`.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `musicloader.h` | modified | Added `m_outgoingReplayGainLinear`, `m_crossfadeElapsedBeforePauseMs`, `m_crossfadePaused`, and `resumeCrossfadeIfPaused()`. |
| `musicloader.cpp` | modified | Pre-loaded `m_fadePlayer` in `loadMusicIntoPlayer()` and `addMusicFiles()`, snapshotted outgoing ReplayGain before `playAtInternal()`, froze crossfade elapsed timer & paused/resumed `m_fadePlayer`, cancelled crossfade on manual `setPosition()`, guarded `saveFavorites()`, and added `TC-ENG-13`. |

## Diff Highlights

```cpp
// Pre-warm outgoing deck source on cold startup & empty-library import
const QUrl trackUrl = QUrl::fromLocalFile(musicFiles.at(idx));
if (m_fadePlayer) {
    m_fadePlayer->stop();
    m_fadePlayer->setPlaybackRate(1.0);
    m_fadePlayer->setSource(trackUrl);
}
m_mediaPlayer->setSource(trackUrl);

// Snapshot Track A ReplayGain before playAtInternal() switches currentFilePath() to Track B
m_outgoingReplayGainLinear = metaA.replayGainLinear;
// Inside syncEffectiveVolume():
const qreal outRg = static_cast<qreal>(m_outgoingReplayGainLinear);
qreal outVol = qBound(0.0, baseVol * sleepFactor * std::sqrt(qMax(0.0, 1.0 - m_crossfadeEnvelope * m_crossfadeEnvelope)) * outRg, 1.0);
```

## Tests Added or Updated

- `MusicLoader::runEngineDiagnostics()` (`TC-ENG-13`) — asserts `m_fadePlayer` source is populated on startup, verifies `m_fadeAudioOutput->volume()` uses `m_outgoingReplayGainLinear` (`0.180` vs incoming Track B's boosted `1.40f` gain), and verifies `pauseMusic()` freezes `m_crossfadeElapsedBeforePauseMs` and stops `m_crossfadeTimer`.

## Local Verification

- Commands run:
  - `C:\Qt\Tools\CMake_64\bin\cmake.exe --build build/Desktop_Qt_6_9_3_llvm_mingw_64_bit-Debug` → `EXIT=0`
  - `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` → `EXIT=0`, `TC-ENG-01..13` (`13/13 PASS`), `TC-DSP-01..09` (`9/9 PASS`), Hyper-Analog (`9/9 PASS`), `QML_ERROR_COUNT=0`.

## Deviations from Assessment

- None.

## Follow-ups

- Upgrade Roadmap `P1` (`/speckit-specify`): Move dual-deck PCM decoding directly inside `AudioDspEngine` with WSOLA keylock so outgoing Track A also retains active EQ / Tube / Vocal-Cut (`#4`) and achieves sample-accurate zero-latency transitions.
