# Bug Assessment: Smart AutoMix Dual-Deck Handoff, ReplayGain Mismatch, and Pause Desync

- **Slug**: automix-dual-deck-handoff
- **Created**: 2026-11-24T22:48:00+07:00
- **Source**: Whole-repository audit report (`ponytail-audit` findings `#1`, `#2`, `#3`, `#4`, `#9`, and `saveFavorites()` guard)
- **Verdict**: valid
- **Severity**: high

## Report (verbatim or summarized)

> 1. `#1` Cold launch followed by playing Track 1 until AutoMix triggers cuts Track 1 out to silence instead of crossfading because `m_fadePlayer` never had its initial source assigned in `loadMusicIntoPlayer()`.
> 2. `#2` `syncEffectiveVolume()` multiplies both `inVol` (`m_mediaPlayer`) and `outVol` (`m_fadeAudioOutput`) by `trackRg` of `currentFilePath()` even after `startCrossfadeTransition()` advances `currentIndex` to Track B, causing up to `+10.5 dB` volume jumps on outgoing Track A.
> 3. `#3` Pausing and resuming mid-crossfade leaves `m_crossfadeTimer` advancing against wall-clock `QDateTime::currentMSecsSinceEpoch()` while `playMusic()` only resumes `m_mediaPlayer` (not `m_fadePlayer`), and manual `setPosition()` seeks do not cancel an active crossfade.
> 4. `#4` Outgoing `m_fadePlayer` routes directly to `m_fadeAudioOutput` outside `AudioDspEngine`, bypassing EQ/Tube/Vocal-Cut during crossfade.
> 5. `saveFavorites()` lacks the CLI diagnostic guard (`--screenshot`, `--run-dsp-tests`, `--run-analog-tests`).
> 6. `#9` Existing `TC-ENG-01..12` diagnostic suite lacks an integration test exercising `m_fadePlayer` initialization, independent outgoing ReplayGain, and pause freeze during active crossfade.

## Symptom

When Smart AutoMix or Classic Crossfade triggers on the first track of a fresh launch, the outgoing track drops silent instead of fading out smoothly. On subsequent transitions between tracks with different EBU R128 `REPLAYGAIN_TRACK_GAIN` values, the outgoing track abruptly jumps in loudness to match the incoming track's ReplayGain factor, and pausing/seeking mid-transition desynchronizes or truncates the outgoing fade deck.

## Reproduction

1. Cold-launch `appASSIGMENT_MusicPlayer.exe` with `Smart AutoMix` active and press Play on the first loaded track without manually skipping. Wait until `computeSmartOutroTriggerMs()` triggers `startCrossfadeTransition()`: `m_fadePlayer->source()` is empty, so Track A goes silent while Track B fades in.
2. Play *Blinding Lights* (`-6.8 dB` ReplayGain) followed by *Father Figure* (`+3.7 dB` ReplayGain) with Smart AutoMix enabled. At transition start (`playAtInternal(nextIdx, true)`), `outVol` (`m_fadeAudioOutput`) receives Track B's positive ReplayGain scalar (`~1.50`), abruptly boosting Track A's outgoing volume.
3. Click Pause mid-transition (`m_isCrossfading == true`), wait 5 seconds, then click Play: wall-clock elapsed time jumps past `m_activeMixDurationMs` (`t >= 1.0`), terminating the crossfade while `m_fadePlayer` was never resumed.

## Suspected Code Paths

- `musicloader.cpp:1322-1342` (`MusicLoader::loadMusicIntoPlayer`) — sets `m_mediaPlayer->setSource(...)` without initializing `m_fadePlayer->setSource(...)`.
- `musicloader.cpp:2232-2331` (`MusicLoader::startCrossfadeTransition`) — calls `playAtInternal(nextIdx, true)` (changing `currentFilePath()` to Track B) without snapshotting outgoing Track A's `replayGainLinear` or guarding `m_fadePlayer->source()`.
- `musicloader.cpp:2139-2177` (`MusicLoader::syncEffectiveVolume`) — uses Track B's `trackRg` for both `inVol` and `outVol`.
- `musicloader.cpp:251-315` (`playMusic`, `commitPlaybackFromNeedle`, `pauseMusic`), `musicloader.cpp:448-462` (`setPosition`), and `musicloader.cpp:2333-2376` (`updateCrossfadeTick`) — crossfade progress uses raw wall-clock difference (`currentMSecsSinceEpoch() - m_crossfadeStartMs`), `playMusic()` does not resume `m_fadePlayer`, and `setPosition()` leaves `m_isCrossfading` active.
- `musicloader.cpp:1231-1236` (`MusicLoader::saveFavorites`) — writes `QSettings` even during automated test/screenshot runs.
- `musicloader.cpp:1544-1809` (`MusicLoader::runEngineDiagnostics`) — ends at `TC-ENG-12` without verifying dual-deck handoff runtime invariants.

## Root Cause Hypothesis

Confidence: **high**. `MusicLoader` manages dual-deck playback using two separate `QMediaPlayer` instances (`m_mediaPlayer` for primary/incoming and `m_fadePlayer` for outgoing), with `currentFilePath()` immediately mutating on `startCrossfadeTransition()`. State derived from the outgoing track (`replayGainLinear`, initial `source`, and pause/resume lifecycle) was implicitly assumed to track `m_mediaPlayer` directly instead of being snapshotted and lifecycle-coupled across `m_fadePlayer` and `m_crossfadeTimer`.

## Proposed Remediation

**Preferred**:
Keep the dual-deck `QMediaPlayer` architecture clean and minimal without invasive DSP thread rewrites (`#4` stays cleanly scoped as future Upgrade Roadmap `P1` via `/speckit-specify`):
1. Pre-load `m_fadePlayer->setSource(initialUrl)` inside `loadMusicIntoPlayer()` alongside `m_mediaPlayer`, and verify/populate `m_fadePlayer->source()` for `pathA` inside `startCrossfadeTransition()` if mismatched.
2. Add `m_outgoingReplayGainLinear`, `m_crossfadeElapsedBeforePauseMs`, and `m_crossfadePaused` to `MusicLoader`: snapshot `metaA.replayGainLinear` before switching `currentIndex`, use `m_outgoingReplayGainLinear` exclusively for `outVol` in `syncEffectiveVolume()`, freeze `m_crossfadeElapsedBeforePauseMs` + stop `m_crossfadeTimer` in `pauseMusic()`, resume `m_fadePlayer` + rebase `m_crossfadeStartMs` + restart `m_crossfadeTimer` in `playMusic()`/`commitPlaybackFromNeedle()`, and cancel active crossfade on explicit user `setPosition()`.
3. Add the CLI test/screenshot guard to `saveFavorites()`.
4. Add automated diagnostic test `TC-ENG-13` covering `m_fadePlayer` cold-start source readiness, independent outgoing ReplayGain attenuation on `m_fadeAudioOutput`, and crossfade pause freeze.

**Alternatives**:
- Decode both Deck A and Deck B inside `AudioDspEngine` via custom `QAudioDecoder` PCM ring buffers (Upgrade `P1`, also fixes `#4` DSP bypass on outgoing deck and enables WSOLA keylock). Higher complexity and threads/buffering surface area; defer to dedicated `/speckit-specify` feature track per `ponytail` discipline.

**Files likely to change**:
- `musicloader.h`
- `musicloader.cpp`

**Tests to add or update**:
- `MusicLoader::runEngineDiagnostics()` → `TC-ENG-13 (Dual-Deck AutoMix Pre-Warm, Independent ReplayGain & Pause Freeze)`

## Risks & Considerations

- Cancelling `m_isCrossfading` inside `setPosition()` must NOT break Smart AutoMix's beat-aligned Track B intro seek (`m_pendingAutoMixCueInMs` in `handleMediaStatusChanged`), which calls `m_mediaPlayer->setPosition(cueIn)` directly rather than `MusicLoader::setPosition()`. Verified: calling `finishCrossfadeTransition(true)` inside `MusicLoader::setPosition()` leaves `handleMediaStatusChanged` unaffected.
- Outgoing deck (`m_fadePlayer`) bypass during active Vocal Cut / heavy EQ (`#4`) remains a known architectural trade-off until Upgrade `P1`.

## Open Questions

- None (all root causes directly observed in `musicloader.cpp`).
