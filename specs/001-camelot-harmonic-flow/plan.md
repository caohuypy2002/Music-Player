# Implementation Plan: Smart Harmonic DJ Setlist (`Camelot Flow`)

**Branch**: `001-camelot-harmonic-flow` | **Spec**: [spec.md](./spec.md)

## Technical Context
- **Language / Framework**: C++17 (`MusicLoader`) + Qt 6.9 QML (`PlaylistPanel.qml`, `CommandPalette.qml`, `Main.qml`, `main.cpp`).
- **Existing MIR Data**: `SongMeta` (`bpm`, `musicalKey`, `camelotKey`) populated from `Music/automix_metadata.json`, scored via `camelotCompatibilityScore()`.

## Constitution Check
- **Principle I (DSP Integrity)**: Reorders playlist paths & updates `m_fadePlayer` source safely only when `!m_isCrossfading`; never touches real-time audio buffer thread. **PASS.**
- **Principle II (Windows Safety)**: Pure in-memory playlist metadata reorder; zero disk deletions or external paths. **PASS.**
- **Principle III (Verification)**: Verified by new diagnostic `TC-ENG-14` + visual playlist screenshot (`--playlist-tab 0 --harmonic-flow`). **PASS.**
- **Principle V (Layered UX)**: Optimization & search indexing live in `MusicLoader` C++; QML renders declarative badges and `Flow` pill. **PASS.**

## Architecture Decisions
1. **Nearest-Neighbor Harmonic Greedy Walk (`sortPlaylistHarmonically`):** `pairRank = camelotScore * 1.35 - min(45.0, tempoDelta * 160.0) + (bpmB >= bpmA ? 2.0 : 0.0)` with half/double-time tempo normalization `min(|a-b|, |2a-b|, |a-2b|) / max(60.0, a)` runs in O(N^2) (< 1 ms for 1,000 tracks) with zero external dependencies.
2. **Cache Flag Reset:** `m_harmonicFlowActive` resets in `ScanMusicFiles()`, `moveItem()`, and `setShuffle(true)` so UI state never lies after manual edits.
