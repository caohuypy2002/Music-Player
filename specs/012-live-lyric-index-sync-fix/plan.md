# Implementation Plan: Live Lyric Index Sync for Cinema Stage & Desktop Bar

1. Add `Q_PROPERTY(int currentLyricIndex ...)` and `m_currentLyricIndex` to `musicloader.h`, plus `static int findLyricIndexAt(...)`.
2. Refactor `findLyricLineAt`, `computeNearbyLyricLines`, and `updateCurrentLyricLine` in `musicloader.cpp` around `findLyricIndexAt`, call `rebuildParsedLyrics()` in `ScanMusicFiles()` and `addMusicFiles()`, and add `TC-ENG-22` in `runEngineDiagnostics()`.
3. Update `CinemaStageOverlay.qml` (mid-song empty break label + `emptyCinemaArt` placeholder) and `DesktopLyricBar.qml` (`playing` / `deckActive` bindings + fallback text).
4. Rebuild, run `run_diag.py` (`42/42 PASS`), and visually inspect mid-song `CinemaStageOverlay` (*Bohemian Rhapsody* at `62s`) and `DesktopLyricBar` screenshots.
