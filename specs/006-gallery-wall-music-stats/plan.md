# Implementation Plan: Album Cover Gallery Wall & My Music Stats

- Add `m_trackPlayCounts`, `m_totalListeningSeconds`, `listeningStats` `Q_PROPERTY`, `getGalleryTracks()`, and `TC-ENG-18` to [musicloader.h](musicloader.h) & [musicloader.cpp](musicloader.cpp).
- Create [CoverGalleryStage.qml](CoverGalleryStage.qml) matching Frosted Obsidian styling.
- Wire 4th segmented top pill (`Gallery`) in [Main.qml](Main.qml) and add `--gallery-mode` CLI flag in [main.cpp](main.cpp).
