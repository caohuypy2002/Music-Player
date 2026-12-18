# Feature Specification: Windows Global Media Hotkeys & Floating Desktop Karaoke Lyric Bar

**Feature Branch**: `002-global-media-desktop-lyrics`  
**Created**: 2026-11-26  
**Status**: Approved for Execution  
**Input**: Windows Global Media Hotkeys and Floating Desktop Karaoke Lyric Bar (`P4`).

## User Scenarios & Testing

### User Story 1 - System-Wide Windows Media Keys (`Play/Pause`, `Next`, `Prev`, `Stop`) (Priority: P1)
As a listener minimized to System Tray or working in another app, pressing hardware media keys (`VK_MEDIA_*` / `WM_APPCOMMAND`) controls AURALIS playback cleanly without double-firing.

**Independent Test**: `TrayController::simulateMediaCommand(1)` emits `playPauseRequested()` once and suppresses duplicate invocations within `180 ms` (`TC-ENG-15`).

### User Story 2 - Floating Always-on-Top Word-Synced Desktop Lyric Bar (Priority: P2)
As a user working over other windows, I toggle a sleek frosted 1-line karaoke bar (`DesktopLyricBar.qml`, hotkey `G` or Tray / More menu) that highlights sung words smoothly at 100 Hz and supports **Click-Through Lock (`Qt.WindowTransparentForInput`)** so mouse clicks pass safely to underlying apps.

**Independent Test**: Capture `--desktop-lyrics --track 22 --seek 25` screenshot verifying highlighted active word, secondary line, mini transport controls, and zero `QML_ERROR`.

### Edge Cases
- Diagnostic CLI runs (`--screenshot`, `--run-dsp-tests`, `--run-analog-tests`) or offscreen platforms MUST NOT call Win32 `RegisterHotKey` so automated runs never hijack the host desktop's media keys.
- Switching locked/click-through off from the System Tray restores full interactive drag/control access.

## Requirements & Success Criteria
- **FR-001**: `TrayController` MUST implement `QAbstractNativeEventFilter` handling `WM_HOTKEY` and `WM_APPCOMMAND` under `Q_OS_WIN` with `180 ms` debounce and clean unregister on destruction.
- **FR-002**: `TrayController` MUST expose `desktopLyricsVisible` / `desktopLyricsLocked` properties and menu toggles.
- **FR-003**: `DesktopLyricBar.qml` MUST render 100 Hz word-synced karaoke lyrics using `musicLoader.parsedLyrics` + `precisePositionMs`, hover mini controls, drag-to-move, and click-through toggle.
- **FR-004**: Fix legacy `"VynilPlayer Mini Dock"` title in `MiniDockWindow.qml` to `"AURALIS Mini Dock"`.
- **SC-001**: `TC-ENG-15` passes deterministically and `upgrade_p4_desktop_lyrics.png` renders cleanly with `0` QML errors.
