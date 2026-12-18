# Feature Specification: 1-Click Lyric Share Poster & 4-Step Interactive Quick Tour

**Feature Branch**: `008-lyric-poster-quick-tour`
**Status**: Approved

## User Scenarios & Testing

### User Story 1 — 1-Click Lyric Share Card (Priority: P1)
As a listener, I want to click a camera button beside any lyric line (or on stage) to preview a stylized vinyl/cover quote poster and copy it straight to my clipboard or save it as PNG inside `Exports/`.

### User Story 2 — 30-Second Interactive Quick Tour (Priority: P1)
As a first-time user, I want a friendly `?` button that walks me through 4 clear visual cards with direct "Try Now" actions so I master turntable scratching, 1-click Karaoke, Mood pills, and Cinema/Desktop Lyrics immediately.

## Requirements
- **FR-001**: `MusicLoader::buildPosterExportPath()` (workspace `Exports/` dir) & `copyImageFileToClipboard()`.
- **FR-002**: `LyricShareModal.qml` quote switcher, 3 gradient themes, clipboard copy, and `@2x` PNG export + `TC-ENG-19`.
- **FR-003**: `QuickTourOverlay.qml` 4-step interactive onboarding tour with Vietnamese guidance & instant action buttons.
