# Feature Specification: Smart Harmonic DJ Setlist (`Camelot Flow`)

**Feature Branch**: `001-camelot-harmonic-flow`  
**Created**: 2026-11-26  
**Status**: Approved for Execution  
**Input**: Smart Harmonic DJ Setlist optimizer and Key/BPM playlist badges (`P3`).

## User Scenarios & Testing

### User Story 1 - 1-Click Harmonic Flow Reordering (Priority: P1)
As a listener playing a mixed library of songs, I click a **Flow** button in the playlist header (or run it from Command Palette `Ctrl+K`) so AURALIS sequences the entire playlist in harmonic Camelot Wheel & compatible BPM progression starting from the current track.

**Independent Test**: Invoke `sortPlaylistHarmonically(true)` with the 35-track library loaded and assert mean adjacent `camelotCompatibilityScore >= 85`, track count `35` preserved, current track kept active, and `harmonicFlowActive == true`.

**Acceptance Scenarios**:
1. **Given** a loaded multi-genre playlist with MIR `automix_metadata.json`, **When** the user triggers **Flow**, **Then** tracks reorder greedily by highest Camelot score and smallest tempo jump (supporting half/double-time bridges) while keeping the currently playing song intact without interrupting playback.
2. **Given** Shuffle mode is currently enabled, **When** **Flow** is triggered, **Then** Shuffle turns off cleanly so the harmonic order plays deterministically.
3. **Given** the user manually reorders rows (`moveItem`) or enables Shuffle later, **When** the order changes, **Then** `harmonicFlowActive` resets to `false`.

### User Story 2 - Playlist Harmonic Badges & Key/BPM Search (Priority: P2)
As a user browsing `All`, `Favorites`, or `Up Next`, I see compact `<CamelotKey> · <BPM> BPM` badges beside artists and can search by Camelot key (`2A`), musical key (`minor`), or BPM (`89 bpm`).

**Acceptance Scenarios**:
1. **Given** a track has MIR metadata in `m_metaMap`, **When** `getTrackHarmonicBadge(file)` or `matchesSearch(file, "9a")` is called, **Then** a crisp badge string (`"9A · 160 BPM"`) and search match return cleanly.

### Edge Cases
- Playlists with 0 or 1 song return immediately without mutation.
- Tracks lacking custom MIR values retain defaults (`8A`, `120 BPM`) without NaNs or divide-by-zero in tempo deltas.

## Requirements & Success Criteria
- **FR-001**: `MusicLoader` MUST expose `harmonicFlowActive`, `getTrackHarmonicBadge(file)`, and `sortPlaylistHarmonically(bool startFromCurrent = true)`.
- **FR-002**: `MusicLoader::matchesSearch()` MUST match `camelotKey`, `musicalKey`, and rounded BPM alongside Title/Artist/Album/Genre.
- **FR-003**: `PlaylistPanel.qml` and `CommandPalette.qml` MUST expose a 1-click trigger and subtle inline `Key · BPM` badge without overlapping row actions.
- **SC-001**: Automated test `TC-ENG-14` achieves mean adjacent Camelot score `>= 85` across 35 tracks and verifies Key/BPM search.
