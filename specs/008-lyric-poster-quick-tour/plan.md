# Implementation Plan: 1-Click Lyric Share Poster & 4-Step Interactive Quick Tour

- Add `"camera"`, `"copy"`, `"download"`, `"help"` icons in [AppIcon.qml](AppIcon.qml).
- Add `buildPosterExportPath`, `copyImageFileToClipboard`, and `TC-ENG-19` in [musicloader.h](musicloader.h) & [musicloader.cpp](musicloader.cpp).
- Create [LyricShareModal.qml](LyricShareModal.qml) and [QuickTourOverlay.qml](QuickTourOverlay.qml) and wire them across `LiveLyricsStage`, `CinemaStageOverlay`, `Main.qml`, `MoreMenu.qml`, `CommandPalette.qml`, and `main.cpp`.
