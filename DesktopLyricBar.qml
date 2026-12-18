import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Window {
    id: lyricBarWin
    visible: false
    title: "AURALIS Desktop Lyrics"
    width: Math.min(760, Math.max(420, (Screen.desktopAvailableWidth > 0 ? Screen.desktopAvailableWidth : 1280) - 48))
    height: 102
    color: (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) ? "#060913" : "transparent"

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgMuted: isLight ? "#475569" : "#94A3B8"

    readonly property bool clickThroughLocked: (typeof trayController !== "undefined" && trayController)
        ? trayController.desktopLyricsLocked
        : false

    flags: Qt.Window
        | Qt.FramelessWindowHint
        | Qt.WindowStaysOnTopHint
        | (clickThroughLocked ? Qt.WindowTransparentForInput : 0)

    property var musicLoader
    property var currentTheme: null
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"

    property double smoothPosMs: musicLoader ? musicLoader.precisePositionMs : 0
    readonly property var lyricLines: (musicLoader && musicLoader.parsedLyrics) ? musicLoader.parsedLyrics : []
    readonly property int curIdx: (musicLoader && musicLoader.currentLyricIndex !== undefined) ? musicLoader.currentLyricIndex : -1
    readonly property var activeLine: (curIdx >= 0 && curIdx < lyricLines.length) ? lyricLines[curIdx] : null
    readonly property var nextLine: (curIdx + 1 >= 0 && curIdx + 1 < lyricLines.length) ? lyricLines[curIdx + 1] : null

    signal requestClose()
    signal requestRestoreMain()

    Component.onCompleted: {
        x = Math.max(24, Math.round((Screen.desktopAvailableWidth - width) / 2))
        y = Math.max(24, Screen.desktopAvailableHeight - height - 68)
    }

    onClosing: {
        if (typeof trayController !== "undefined" && trayController) {
            trayController.setDesktopLyricsVisible(false)
        }
    }

    onVisibleChanged: {
        if (visible && musicLoader) {
            smoothPosMs = musicLoader.precisePositionMs
        }
    }

    Connections {
        target: lyricBarWin.musicLoader ? lyricBarWin.musicLoader : null
        function onPositionChanged() {
            if (lyricBarWin.musicLoader) {
                lyricBarWin.smoothPosMs = lyricBarWin.musicLoader.precisePositionMs
            }
        }
        function onCurrentSongChanged() {
            if (lyricBarWin.musicLoader) {
                lyricBarWin.smoothPosMs = lyricBarWin.musicLoader.precisePositionMs
            }
        }
    }

    FrameAnimation {
        running: Boolean(lyricBarWin.visible && lyricBarWin.musicLoader && lyricBarWin.musicLoader.playing)
        onTriggered: {
            if (lyricBarWin.musicLoader) {
                lyricBarWin.smoothPosMs = lyricBarWin.musicLoader.precisePositionMs
            }
        }
    }

    Rectangle {
        id: barCard
        anchors.fill: parent
        anchors.margins: 6
        radius: 20
        clip: true
        color: lyricBarWin.isLight ? "#F2F4EFE4" : "#D8090F1E"
        border.width: 1.2
        border.color: clickThroughLocked
            ? Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.35)
            : Qt.rgba(accentCol.r, accentCol.g, accentCol.b, 0.65)

        gradient: Gradient {
            GradientStop { position: 0.0; color: lyricBarWin.isLight ? "#F5F5F2EB" : "#E60B1224" }
            GradientStop { position: 1.0; color: lyricBarWin.isLight ? "#EFEBE3D6" : "#DC050914" }
        }

        // Subtle top neon highlight line (inset so it never collides with border)
        Rectangle {
            anchors.top: parent.top
            anchors.topMargin: 2
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(80, parent.width * 0.42)
            height: 2
            radius: 1
            color: accentCol
            opacity: 0.65
        }

        // Drag surface when unlocked
        MouseArea {
            id: dragArea
            anchors.fill: parent
            enabled: !lyricBarWin.clickThroughLocked
            hoverEnabled: true
            property point dragOrigin: Qt.point(0, 0)
            onPressed: function(mouse) {
                dragOrigin = Qt.point(mouse.x, mouse.y)
            }
            onPositionChanged: function(mouse) {
                if (pressed) {
                    var sw = Screen.desktopAvailableWidth > 0 ? Screen.desktopAvailableWidth : 1920
                    var sh = Screen.desktopAvailableHeight > 0 ? Screen.desktopAvailableHeight : 1080
                    lyricBarWin.x = Math.max(0, Math.min(sw - lyricBarWin.width, lyricBarWin.x + (mouse.x - dragOrigin.x)))
                    lyricBarWin.y = Math.max(0, Math.min(sh - lyricBarWin.height, lyricBarWin.y + (mouse.y - dragOrigin.y)))
                }
            }
            onDoubleClicked: lyricBarWin.requestRestoreMain()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 12
            spacing: 12

            // Track badge pill (left)
            Rectangle {
                Layout.preferredWidth: 168
                Layout.preferredHeight: 62
                radius: 13
                color: lyricBarWin.isLight ? "#100F172A" : "#18ffffff"
                border.width: 1
                border.color: lyricBarWin.isLight ? "#200F172A" : "#22ffffff"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 5
                        Rectangle {
                            Layout.preferredWidth: 7
                            Layout.preferredHeight: 7
                            radius: 3.5
                            color: (musicLoader && musicLoader.playing) ? accentCol : "#64748B"
                        }
                        Text {
                            text: lyricBarWin.clickThroughLocked ? "DESKTOP LYRICS · LOCKED" : "DESKTOP LYRICS"
                            color: accentCol
                            font.family: "Segoe UI"
                            font.pixelSize: 8
                            font.weight: Font.Bold
                            font.letterSpacing: 0.6
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                    }

                    MarqueeText {
                        text: (musicLoader && musicLoader.currentTitle) ? musicLoader.currentTitle : "AURALIS"
                        color: lyricBarWin.fgPrimary
                        fontFamily: "Segoe UI"
                        fontPixelSize: 12
                        fontWeight: Font.DemiBold
                        active: Boolean(musicLoader && musicLoader.playing)
                        Layout.fillWidth: true
                    }

                    Text {
                        text: (musicLoader && musicLoader.currentArtist) ? musicLoader.currentArtist : "Ready"
                        color: lyricBarWin.fgMuted
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // Center Karaoke Lyric Display
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: 4

                    // Active Line (Word-by-word karaoke if available, else line-level)
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        clip: true

                        Row {
                            id: wordRow
                            anchors.centerIn: parent
                            spacing: 6
                            transformOrigin: Item.Center
                            scale: Math.min(1.0, (parent.width - 12) / Math.max(1, wordRow.implicitWidth))
                            visible: lyricBarWin.activeLine !== null
                                     && lyricBarWin.activeLine.hasWordSync === true
                                     && lyricBarWin.activeLine.words !== undefined
                                     && lyricBarWin.activeLine.words.length > 0

                            Repeater {
                                model: wordRow.visible ? lyricBarWin.activeLine.words : []
                                Text {
                                    readonly property bool isCurrent: lyricBarWin.smoothPosMs >= modelData.startMs
                                                                      && lyricBarWin.smoothPosMs <= modelData.endMs
                                    readonly property bool isPast: lyricBarWin.smoothPosMs > modelData.endMs
                                    text: modelData.text
                                    font.family: "Segoe UI"
                                    font.pixelSize: 20
                                    font.weight: isCurrent ? Font.Bold : Font.DemiBold
                                    color: isCurrent ? lyricBarWin.accentCol : (isPast ? lyricBarWin.fgPrimary : lyricBarWin.fgMuted)
                                    scale: isCurrent ? 1.06 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 90 } }
                                    Behavior on color { ColorAnimation { duration: 110 } }
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            visible: !wordRow.visible
                            text: (lyricBarWin.activeLine && lyricBarWin.activeLine.text && lyricBarWin.activeLine.text.trim().length > 0)
                                  ? lyricBarWin.activeLine.text
                                  : (lyricBarWin.lyricLines.length > 0
                                      ? (lyricBarWin.curIdx < 0 ? "♫ Nhạc dạo mở đầu — sắp vào lời..." : "♫ Đoạn nhạc dạo...")
                                      : ((musicLoader && musicLoader.currentTitle)
                                          ? (musicLoader.currentTitle + " — Instrumental / Unsynced")
                                          : "AURALIS Desktop Lyric Bar"))
                            color: lyricBarWin.activeLine ? lyricBarWin.fgPrimary : lyricBarWin.fgMuted
                            font.family: "Segoe UI"
                            font.pixelSize: 19
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }
                    }

                    // Next line preview
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: (lyricBarWin.nextLine && lyricBarWin.nextLine.text)
                              ? lyricBarWin.nextLine.text
                              : (lyricBarWin.clickThroughLocked ? "Click-through locked • Unlock from System Tray" : "Drag bar to position • Pin to lock click-through")
                        color: lyricBarWin.fgMuted
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            // Compact Hover/Control Strip (right)
            RowLayout {
                spacing: 4
                visible: !lyricBarWin.clickThroughLocked

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: prevLyricArea.containsMouse
                           ? (lyricBarWin.isLight ? "#200F172A" : "#28ffffff")
                           : (lyricBarWin.isLight ? "#100F172A" : "#14ffffff")
                    AppIcon { anchors.centerIn: parent; name: "prev"; size: 12; color: lyricBarWin.fgPrimary }
                    MouseArea {
                        id: prevLyricArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (musicLoader) musicLoader.previousMusic()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: lyricBarWin.isLight
                           ? (playLyricArea.containsMouse ? Qt.darker(accentCol, 1.08) : accentCol)
                           : Qt.rgba(accentCol.r, accentCol.g, accentCol.b, playLyricArea.containsMouse ? 0.36 : 0.24)
                    border.width: 1
                    border.color: accentCol
                    AppIcon {
                        anchors.centerIn: parent
                        name: (musicLoader && (musicLoader.playing || musicLoader.deckActive)) ? "pause" : "play"
                        size: 13
                        color: "#FFFFFF"
                    }
                    MouseArea {
                        id: playLyricArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (musicLoader) musicLoader.playPauseToggle()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: nextLyricArea.containsMouse
                           ? (lyricBarWin.isLight ? "#200F172A" : "#28ffffff")
                           : (lyricBarWin.isLight ? "#100F172A" : "#14ffffff")
                    AppIcon { anchors.centerIn: parent; name: "next"; size: 12; color: lyricBarWin.fgPrimary }
                    MouseArea {
                        id: nextLyricArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (musicLoader) musicLoader.nextMusic()
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: lockLyricArea.containsMouse ? "#30F59E0B" : (lyricBarWin.isLight ? "#100F172A" : "#14ffffff")
                    AppIcon { anchors.centerIn: parent; name: "pin"; size: 12; color: lyricBarWin.isLight ? "#D97706" : "#FCD34D" }
                    ToolTip.visible: lockLyricArea.containsMouse
                    ToolTip.text: "Lock Click-Through (unlock via Tray menu)"
                    MouseArea {
                        id: lockLyricArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (typeof trayController !== "undefined" && trayController) {
                                trayController.setDesktopLyricsLocked(true)
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeLyricArea.containsMouse ? "#38EF4444" : (lyricBarWin.isLight ? "#100F172A" : "#14ffffff")
                    AppIcon { anchors.centerIn: parent; name: "close"; size: 11; color: lyricBarWin.isLight ? "#DC2626" : "#FCA5A5" }
                    MouseArea {
                        id: closeLyricArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: lyricBarWin.requestClose()
                    }
                }
            }
        }
    }
}
