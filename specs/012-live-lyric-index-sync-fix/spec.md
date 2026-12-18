# Feature Specification: Live Lyric Index Sync for Cinema Stage & Desktop Bar

**Feature Branch**: `012-live-lyric-index-sync-fix`
**Created**: 2026-11-26
**Status**: In Progress

## Problem Statement
When playing music in Cinema Stage (`CinemaStageOverlay.qml`) or Floating Desktop Lyrics (`DesktopLyricBar.qml`), audio and turntable animation progress normally while lyrics stay frozen on `"♫ Nhạc dạo mở đầu — sắp vào lời..."`.

## Root Cause
1. `MusicLoader` did not expose `Q_PROPERTY(int currentLyricIndex READ currentLyricIndex NOTIFY currentLyricLineChanged)`, so `CinemaStageOverlay.qml`, `DesktopLyricBar.qml`, and `LyricShareModal.qml` always read `undefined` (`curIdx = -1`).
2. `DesktopLyricBar.qml` bound to `musicLoader.isPlaying` instead of the actual property `musicLoader.playing`, preventing the 20ms word-sync timer and Play/Pause icon from updating during playback.

## Requirements
- **FR-001**: `MusicLoader` MUST expose `currentLyricIndex` (`int`) updated atomically with `currentLyricLine` and `nearbyLyricLines`, backed by `findLyricIndexAt()`.
- **FR-002**: `ScanMusicFiles()` and `addMusicFiles()` MUST call `rebuildParsedLyrics()` immediately on track selection.
- **FR-003**: `CinemaStageOverlay.qml` MUST distinguish pre-intro silence (`curIdx < 0`) from mid-song empty break lines (`curIdx >= 0`) and replace `: null` art fallback with a non-null `CustomImage` pixmap placeholder.
- **FR-004**: `DesktopLyricBar.qml` MUST bind to `musicLoader.playing` / `musicLoader.deckActive` and show the proper intro/break/unsynced fallback text.
- **FR-005**: Automated diagnostic `TC-ENG-22` MUST verify `currentLyricIndex` advances from `-1` (intro) to `0` and mid-song indices, matching `parsedLyrics[idx].text`.
