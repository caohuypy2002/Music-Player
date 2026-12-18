# Feature Specification: 1-Click Karaoke Sing Mode, Mood Pills & Glass Weather Particles

**Feature Branch**: `005-one-click-karaoke-mood`
**Status**: Approved

## User Scenarios & Testing

### User Story 1 — 1-Click Karaoke Sing Mode (Priority: P1)
As a casual user, I want one prominent Karaoke button on the main console that reduces the original vocals, opens synced lyrics with word-by-word glow enabled, and exposes a simple vocal-guide slider.

**Acceptance Scenarios**:
1. **Given** a playing track, **When** clicking the `Karaoke` pill in `ControlConsolePanel`, **Then** `MusicLoader::toggleKaraokeSingMode()` engages `vocalRemovalLevel = 0.85` and `Main.qml` opens `LiveLyricsStage` with word-by-word karaoke highlighting active.
2. **Given** Karaoke mode is active, **When** adjusting the guide vocal bar inside `LiveLyricsStage`, **Then** `dspEngine.vocalRemovalLevel` updates smoothly between `0%` and `100%`.

### User Story 2 — Mood Pills & Ambient Weather Particles (Priority: P1)
As a casual listener, I want 4 plain-language mood pills (`Mưa`, `Đêm`, `Sôi động`, `Gốc`) right on the main panel that instantly transform sound, theme, and subtle glass rain or warm ember particles on the backdrop.

**Acceptance Scenarios**:
1. **Given** the main console, **When** selecting `Mưa`, `Đêm`, `Sôi động`, or `Gốc`, **Then** `applyVibeScene(0 | 1 | 4 | 3)` configures EQ, ambience, and theme in one click, and `WeatherParticlesOverlay` renders subtle raindrops when Rain > 0 or glowing embers when Fireplace > 0.

## Requirements
- **FR-001**: `MusicLoader::karaokeSingActive` property & `toggleKaraokeSingMode()` invokable.
- **FR-002**: `MusicLoader::applyVibeScene(4)` ("Sôi động / Club Electronic") without altering `0..3` behavior (`TC-ENG-09`).
- **FR-003**: `WeatherParticlesOverlay.qml` non-interactive particle layer (`enabled: false`).
- **FR-004**: `TC-ENG-17` verifying Karaoke toggle + Vibe Scene 4 state transitions.
