# Implementation Plan: UI/UX & HUD Responsive Layout Overhaul (`009`)

1. Mechanically audit all 30 QML files using brace-aware static layout checker for `RowLayout`/`ColumnLayout` items missing `Layout.*Width`/`Layout.*Height`.
2. Fix all 17 flagged QML files to specify explicit `Layout.preferredWidth` and `Layout.preferredHeight` (plus integer `border.width` and `font.pixelSize`).
3. Add responsive compacting to `StudioHudBar.qml` (`compactHud < 1260`, `tightHud < 1120`, scrollable right strip), `Main.qml` (`topHeaderBar` + clamped sheet heights), `ControlConsolePanel.qml` (`compactVert < 560` + compact mood/karaoke strip), `LiveLyricsStage.qml` (split-width responsive header + `rightMargin: 52` on lyrics text), `LyricShareModal.qml` (responsive scaling), and `MoreMenu.qml` (`Flickable` + `ScrollBar.vertical` clamped to `parent.height - 28`).
4. Verify `0` issues in static QML audit, `0` `QML_ERROR`s, and inspect screenshots at `1080x680`.
