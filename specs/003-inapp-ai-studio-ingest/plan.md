# Implementation Plan: In-App Drag & Drop AI Studio Mastering Worker

**Branch**: `003-inapp-ai-studio-ingest` | **Spec**: [spec.md](./spec.md)

## Technical Context
- **Process Pipeline**: Qt `QProcess` spawning `.venv_audio/Scripts/python.exe tools/master_track.py --audio <musicDirPath> --refresh-automix` from `MusicLoader`.

## Constitution Check
- **Principle II (Windows Safety)**: External dropped tracks are read-only copied (`QFile::copy`) into `m_musicPath` before processing; source folders (`Downloads`, etc.) are never modified or deleted. **PASS.**
- **Principle III (Verification)**: `TC-ENG-16` verifies Python + script path resolution and workspace containment guard. **PASS.**
- **Principle IV (MIR Fidelity)**: Hot-reloads `Music/automix_metadata.json`, `ReplayGain`, and ID3 metadata automatically when worker finishes. **PASS.**

## Architecture Decisions
1. **FIFO Sequential `QProcess` Queue (`m_studioIngestQueue`):** Processes one track at a time so GPU/CPU (`Demucs`/`MMS_FA`) never oversubscribe while live audio playback continues smoothly.
2. **Non-Blocking UI:** Asynchronous signals (`readyReadStandardOutput`, `finished`) update `StudioHudBar` without touching the GUI event loop.
