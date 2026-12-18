# Feature Specification: In-App Drag & Drop AI Studio Mastering Worker

**Feature Branch**: `003-inapp-ai-studio-ingest`  
**Created**: 2026-11-26  
**Status**: Approved for Execution  
**Input**: In-App Drag and Drop AI Studio Mastering and MIR Ingest Worker (`P2`).

## User Scenarios & Testing

### User Story 1 - Background Studio Mastering on Dropped & Active Tracks (Priority: P1)
As a listener dragging audio files from `Downloads` onto AURALIS (or triggering **"AI Master Current Track"**), playback begins immediately while an async background `QProcess` copies external files safely into `Music/`, runs `tools/master_track.py --audio ... --refresh-automix`, displays live status on `StudioHudBar`, and hot-reloads ID3 ReplayGain, HD cover, ELRC, and MIR metadata on completion.

**Independent Test**: `TC-ENG-16` verifies `resolveStudioMasteringPaths()` finds `.venv_audio/Scripts/python.exe` and `tools/master_track.py`, validates `autoStudioIngestOnDrop`, and confirms simulated external track staging resolves inside `m_musicPath` (`Music/`) without modifying external paths.

### Edge Cases
- External paths outside `Music/` MUST be copied read-only into `m_musicPath` before invoking `master_track.py` (Constitution Principle II).
- Duplicate queue submissions for an already-queued path are deduplicated.
- Diagnostic runs (`--screenshot`, `--run-dsp-tests`, `--run-analog-tests`) do not auto-spawn background mastering processes.

## Requirements & Success Criteria
- **FR-001**: `MusicLoader` MUST expose `aiIngestActive`, `aiIngestStatus`, `aiIngestQueueCount`, `autoStudioIngestOnDrop`, plus `enqueueTrackForStudioMastering`, `masterCurrentTrackInStudio`, and `cancelStudioIngest`.
- **FR-002**: `StudioHudBar.qml` MUST display live AI mastering status when `aiIngestActive` is true; `MoreMenu.qml` & `CommandPalette.qml` expose manual mastering trigger & drop auto-ingest toggle.
- **SC-001**: `TC-ENG-16` passes cleanly and `~MusicLoader()` shuts down any running `QProcess` safely.
