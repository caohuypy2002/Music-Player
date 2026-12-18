# Feature Specification: Fullscreen Cinema & Party Karaoke Visualizer Stage

**Feature Branch**: `007-cinema-party-stage`
**Status**: Approved

## User Scenarios & Testing

### User Story 1 — Dedicated Cinema/Party Mode (Priority: P1)
As a user hosting friends or chilling, I want a single `Sân khấu` (`F11`) mode that clears away windows and toolbars into a giant glowing vinyl + stadium word-by-word karaoke + 32-band Aurora spectrum view with auto-hiding controls.

## Requirements
- **FR-001**: `CinemaStageOverlay.qml` fullscreen/full-window stage toggling via `F11`, header button, and `CommandPalette`.
- **FR-002**: 32-band live FFT Aurora visualizer (`dspEngine.bands`), spinning LP artwork, and word-synced karaoke typography.
- **FR-003**: Auto-hiding transport/karaoke/mood dock after 3200 ms mouse inactivity (kept visible during `--screenshot` diagnostic runs).
