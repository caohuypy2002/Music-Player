# Feature Specification: UI/UX & HUD Responsive Layout Overhaul (`009`)

**Feature Branch**: `009-ui-ux-hud-responsive-fix`
**Created**: 2026-11-26
**Status**: Approved

## Problem Statement
1. At the default launch size `1080x680`, multiple QML `RowLayout` and `ColumnLayout` items used raw `width:` / `height:` instead of `Layout.preferredWidth:` / `Layout.preferredHeight:`, causing `QtQuick.Layouts` to compute `implicitWidth == 0` / `implicitHeight == 0`. Buttons and pills overlapped at `x = 0` (`LiveLyricsStage` top pills, `CinemaStageOverlay` bottom dock, `QuickTourOverlay`, `DesktopLyricBar`, `MiniDockWindow`) or collapsed vertically (`EqualizerPanel` tab bar, `LyricShareModal`, `CoverGalleryStage` search bar).
2. `StudioHudBar.qml` overflowed `1044px` inner width at `1080x680`, colliding left telemetry with right hardware pills.
3. `MoreMenu.qml` exceeded `680px` vertical window height without scrolling, clipping menu items off-screen.
4. `LiveLyricsStage.qml` hover `📸` button could overlap wrapped lyrics, and `ControlConsolePanel.qml` lacked vertical compacting when `StudioHudBar` was expanded at `680px` height.

## Requirements
- **FR-001**: Every direct visual child inside `RowLayout` or `ColumnLayout` across all QML files MUST define explicit `Layout.preferredWidth` / `Layout.fillWidth` and `Layout.preferredHeight` / `Layout.fillHeight`.
- **FR-002**: `StudioHudBar.qml` MUST adaptively compact below `1260px` and wrap right hardware buttons inside a scrollable/clipped strip so telemetry and controls never collide at `1080x680`.
- **FR-003**: `MoreMenu.qml` MUST constrain height to `parent.height - 28` inside a `Flickable` + `ScrollBar` with zero bottom clipping at `680px` height.
- **FR-004**: `Main.qml` header, `ControlConsolePanel.qml`, `LiveLyricsStage.qml`, `EqualizerPanel.qml`, `PlaylistPanel.qml`, `SongInfoPanel.qml`, `CinemaStageOverlay.qml`, `LyricShareModal.qml`, and `QuickTourOverlay.qml` MUST render cleanly at `1080x680` and `1440x900` with integer `font.pixelSize` / `border.width` and zero `QML_ERROR`s.
