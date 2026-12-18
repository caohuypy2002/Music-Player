import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import CustomImage 1.0

Window {
    id: miniDock
    width: 496
    height: 72
    minimumWidth: 400
    maximumWidth: 640
    minimumHeight: 72
    maximumHeight: 72
    visible: false
    title: "AURALIS Mini Dock"
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"

    property var musicLoader: null
    property var currentTheme: null
    property bool positionedOnce: false

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentColor: (currentTheme && currentTheme.accent) ? currentTheme.accent : "#38bdf8"
    readonly property string lyricLine: (musicLoader && musicLoader.currentLyricLine && musicLoader.currentLyricLine.length > 0)
                                        ? musicLoader.currentLyricLine
                                        : ""
    readonly property bool hasSyncedLyric: lyricLine.length > 0

    signal requestRestoreMain()
    signal requestCloseDock()

    onClosing: (close) => {
        close.accepted = false
        miniDock.requestRestoreMain()
    }

    CustomImage {
        id: emptyMiniDockArt
        visible: false
        width: 0
        height: 0
    }

    onVisibleChanged: {
        if (visible && !positionedOnce) {
            positionedOnce = true
            var sw = Screen.desktopAvailableWidth > 0 ? Screen.desktopAvailableWidth : 1280
            var sh = Screen.desktopAvailableHeight > 0 ? Screen.desktopAvailableHeight : 800
            miniDock.x = Math.max(16, sw - miniDock.width - 24)
            miniDock.y = Math.max(16, sh - miniDock.height - 28)
        }
    }

    Rectangle {
        id: dockShell
        anchors.fill: parent
        anchors.margins: 2
        radius: 22
        color: miniDock.isLight ? "#F6F3EC" : "#ee090e17"
        border.width: 1.3
        border.color: Qt.rgba(miniDock.accentColor.r, miniDock.accentColor.g, miniDock.accentColor.b, miniDock.isLight ? 0.65 : 0.55)

        HoverHandler {
            id: dockHover
        }

        // Top subtle specular highlight
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.topMargin: 1
            height: 1
            color: miniDock.isLight ? "#40FFFFFF" : Qt.rgba(1, 1, 1, 0.22)
        }

        // Drag-to-move & double-click restore background layer
        MouseArea {
            id: dragArea
            anchors.fill: parent
            cursorShape: Qt.SizeAllCursor
            property real pressX: 0
            property real pressY: 0
            onPressed: (mouse) => {
                pressX = mouse.x
                pressY = mouse.y
            }
            onPositionChanged: (mouse) => {
                if (pressed) {
                    var sw = Screen.desktopAvailableWidth > 0 ? Screen.desktopAvailableWidth : 1280
                    var sh = Screen.desktopAvailableHeight > 0 ? Screen.desktopAvailableHeight : 800
                    var nx = miniDock.x + (mouse.x - pressX)
                    var ny = miniDock.y + (mouse.y - pressY)
                    miniDock.x = Math.max(-miniDock.width + 64, Math.min(sw - 64, nx))
                    miniDock.y = Math.max(0, Math.min(sh - 32, ny))
                }
            }
            onDoubleClicked: miniDock.requestRestoreMain()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10
            z: 2

            // Circular spinning Mini Cover / Vinyl Disc
            Item {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46
                Layout.alignment: Qt.AlignVCenter

                Rectangle {
                    id: spinningCoverWrap
                    anchors.fill: parent
                    radius: width / 2
                    color: "#0f172a"
                    border.color: miniDock.accentColor
                    border.width: 1.5
                    clip: true

                    CustomImage {
                        anchors.fill: parent
                        anchors.margins: 2
                        circular: true
                        pixmap: miniDock.musicLoader ? miniDock.musicLoader.albumArt : emptyMiniDockArt.pixmap
                    }

                    // Center spindle pinhole
                    Rectangle {
                        anchors.centerIn: parent
                        width: 8
                        height: 8
                        radius: 4
                        color: "#0b0f17"
                        border.color: miniDock.accentColor
                        border.width: 1
                    }

                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: 9000
                        loops: Animation.Infinite
                        running: miniDock.visible && miniDock.musicLoader && miniDock.musicLoader.deckActive
                    }
                }
            }

            // Track Metadata & Live Active Lyric Line
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    MarqueeText {
                        text: (miniDock.musicLoader && miniDock.musicLoader.currentTitle)
                              ? miniDock.musicLoader.currentTitle
                              : "No Track Selected"
                        color: miniDock.isLight ? "#0F172A" : "#f8fafc"
                        fontPixelSize: 12
                        fontBold: true
                        active: Boolean(miniDock.musicLoader && miniDock.musicLoader.playing) || dockHover.hovered
                        Layout.maximumWidth: 155
                        Layout.preferredWidth: Math.min(155, implicitWidth)
                    }

                    Text {
                        text: (miniDock.musicLoader && miniDock.musicLoader.currentArtist)
                              ? ("• " + miniDock.musicLoader.currentArtist)
                              : ""
                        color: miniDock.isLight ? "#475569" : "#94a3b8"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                // Live 1-line Lyric Strip
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: miniDock.hasSyncedLyric ? miniDock.accentColor : "#64748b"
                        Layout.alignment: Qt.AlignVCenter
                        opacity: (miniDock.musicLoader && miniDock.musicLoader.playing) ? 1.0 : 0.45
                    }

                    Text {
                        id: miniLyricText
                        Layout.fillWidth: true
                        text: miniDock.hasSyncedLyric
                              ? miniDock.lyricLine
                              : ((miniDock.musicLoader && miniDock.musicLoader.playing)
                                 ? "Instrumental / Waiting for vocal..."
                                 : "Paused — Double-click to open player")
                        color: miniDock.hasSyncedLyric ? miniDock.accentColor : (miniDock.isLight ? "#475569" : "#94a3b8")
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: miniDock.hasSyncedLyric
                        elide: Text.ElideRight
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }
                }
            }

            // Compact Playback, Favorite & Window Controls
            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                // Quick Favorite Toggle
                Rectangle {
                    id: dockFavBtn
                    readonly property bool isFav: (miniDock.musicLoader && miniDock.musicLoader.isCurrentFavorite) ? true : false
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 13
                    color: dockFavBtn.isFav
                           ? Qt.rgba(0.96, 0.25, 0.37, 0.22)
                           : (favDockMa.containsMouse ? (miniDock.isLight ? "#180F172A" : "#24FFFFFF") : "transparent")
                    border.color: dockFavBtn.isFav ? "#FB7185" : "transparent"
                    border.width: 1
                    AppIcon {
                        anchors.centerIn: parent
                        name: dockFavBtn.isFav ? "heartFilled" : "heart"
                        size: 12
                        color: dockFavBtn.isFav ? "#FB7185" : (miniDock.isLight ? "#475569" : "#94A3B8")
                    }
                    MouseArea {
                        id: favDockMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (miniDock.musicLoader) miniDock.musicLoader.toggleCurrentFavorite() }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: prevDockMa.containsMouse
                           ? (miniDock.isLight ? "#200F172A" : "#24FFFFFF")
                           : (miniDock.isLight ? "#120F172A" : "#12FFFFFF")
                    AppIcon { anchors.centerIn: parent; name: "prev"; size: 12; color: miniDock.isLight ? "#0F172A" : "#F1F5F9" }
                    MouseArea {
                        id: prevDockMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (miniDock.musicLoader) miniDock.musicLoader.previousMusic() }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: miniDock.isLight
                           ? (playHover.containsMouse ? Qt.darker(miniDock.accentColor, 1.08) : miniDock.accentColor)
                           : (playHover.containsMouse
                              ? Qt.rgba(miniDock.accentColor.r, miniDock.accentColor.g, miniDock.accentColor.b, 0.36)
                              : Qt.rgba(miniDock.accentColor.r, miniDock.accentColor.g, miniDock.accentColor.b, 0.22))
                    border.color: miniDock.accentColor
                    border.width: 1

                    AppIcon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: (miniDock.musicLoader && miniDock.musicLoader.deckActive) ? 0 : 1
                        name: (miniDock.musicLoader && miniDock.musicLoader.deckActive) ? "pause" : "play"
                        size: 14
                        color: miniDock.isLight ? "#FFFFFF" : "#F8FAFC"
                    }

                    MouseArea {
                        id: playHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (miniDock.musicLoader) miniDock.musicLoader.playPauseToggle() }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: nextDockMa.containsMouse
                           ? (miniDock.isLight ? "#200F172A" : "#24FFFFFF")
                           : (miniDock.isLight ? "#120F172A" : "#12FFFFFF")
                    AppIcon { anchors.centerIn: parent; name: "next"; size: 12; color: miniDock.isLight ? "#0F172A" : "#F1F5F9" }
                    MouseArea {
                        id: nextDockMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { if (miniDock.musicLoader) miniDock.musicLoader.nextMusic() }
                    }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 18; color: miniDock.isLight ? "#240F172A" : "#28FFFFFF" }

                // Restore Main Window button
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 13
                    color: restoreArea.containsMouse
                           ? (miniDock.isLight ? "#220F172A" : "#28FFFFFF")
                           : (miniDock.isLight ? "#120F172A" : "#12FFFFFF")
                    border.color: restoreArea.containsMouse ? miniDock.accentColor : (miniDock.isLight ? "#260F172A" : "#25FFFFFF")
                    border.width: 1

                    AppIcon {
                        anchors.centerIn: parent
                        name: "popout"
                        size: 12
                        color: restoreArea.containsMouse ? miniDock.accentColor : (miniDock.isLight ? "#0F172A" : "#E2E8F0")
                    }

                    MouseArea {
                        id: restoreArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: miniDock.requestRestoreMain()
                    }
                }

                // Close Mini Dock button (returns to Main Window so user isn't lost)
                Rectangle {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    radius: 13
                    color: closeDockArea.containsMouse ? "#45EF4444" : "transparent"

                    AppIcon {
                        anchors.centerIn: parent
                        name: "close"
                        size: 11
                        color: closeDockArea.containsMouse ? "#EF4444" : (miniDock.isLight ? "#475569" : "#94A3B8")
                    }

                    MouseArea {
                        id: closeDockArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: miniDock.requestCloseDock()
                    }
                }
            }
        }

        // Interactive Hover-Expand Bottom Playback Seek Bar (2px idle -> 5px interactive)
        Item {
            id: dockProgressHost
            readonly property bool expanded: dockHover.hovered || dockSeekMa.containsMouse || dockSeekMa.pressed
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            height: 12
            z: 4

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: dockProgressHost.expanded ? 3 : 2
                height: dockProgressHost.expanded ? 5 : 2
                radius: height / 2
                color: miniDock.isLight ? "#200F172A" : "#22FFFFFF"
                Behavior on height { NumberAnimation { duration: 120 } }

                Rectangle {
                    readonly property real frac: (miniDock.musicLoader && miniDock.musicLoader.duration > 0)
                                                 ? Math.max(0.0, Math.min(1.0, miniDock.musicLoader.position / miniDock.musicLoader.duration))
                                                 : 0.0
                    width: parent.width * frac
                    height: parent.height
                    radius: height / 2
                    color: miniDock.accentColor
                }
            }

            MouseArea {
                id: dockSeekMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function seekToX(mx) {
                    if (!miniDock.musicLoader || miniDock.musicLoader.duration <= 0) return
                    var ratio = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                    miniDock.musicLoader.setPosition(Math.round(ratio * miniDock.musicLoader.duration))
                }
                onPressed: (mouse) => seekToX(mouse.x)
                onPositionChanged: (mouse) => { if (pressed) seekToX(mouse.x) }
            }
        }
    }
}
