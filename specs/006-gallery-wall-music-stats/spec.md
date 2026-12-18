# Feature Specification: Album Cover Gallery Wall & My Music Stats

**Feature Branch**: `006-gallery-wall-music-stats`
**Status**: Approved

## User Scenarios & Testing

### User Story 1 — Visual Cover Art Gallery (Priority: P1)
As a listener, I want a `Gallery` view alongside `Turntable`, `Cover Art`, and `Lyrics` to browse all albums visually as large artwork tiles filtered by mood (`Tất cả`, `Sôi động`, `Chill đêm`, `Yêu thích`) or search text.

### User Story 2 — Personal Music Personality Banner (Priority: P2)
As a returning listener, I want a "Gu Nhạc Của Bạn" summary banner inside the Gallery showing my top played track, favorite artist, average library BPM, and musical persona badge.

## Requirements
- **FR-001**: Persistent local play-count & listening-second tracking in `MusicLoader::listeningStats()` (skipped during test/screenshot CLI runs).
- **FR-002**: `MusicLoader::getGalleryTracks(filterKey, searchQuery)` returning cover metadata & `harmonicBadge`.
- **FR-003**: `CoverGalleryStage.qml` responsive artwork grid + stat header + quick random play.
- **FR-004**: `TC-ENG-18` verifying gallery category filtering and stats payload structure.
