# Feature Specification: Playlist Smart-Group Cover Art & Responsive Theme Swatches

**Feature Branch**: `011-playlist-art-and-header-swatches`
**Created**: 2026-11-26
**Status**: In Progress

## Problem Statement
User screenshots identified two UI defects in AURALIS Cockpit Edition:
1. **Missing cover artwork in scrolled `PlaylistPanel` smart views (`Albums`, `Artists`, `Genres`)**:
   - Items initially rendered near `y = 0` display cover art, whereas dynamically materialized delegates revealed upon scrolling render empty `#0F172A` / `#1e293b` rectangles.
   - Genre `34×34` thumbnails clip circularly inside square frames because `CustomImage` inherits default `m_radius = 20.0`.
   - Top header title `"Albums (35)"` truncates to `"Albums (..."` due to the redundant `♡ All / Favorites` button competing with the Tab Strip directly underneath.
2. **Missing background/theme color swatch selector in default & smaller window sizes**:
   - `Main.qml` gates `quickLookRow` (`[ ● ● ● ● | ART ]`) behind `root.width >= 1220`, hiding it at `1080×680` and smaller windows, while ultra-compact mode (`<= 620×340`) lacks theme color dots altogether.

## Requirements
- **FR-001**: `CustomImage` (`QQuickPaintedItem`) MUST trigger `update()` whenever geometry changes to a valid non-zero size or visibility/scene state changes with a valid pixmap.
- **FR-002**: `PlaylistPanel.qml` (`albumArtistGridView`, `selectedGroupDetailView`, `groupsListView`) MUST bind `pixmap` directly using qualified delegate `modelData` without child `Binding {}` indirection or `: null`, and `grpCoverImg` MUST specify `radius: 6`.
- **FR-003**: `PlaylistPanel.qml` header MUST remove the redundant `favFilterPill` (`All`/`Favorites`) so `"Albums (35)"`, `"Artists (29)"`, `"Genres (32)"` display untruncated.
- **FR-004**: `MusicLoader::getLibraryGroups` MUST prefer the first track with non-null `albumArt` for `coverFile`, and `TC-ENG-21` MUST verify all tracks and groups return non-null artwork.
- **FR-005**: `Main.qml` MUST keep the 4 theme swatches visible at `1080×680`, smaller normal windows (`>= 621px`), and ultra-compact mode (`<= 620×340`) without header collisions.
