import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts

Item {
    id: consoleRoot

    property var musicLoader
    property var currentTheme
    property color accentColor: currentTheme ? currentTheme.accent : "#38bdf8"
    property Item backdropSource: null
    property real layoutWidth: width
    property bool liveRefreshAllowed: true
    readonly property color accentOnText: (accentColor.r * 0.299 + accentColor.g * 0.587 + accentColor.b * 0.114) > 0.58 ? "#060911" : "#FFFFFF"

    signal requestOpenLyrics()
    signal requestKaraokeSing()
    signal requestOpenEqualizer(int tabIndex)
    signal requestOpenPlaylist(int tabIndex)
    signal requestOpenSongInfo(int tabIndex)
    signal requestAddMenu(var anchorItem)
    signal requestMoreMenu(var anchorItem)
    signal requestProgressDragChanged(bool dragging)
    signal requestSeekCommitted(real posMs)

    readonly property bool isPlaying: musicLoader ? musicLoader.deckActive : false
    readonly property bool isFav: (musicLoader && musicLoader.playlist.length > 0 && musicLoader.isCurrentFavorite) ? true : false
    readonly property int repMode: musicLoader ? musicLoader.repeatMode : 0
    readonly property bool isShuffling: musicLoader ? musicLoader.isShuffle : false
    readonly property bool isMuted: musicLoader ? musicLoader.muted : false
    readonly property real volumeVal: musicLoader ? musicLoader.volume : 0.7
    readonly property var dsp: musicLoader ? musicLoader.dspEngine : null
    property bool showMiniSpectrum: false
    property bool soundLabOpen: false
    readonly property var hotCueColors: ["#38BDF8", "#F43F5E", "#A855F7", "#22C55E"]
    readonly property var hotCues: (musicLoader && musicLoader.hotCues) ? musicLoader.hotCues : [-1, -1, -1, -1]
    readonly property int labMode: musicLoader ? musicLoader.soundLabMode : 0
    readonly property real playbackRateVal: musicLoader ? musicLoader.playbackRate : 1.0
    readonly property real reverbVal: dsp ? dsp.reverbLevel : 0.0
    readonly property bool keylockVal: dsp ? dsp.keylockEnabled : true
    readonly property var nearbyLyrics: (musicLoader && musicLoader.nearbyLyricLines) ? musicLoader.nearbyLyricLines : []
    readonly property string liveLyric: (musicLoader && musicLoader.currentLyricLine.length > 0)
                                        ? musicLoader.currentLyricLine
                                        : "Chạm để mở màn hình lời đồng bộ"

    function toggleMute() {
        if (!musicLoader) return
        musicLoader.setMuted(!musicLoader.muted)
    }

    function fmtTime(ms) {
        var totalSec = Math.max(0, Math.floor((ms || 0) / 1000))
        var m = Math.floor(totalSec / 60)
        var s = totalSec % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#475569" : "#94A3B8"
    readonly property color fgMuted: isLight ? "#64748B" : "#64748B"
    readonly property color glassFill: isLight ? "#140F172A" : "#12FFFFFF"
    readonly property color glassHover: isLight ? "#220F172A" : "#24FFFFFF"
    readonly property color glassBorder: isLight ? "#280F172A" : "#22FFFFFF"

    readonly property bool compactVert: consoleRoot.height < 560

    FrostedSurface {
        anchors.fill: parent
        radius: 20
        tintColor: consoleRoot.isLight ? "#F2EFE8" : "#0B101D"
        tintOpacity: consoleRoot.isLight ? 0.78 : 0.72
        borderColor: consoleRoot.isLight ? "#320F172A" : "#24FFFFFF"
        backdropSource: consoleRoot.backdropSource
        liveRefreshAllowed: consoleRoot.liveRefreshAllowed
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: consoleRoot.compactVert ? 16 : 22
        spacing: consoleRoot.compactVert ? 8 : 13

        // 1. Track Metadata Header & Quick Favorite
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                // Track Codec & Active Source Chip (1-click Bit-Exact Direct reset when DSP is active)
                RowLayout {
                    spacing: 8
                    Rectangle {
                        id: audioPathBadge
                        Layout.preferredHeight: 20
                        Layout.preferredWidth: codecTxt.implicitWidth + 14
                        radius: 6
                        property bool dspActive: !!(consoleRoot.dsp && consoleRoot.dsp.enabled && consoleRoot.dsp.masterRoutingActive)
                        color: badgeMa.containsMouse && dspActive
                            ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.28)
                            : Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.16)
                        border.color: badgeMa.containsMouse && dspActive
                            ? consoleRoot.accentColor
                            : Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.45)
                        border.width: 1
                        Behavior on border.color { ColorAnimation { duration: 140 } }
                        Text {
                            id: codecTxt
                            anchors.centerIn: parent
                            text: {
                                if (!consoleRoot.dsp) return "DIRECT AUDIO"
                                if (!consoleRoot.dsp.enabled) return "DSP BYPASSED"
                                return consoleRoot.dsp.masterRoutingActive ? "DSP STUDIO 32-BIT" : "BIT-EXACT DIRECT"
                            }
                            color: consoleRoot.accentColor
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: badgeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: audioPathBadge.dspActive ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (audioPathBadge.dspActive && consoleRoot.musicLoader)
                                    consoleRoot.musicLoader.applyVibeScene(3)
                            }
                            Controls.ToolTip.visible: containsMouse
                            Controls.ToolTip.delay: 350
                            Controls.ToolTip.text: audioPathBadge.dspActive
                                ? "Nhấn để tắt toàn bộ hiệu ứng về Bit-Exact Direct (âm thanh nguyên bản 100%)"
                                : "Đang phát âm thanh nguyên bản 100% (Bit-Exact Direct)"
                        }
                    }

                    Text {
                        text: {
                            if (!consoleRoot.musicLoader || consoleRoot.musicLoader.playlist.length === 0) return "0 / 0"
                            return (consoleRoot.musicLoader.currentIndex + 1) + " / " + consoleRoot.musicLoader.playlist.length
                        }
                        color: "#64748B"
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                    }
                }

                MarqueeText {
                    Layout.fillWidth: true
                    text: (consoleRoot.musicLoader && consoleRoot.musicLoader.currentTitle !== "")
                          ? consoleRoot.musicLoader.currentTitle
                          : "Chưa chọn bài hát"
                    color: consoleRoot.fgPrimary
                    fontFamily: "Segoe UI"
                    fontPixelSize: consoleRoot.layoutWidth < 340 ? 18 : 21
                    fontWeight: Font.DemiBold
                    active: Boolean(consoleRoot.musicLoader && consoleRoot.musicLoader.playing) || consoleTitleHover.hovered
                    HoverHandler { id: consoleTitleHover }
                }

                Text {
                    Layout.fillWidth: true
                    text: {
                        if (!consoleRoot.musicLoader) return ""
                        var a = consoleRoot.musicLoader.currentArtist || "Unknown Artist"
                        var alb = consoleRoot.musicLoader.currentAlbum || ""
                        return (alb.length > 0 && alb !== "-") ? (a + "  •  " + alb) : a
                    }
                    color: consoleRoot.fgSecondary
                    font.family: "Segoe UI"
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }

            // Favorite Heart Button
            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 19
                color: favMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                border.color: consoleRoot.isFav ? "#FB7185" : consoleRoot.glassBorder
                border.width: 1
                Behavior on color { ColorAnimation { duration: 140 } }

                AppIcon {
                    anchors.centerIn: parent
                    name: consoleRoot.isFav ? "heartFilled" : "heart"
                    size: 18
                    color: consoleRoot.isFav ? "#FB7185" : consoleRoot.fgSecondary
                }

                MouseArea {
                    id: favMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.toggleCurrentFavorite()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: consoleRoot.isFav ? "Bỏ yêu thích bài hát (F)" : "Thêm vào bài hát yêu thích (F)"
                }
            }
        }

        // 2. Smooth Sub-Pixel Interactive Progress Bar & Timestamps
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6

            ProgressBar {
                id: trackProgress
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                musicLoader: consoleRoot.musicLoader
                accentColor: consoleRoot.accentColor
                isLight: consoleRoot.isLight
                onDraggingChanged: consoleRoot.requestProgressDragChanged(dragging)
                onSeekCommitted: (posMs) => consoleRoot.requestSeekCommitted(posMs)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: consoleRoot.fmtTime(consoleRoot.musicLoader ? consoleRoot.musicLoader.precisePositionMs : 0)
                    color: consoleRoot.fgSecondary
                    font.family: "Cascadia Mono"
                    font.pixelSize: 11
                }

                // 1-Click Jump to Chorus (Smart Song Map)
                Rectangle {
                    visible: Boolean(consoleRoot.musicLoader && consoleRoot.musicLoader.chorusPositionMs > 0)
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: chorusRow.implicitWidth + 10
                    radius: 10
                    color: chorusMa.containsMouse
                           ? Qt.rgba(251/255, 191/255, 36/255, 0.28)
                           : Qt.rgba(251/255, 191/255, 36/255, 0.14)
                    border.color: chorusMa.containsMouse ? "#FBBF24" : "#60FBBF24"
                    border.width: 1

                    Row {
                        id: chorusRow
                        anchors.centerIn: parent
                        spacing: 3
                        AppIcon { name: "bolt"; size: 9; color: "#FBBF24"; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: consoleRoot.width >= 340 ? "Điệp khúc" : "Đ.Khúc"
                            color: consoleRoot.isLight ? "#B45309" : "#FDE68A"
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    MouseArea {
                        id: chorusMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (consoleRoot.musicLoader && consoleRoot.musicLoader.jumpToChorus()) {
                                consoleRoot.requestSeekCommitted(consoleRoot.musicLoader.chorusPositionMs)
                            }
                        }
                        Controls.ToolTip.visible: containsMouse
                        Controls.ToolTip.delay: 400
                        Controls.ToolTip.text: "Nhảy thẳng tới Điệp khúc ("
                            + consoleRoot.fmtTime(consoleRoot.musicLoader ? consoleRoot.musicLoader.chorusPositionMs : 0) + ") (J)"
                    }
                }

                // 4 Compact DJ Hot Cue Pads (Left-click: set/jump, Right-click: clear)
                Row {
                    spacing: 3
                    visible: consoleRoot.musicLoader !== null
                    Repeater {
                        model: 4
                        delegate: Rectangle {
                            required property int index
                            readonly property real cueMs: (consoleRoot.hotCues && index < consoleRoot.hotCues.length)
                                                          ? Number(consoleRoot.hotCues[index]) : -1
                            readonly property bool isSet: cueMs >= 0
                            readonly property color cueCol: consoleRoot.hotCueColors[index]
                            width: 19
                            height: 19
                            radius: 5
                            color: isSet ? Qt.rgba(cueCol.r, cueCol.g, cueCol.b, cueMa.containsMouse ? 0.38 : 0.24)
                                         : (cueMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill)
                            border.color: isSet ? cueCol : (cueMa.containsMouse ? cueCol : consoleRoot.glassBorder)
                            border.width: 1

                            Rectangle {
                                visible: isSet
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: 2
                                width: 4
                                height: 4
                                radius: 2
                                color: cueCol
                            }

                            Text {
                                anchors.centerIn: parent
                                text: String(index + 1)
                                color: isSet ? (consoleRoot.isLight ? consoleRoot.fgPrimary : "#FFFFFF") : consoleRoot.fgSecondary
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                            }
                            MouseArea {
                                id: cueMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: (mouse) => {
                                    if (!consoleRoot.musicLoader) return
                                    if (mouse.button === Qt.RightButton) {
                                        consoleRoot.musicLoader.clearHotCue(index)
                                    } else {
                                        consoleRoot.musicLoader.triggerHotCue(index)
                                    }
                                }
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 180
                                Controls.ToolTip.text: isSet
                                    ? ("Hot Cue " + (index + 1) + " · " + consoleRoot.fmtTime(cueMs)
                                       + "\nNhấp trái / phím " + (index + 1) + ": Nhảy tới • Nhấp phải / Shift+" + (index + 1) + ": Xóa")
                                    : ("Hot Cue " + (index + 1) + " (trống)\nNhấp trái / phím " + (index + 1) + ": Ghim mốc hiện tại")
                            }
                        }
                    }
                }

                Item { Layout.fillWidth: true }
                Text {
                    text: (consoleRoot.musicLoader && consoleRoot.musicLoader.loopStartMs >= 0)
                          ? ("A-B: " + consoleRoot.fmtTime(consoleRoot.musicLoader.loopStartMs)
                             + (consoleRoot.musicLoader.loopEndMs >= 0 ? (" → " + consoleRoot.fmtTime(consoleRoot.musicLoader.loopEndMs)) : " → …"))
                          : ""
                    visible: text.length > 0
                    color: consoleRoot.accentColor
                    font.family: "Cascadia Mono"
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    text: consoleRoot.fmtTime(consoleRoot.musicLoader ? consoleRoot.musicLoader.duration : 0)
                    color: consoleRoot.fgMuted
                    font.family: "Cascadia Mono"
                    font.pixelSize: 11
                }
            }
        }

        // 3. Flagship Transport Controls
        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            spacing: consoleRoot.width < 290 ? 8 : 16

            // Shuffle
            Rectangle {
                Layout.preferredWidth: consoleRoot.width < 290 ? 32 : 38
                Layout.preferredHeight: Layout.preferredWidth
                radius: Layout.preferredWidth / 2
                color: shufMa.containsMouse ? consoleRoot.glassHover : "transparent"
                border.color: consoleRoot.isShuffling ? consoleRoot.accentColor : "transparent"
                border.width: 1
                AppIcon {
                    anchors.centerIn: parent
                    name: "shuffle"
                    size: 17
                    color: consoleRoot.isShuffling ? consoleRoot.accentColor : consoleRoot.fgSecondary
                }
                MouseArea {
                    id: shufMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.setShuffle(!consoleRoot.isShuffling)
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: (consoleRoot.isShuffling ? "Tắt phát ngẫu nhiên" : "Bật phát ngẫu nhiên") + " (S)"
                }
            }

            // Previous
            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 42
                radius: 21
                color: prevMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                scale: prevMa.pressed ? 0.92 : 1.0
                Behavior on scale { NumberAnimation { duration: 100 } }
                AppIcon { anchors.centerIn: parent; name: "prev"; size: 18; color: consoleRoot.fgPrimary }
                MouseArea {
                    id: prevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.previousMusic()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: "Bài trước (←)"
                }
            }

            // Hero Play / Pause Morph Capsule
            Rectangle {
                Layout.preferredWidth: consoleRoot.compactVert ? 54 : 60
                Layout.preferredHeight: consoleRoot.compactVert ? 54 : 60
                radius: consoleRoot.compactVert ? 27 : 30
                scale: playMa.pressed ? 0.93 : (playMa.containsMouse ? 1.04 : 1.0)
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.lighter(consoleRoot.accentColor, 1.18) }
                    GradientStop { position: 1.0; color: Qt.darker(consoleRoot.accentColor, 1.15) }
                }
                border.color: "#55FFFFFF"
                border.width: 1

                AppIcon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: consoleRoot.isPlaying ? 0 : 1
                    name: consoleRoot.isPlaying ? "pause" : "play"
                    size: 23
                    color: consoleRoot.accentOnText
                }

                MouseArea {
                    id: playMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.playPauseToggle()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: (consoleRoot.isPlaying ? "Tạm dừng" : "Phát nhạc") + " (Space)"
                }
            }

            // Next
            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 42
                radius: 21
                color: nextMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                scale: nextMa.pressed ? 0.92 : 1.0
                Behavior on scale { NumberAnimation { duration: 100 } }
                AppIcon { anchors.centerIn: parent; name: "next"; size: 18; color: consoleRoot.fgPrimary }
                MouseArea {
                    id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.nextMusic()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: "Bài tiếp theo (→)"
                }
            }

            // Repeat
            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 19
                color: repMa.containsMouse ? consoleRoot.glassHover : "transparent"
                border.color: consoleRoot.repMode > 0 ? consoleRoot.accentColor : "transparent"
                border.width: 1
                AppIcon {
                    anchors.centerIn: parent
                    name: consoleRoot.repMode === 2 ? "repeatOne" : "repeat"
                    size: 17
                    color: consoleRoot.repMode > 0 ? consoleRoot.accentColor : consoleRoot.fgSecondary
                }
                MouseArea {
                    id: repMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.cycleRepeatMode()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: (consoleRoot.repMode === 2 ? "Chế độ lặp: Lặp 1 bài" : (consoleRoot.repMode === 1 ? "Chế độ lặp: Lặp danh sách" : "Chế độ lặp: Tắt")) + " (R)"
                }
            }
        }

        // 4. Volume Capsule & Quick Action Pills
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 15
                color: muteMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                AppIcon {
                    anchors.centerIn: parent
                    name: (consoleRoot.isMuted || consoleRoot.volumeVal <= 0.01)
                          ? "volumeMute"
                          : (consoleRoot.volumeVal < 0.45 ? "volumeLow" : "volumeHigh")
                    size: 15
                    color: consoleRoot.isMuted ? "#FB7185" : consoleRoot.fgPrimary
                }
                MouseArea {
                    id: muteMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: consoleRoot.toggleMute()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: (consoleRoot.isMuted ? "Bật lại tiếng" : "Tắt tiếng") + " (M)"
                }
            }

            // Always-Visible Sleek Horizontal Volume Slider Capsule
            Item {
                id: volSliderBox
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                Layout.minimumWidth: 80

                readonly property real normVol: consoleRoot.isMuted ? 0.0 : Math.max(0.0, Math.min(1.0, consoleRoot.volumeVal))

                Rectangle {
                    id: volTrack
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: volPctText.left
                    anchors.rightMargin: 8
                    height: volDragArea.pressed || volDragArea.containsMouse ? 6 : 4
                    radius: height / 2
                    color: consoleRoot.isLight ? "#280F172A" : "#22FFFFFF"
                    Behavior on height { NumberAnimation { duration: 100 } }

                    Rectangle {
                        width: parent.width * volSliderBox.normVol
                        height: parent.height
                        radius: height / 2
                        color: consoleRoot.isMuted ? "#FB7185" : consoleRoot.accentColor
                    }

                    Rectangle {
                        width: 12; height: 12; radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width, parent.width * volSliderBox.normVol - width / 2))
                        color: "#F8FAFC"
                        border.color: consoleRoot.isMuted ? "#FB7185" : consoleRoot.accentColor
                        border.width: 2
                        scale: volDragArea.pressed ? 1.18 : (volDragArea.containsMouse ? 1.08 : 0.85)
                        opacity: (volDragArea.containsMouse || volDragArea.pressed) ? 1.0 : 0.88
                        Behavior on scale { NumberAnimation { duration: 100 } }
                    }

                    MouseArea {
                        id: volDragArea
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        function updateFromMouse(mx) {
                            if (!consoleRoot.musicLoader || volTrack.width <= 0) return
                            var localX = mx - 8
                            var v = Math.max(0.0, Math.min(1.0, localX / volTrack.width))
                            if (consoleRoot.musicLoader.muted && v > 0.01) consoleRoot.musicLoader.setMuted(false)
                            consoleRoot.musicLoader.setVolume(v)
                        }
                        onPressed: (mouse) => updateFromMouse(mouse.x)
                        onPositionChanged: (mouse) => { if (pressed) updateFromMouse(mouse.x) }
                        onWheel: (wheel) => {
                            if (!consoleRoot.musicLoader) return
                            var step = (wheel.angleDelta.y > 0) ? 0.04 : -0.04
                            var nextVol = Math.max(0.0, Math.min(1.0, consoleRoot.volumeVal + step))
                            if (consoleRoot.musicLoader.muted && nextVol > 0.01) consoleRoot.musicLoader.setMuted(false)
                            consoleRoot.musicLoader.setVolume(nextVol)
                        }
                    }
                }

                Text {
                    id: volPctText
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34
                    horizontalAlignment: Text.AlignRight
                    text: consoleRoot.isMuted ? "MUTE" : (Math.round(consoleRoot.volumeVal * 100) + "%")
                    color: consoleRoot.isMuted ? "#FB7185" : consoleRoot.fgSecondary
                    font.family: "Cascadia Mono"
                    font.pixelSize: 10
                }
            }

            Rectangle {
                id: addBtn
                Layout.preferredHeight: 28
                Layout.preferredWidth: addRow.implicitWidth + 14
                radius: 8
                color: addMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                border.color: consoleRoot.glassBorder
                border.width: 1
                RowLayout {
                    id: addRow; anchors.centerIn: parent; spacing: 4
                    AppIcon { name: "plus"; size: 12; color: consoleRoot.fgPrimary }
                    Text { text: "Thêm"; color: consoleRoot.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11 }
                }
                MouseArea {
                    id: addMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: consoleRoot.requestAddMenu(addBtn)
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: "Thêm tệp nhạc hoặc thư mục nhạc"
                }
            }

            Rectangle {
                id: infoBtn
                Layout.preferredHeight: 28
                Layout.preferredWidth: infoRow.implicitWidth + 14
                radius: 8
                color: infoMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                border.color: consoleRoot.glassBorder
                border.width: 1
                RowLayout {
                    id: infoRow; anchors.centerIn: parent; spacing: 4
                    AppIcon { name: "info"; size: 12; color: consoleRoot.fgSecondary }
                    Text { text: "Chi tiết"; color: consoleRoot.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11 }
                }
                MouseArea {
                    id: infoMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: consoleRoot.requestOpenSongInfo(0)
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: "Xem chi tiết bài hát, thông số & chỉnh sửa lời"
                }
            }

            Rectangle {
                id: moreBtn
                Layout.preferredHeight: 28
                Layout.preferredWidth: 28
                radius: 8
                color: moreMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill
                border.color: consoleRoot.glassBorder
                border.width: 1
                AppIcon { anchors.centerIn: parent; name: "more"; size: 14; color: consoleRoot.fgPrimary }
                MouseArea {
                    id: moreMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: consoleRoot.requestMoreMenu(moreBtn)
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: "Tùy chọn mở rộng (AI Studio Master, đầu phát, tiện ích)"
                }
            }
        }

        // 4.5 Everyday 1-Click Karaoke & Mood Strip (Zero-Jargon Casual Shortcuts)
        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            visible: consoleRoot.height >= 430

            readonly property int activeScene: (consoleRoot.musicLoader && consoleRoot.musicLoader.activeSceneIndex !== undefined)
                                               ? consoleRoot.musicLoader.activeSceneIndex : -1
            readonly property bool karaokeOn: Boolean(consoleRoot.musicLoader && consoleRoot.musicLoader.karaokeSingActive)
            readonly property bool karaokeAiOn: Boolean(consoleRoot.musicLoader && consoleRoot.musicLoader.karaokeAiStemActive)

            // Prominent 1-Click Karaoke Sing Toggle
            Rectangle {
                id: karaBtnBox
                Layout.preferredHeight: 28
                Layout.preferredWidth: karaBtnRow.implicitWidth + 16
                Layout.minimumWidth: karaBtnRow.implicitWidth + 16
                radius: 14
                color: parent.karaokeOn
                       ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.28)
                       : (karaMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill)
                border.color: parent.karaokeOn ? consoleRoot.accentColor : consoleRoot.glassBorder
                border.width: 1

                RowLayout {
                    id: karaBtnRow
                    anchors.centerIn: parent
                    spacing: 4
                    AppIcon {
                        name: "mic"
                        size: 12
                        color: (consoleRoot.musicLoader && consoleRoot.musicLoader.karaokeSingActive)
                               ? (consoleRoot.isLight ? consoleRoot.accentColor : Qt.lighter(consoleRoot.accentColor, 1.4))
                               : consoleRoot.fgPrimary
                    }
                    Text {
                        text: {
                            if (!consoleRoot.musicLoader || !consoleRoot.musicLoader.karaokeSingActive) return "Karaoke"
                            if (consoleRoot.musicLoader.karaokeAiStemActive) return "AI Beat"
                            if (consoleRoot.musicLoader.karaokeAiProcessing) return "AI GPU..."
                            return "Karaoke ON"
                        }
                        color: (consoleRoot.musicLoader && consoleRoot.musicLoader.karaokeSingActive)
                               ? (consoleRoot.isLight ? consoleRoot.accentColor : Qt.lighter(consoleRoot.accentColor, 1.4))
                               : consoleRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                MouseArea {
                    id: karaMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: consoleRoot.requestKaraokeSing()
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: (consoleRoot.musicLoader && consoleRoot.musicLoader.karaokeSingActive)
                        ? "Tắt chế độ hát Karaoke & khôi phục giọng gốc"
                        : "Bật Karaoke 1 chạm (tách giọng tức thì DSP / Beat AI)"
                }
            }

            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 16; color: consoleRoot.glassBorder }

            // 4 Quick Mood Pills: Mưa | Đêm | Sôi động | Gốc
            Repeater {
                model: [
                    { icon: "rain", label: "Mưa", scene: 0, tip: "Ngữ cảnh Mưa: Băng ấm + Tiếng mưa thư giãn" },
                    { icon: "flame", label: "Đêm", scene: 1, tip: "Ngữ cảnh Đêm: Đèn 12AX7 ấm + Lửa trại khuya" },
                    { icon: "bolt", label: "Sôi động", scene: 4, tip: "Ngữ cảnh Sôi động: Tăng Bass & độ nảy tiết tấu" },
                    { icon: "sparkles", label: "Gốc", scene: 3, tip: "Khôi phục âm thanh gốc Bit-Exact" }
                ]

                delegate: Rectangle {
                    required property var modelData
                    readonly property bool active: (consoleRoot.musicLoader && consoleRoot.musicLoader.activeSceneIndex === modelData.scene)
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    Layout.minimumWidth: 38
                    radius: 14
                    color: active
                           ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.22)
                           : (moodMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill)
                    border.color: active ? consoleRoot.accentColor : consoleRoot.glassBorder
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 3
                        Item { Layout.fillWidth: true }
                        AppIcon {
                            name: modelData.icon
                            size: 11
                            color: parent.parent.active ? (consoleRoot.isLight ? consoleRoot.accentColor : Qt.lighter(consoleRoot.accentColor, 1.4)) : consoleRoot.fgSecondary
                        }
                        Text {
                            visible: consoleRoot.width >= 360 || parent.parent.active
                            text: modelData.label
                            color: parent.parent.active ? consoleRoot.fgPrimary : consoleRoot.fgSecondary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: parent.parent.active
                            elide: Text.ElideRight
                            Layout.maximumWidth: Math.max(24, parent.width - 18)
                        }
                        Item { Layout.fillWidth: true }
                    }

                    MouseArea {
                        id: moodMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.applyVibeScene(modelData.scene)
                        Controls.ToolTip.visible: containsMouse
                        Controls.ToolTip.delay: 400
                        Controls.ToolTip.text: modelData.tip
                    }
                }
            }

            // Sound Transform Lab Toggle Pill (Slowed+Reverb / Nightcore / Lo-Fi / Car)
            Rectangle {
                readonly property bool labActive: consoleRoot.soundLabOpen || consoleRoot.labMode > 0 || consoleRoot.reverbVal > 0.02
                Layout.preferredHeight: 28
                Layout.preferredWidth: labBtnRow.implicitWidth + 12
                radius: 14
                color: labActive
                       ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.25)
                       : (labBtnMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill)
                border.color: labActive ? consoleRoot.accentColor : consoleRoot.glassBorder
                border.width: 1

                Row {
                    id: labBtnRow
                    anchors.centerIn: parent
                    spacing: 4
                    AppIcon {
                        name: "hud"
                        size: 11
                        color: parent.parent.labActive ? (consoleRoot.isLight ? consoleRoot.accentColor : Qt.lighter(consoleRoot.accentColor, 1.4)) : consoleRoot.fgSecondary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Text {
                        text: consoleRoot.labMode === 1 ? "Slowed"
                              : (consoleRoot.labMode === 2 ? "Night"
                              : (consoleRoot.labMode === 3 ? "Lo-Fi"
                              : (consoleRoot.labMode === 4 ? "Car" : "Lab")))
                        color: parent.parent.labActive ? consoleRoot.fgPrimary : consoleRoot.fgSecondary
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    id: labBtnMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: consoleRoot.soundLabOpen = !consoleRoot.soundLabOpen
                    Controls.ToolTip.visible: containsMouse
                    Controls.ToolTip.delay: 400
                    Controls.ToolTip.text: "Phòng biến âm Sound Lab (Slowed+Reverb, Nightcore, Lo-Fi, Car)"
                }
            }
        }

        // 4.7 Sound Transform Studio Drawer (1-Click Slowed+Reverb / Nightcore / Lo-Fi / Car + Speed & Reverb Sliders)
        Rectangle {
            id: soundLabCard
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? (soundLabCol.implicitHeight + 16) : 0
            visible: consoleRoot.soundLabOpen && consoleRoot.height >= 430
            radius: 14
            color: consoleRoot.isLight ? "#D8EAE5DB" : "#1C0B1222"
            border.color: Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.42)
            border.width: 1
            clip: true

            ColumnLayout {
                id: soundLabCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 7

                // Row 1: 5 1-Click Transform Presets
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Repeater {
                        model: [
                            { mode: 0, label: "Gốc", col: "#94A3B8" },
                            { mode: 1, label: "Slowed+Rev", col: "#818CF8" },
                            { mode: 2, label: "Nightcore", col: "#F472B6" },
                            { mode: 3, label: "Lo-Fi", col: "#F59E0B" },
                            { mode: 4, label: "Car Bass", col: "#38BDF8" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool sel: consoleRoot.labMode === modelData.mode
                            readonly property color chipCol: modelData.col
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 12
                            color: sel ? Qt.rgba(chipCol.r, chipCol.g, chipCol.b, 0.28)
                                       : (labPresetMa.containsMouse ? consoleRoot.glassHover : consoleRoot.glassFill)
                            border.color: sel ? chipCol : consoleRoot.glassBorder
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: sel ? (consoleRoot.isLight ? consoleRoot.fgPrimary : "#FFFFFF") : consoleRoot.fgSecondary
                                font.family: "Segoe UI"
                                font.pixelSize: 10
                                font.bold: sel
                                elide: Text.ElideRight
                            }
                            MouseArea {
                                id: labPresetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (consoleRoot.musicLoader) consoleRoot.musicLoader.applySoundLabPreset(modelData.mode)
                            }
                        }
                    }
                }

                // Row 2: Speed Slider (0.75x - 1.35x) + Vinyl Pitch / Keylock Toggle + Stereo Reverb Slider
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Speed Control
                    Text {
                        text: "Tốc độ " + consoleRoot.playbackRateVal.toFixed(2) + "x"
                        color: consoleRoot.fgSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 9
                        Layout.preferredWidth: 68
                    }
                    Rectangle {
                        id: spdTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: consoleRoot.isLight ? "#240F172A" : "#1E293B"
                        readonly property real norm: Math.max(0.0, Math.min(1.0, (consoleRoot.playbackRateVal - 0.75) / 0.60))
                        Rectangle {
                            width: parent.norm * parent.width
                            height: parent.height
                            radius: 4
                            color: consoleRoot.accentColor
                        }
                        Rectangle {
                            x: Math.max(0, Math.min(parent.width - width, parent.norm * parent.width - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 12; radius: 6
                            color: "#FFFFFF"
                            border.color: consoleRoot.accentColor
                            border.width: 1.5
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -5; anchors.bottomMargin: -5
                            cursorShape: Qt.PointingHandCursor
                            function setSpd(mx) {
                                if (!consoleRoot.musicLoader) return
                                var f = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                                consoleRoot.musicLoader.setPlaybackRate(Math.round((0.75 + f * 0.60) * 100) / 100.0)
                            }
                            onPressed: (m) => setSpd(m.x)
                            onPositionChanged: (m) => { if (pressed) setSpd(m.x) }
                        }
                    }

                    // Keylock / Vinyl Pitch Toggle Pill
                    Rectangle {
                        Layout.preferredHeight: 20
                        Layout.preferredWidth: klTxt.implicitWidth + 10
                        radius: 10
                        color: !consoleRoot.keylockVal ? Qt.rgba(129/255, 140/255, 248/255, 0.25) : consoleRoot.glassFill
                        border.color: !consoleRoot.keylockVal ? "#818CF8" : consoleRoot.glassBorder
                        border.width: 1
                        Text {
                            id: klTxt
                            anchors.centerIn: parent
                            text: consoleRoot.keylockVal ? "Giữ tông" : "Vinyl Pitch"
                            color: !consoleRoot.keylockVal ? (consoleRoot.isLight ? "#4338CA" : "#C7D2FE") : consoleRoot.fgSecondary
                            font.family: "Segoe UI"
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (consoleRoot.dsp) consoleRoot.dsp.setKeylockEnabled(!consoleRoot.keylockVal)
                        }
                    }

                    // Reverb Mix Control
                    Text {
                        text: "Vang " + Math.round(consoleRoot.reverbVal * 100) + "%"
                        color: consoleRoot.reverbVal > 0.02 ? "#818CF8" : consoleRoot.fgSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 9
                        Layout.preferredWidth: 50
                    }
                    Rectangle {
                        id: revTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 8
                        radius: 4
                        color: consoleRoot.isLight ? "#240F172A" : "#1E293B"
                        Rectangle {
                            width: Math.max(0, Math.min(1, consoleRoot.reverbVal)) * parent.width
                            height: parent.height
                            radius: 4
                            color: "#818CF8"
                        }
                        Rectangle {
                            x: Math.max(0, Math.min(parent.width - width, Math.max(0, Math.min(1, consoleRoot.reverbVal)) * parent.width - width / 2))
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 12; radius: 6
                            color: "#FFFFFF"
                            border.color: "#818CF8"
                            border.width: 1.5
                        }
                        MouseArea {
                            anchors.fill: parent
                            anchors.topMargin: -5; anchors.bottomMargin: -5
                            cursorShape: Qt.PointingHandCursor
                            function setRev(mx) {
                                if (!consoleRoot.dsp) return
                                var f = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                                consoleRoot.dsp.setReverbLevel(f)
                            }
                            onPressed: (m) => setRev(m.x)
                            onPositionChanged: (m) => { if (pressed) setRev(m.x) }
                        }
                    }
                }
            }
        }

        // 5. Compact 3-Line Contextual Lyrics + Mini-Spectrum Card (Hidden gracefully on short windows)
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 74
            visible: consoleRoot.height >= 390
            radius: 14
            color: consoleRoot.isLight
                   ? (lyrCardMa.containsMouse ? "#DCE8E2D6" : "#C4EFECE4")
                   : (lyrCardMa.containsMouse ? "#1E293B" : "#140F172A")
            border.color: lyrCardMa.containsMouse ? consoleRoot.accentColor : consoleRoot.glassBorder
            border.width: 1
            clip: true

            Behavior on border.color { ColorAnimation { duration: 150 } }

            MouseArea {
                id: lyrCardMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: consoleRoot.showMiniSpectrum ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                    if (!consoleRoot.showMiniSpectrum) {
                        consoleRoot.requestOpenLyrics()
                    }
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 11
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle {
                        Layout.preferredWidth: 6
                        Layout.preferredHeight: 6
                        radius: 3
                        color: consoleRoot.accentColor
                        opacity: consoleRoot.isPlaying ? 1.0 : 0.45
                    }
                    Text {
                        text: consoleRoot.showMiniSpectrum ? "PHỔ TẦN MINI" : "LỜI BÀI HÁT"
                        color: consoleRoot.accentColor
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 0.7
                    }
                    Item { Layout.fillWidth: true }

                    // Compact mode toggle pill (Lyrics <-> Mini Spectrum)
                    Rectangle {
                        Layout.preferredHeight: 18
                        Layout.preferredWidth: specModeRow.implicitWidth + 12
                        radius: 9
                        color: specToggleMa.containsMouse
                               ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.28)
                               : consoleRoot.glassFill
                        border.color: consoleRoot.showMiniSpectrum ? consoleRoot.accentColor : consoleRoot.glassBorder
                        border.width: 1

                        RowLayout {
                            id: specModeRow
                            anchors.centerIn: parent
                            spacing: 4
                            AppIcon {
                                name: consoleRoot.showMiniSpectrum ? "lyrics" : "spectrum"
                                size: 9
                                color: consoleRoot.showMiniSpectrum ? consoleRoot.accentColor : consoleRoot.fgSecondary
                            }
                            Text {
                                text: consoleRoot.showMiniSpectrum ? "LYRIC" : "SPECTRUM"
                                color: consoleRoot.showMiniSpectrum ? consoleRoot.accentColor : consoleRoot.fgSecondary
                                font.family: "Cascadia Mono"
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: specToggleMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: consoleRoot.showMiniSpectrum = !consoleRoot.showMiniSpectrum
                            Controls.ToolTip.visible: containsMouse
                            Controls.ToolTip.delay: 400
                            Controls.ToolTip.text: consoleRoot.showMiniSpectrum
                                ? "Chuyển về khung Lời bài hát mini"
                                : "Chuyển sang xem Phổ tần Mini 16 băng"
                        }
                    }

                    Rectangle {
                        visible: !consoleRoot.showMiniSpectrum
                        Layout.preferredHeight: 18
                        Layout.preferredWidth: expandTxt.implicitWidth + 8
                        radius: 6
                        color: expandLyricsMa.containsMouse
                               ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.16)
                               : "transparent"
                        Text {
                            id: expandTxt
                            anchors.centerIn: parent
                            text: "Mở rộng →"
                            color: (expandLyricsMa.containsMouse || lyrCardMa.containsMouse) ? consoleRoot.accentColor : consoleRoot.fgSecondary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                        }
                        MouseArea {
                            id: expandLyricsMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: consoleRoot.requestOpenLyrics()
                            Controls.ToolTip.visible: containsMouse
                            Controls.ToolTip.delay: 400
                            Controls.ToolTip.text: "Mở màn hình lời đồng bộ toàn màn (L)"
                        }
                    }
                }

                // A. 3-Line Contextual Lyrics Scroller (Truly Vertically Centered)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !consoleRoot.showMiniSpectrum
                    clip: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: visible ? parent.width : 300
                        visible: consoleRoot.nearbyLyrics.length < 3
                        text: consoleRoot.liveLyric
                        color: (musicLoader && musicLoader.currentLyricLine.length > 0) ? consoleRoot.fgPrimary : consoleRoot.fgSecondary
                        font.family: "Segoe UI"
                        font.pixelSize: 14
                        font.weight: (musicLoader && musicLoader.currentLyricLine.length > 0) ? Font.DemiBold : Font.Normal
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        visible: consoleRoot.nearbyLyrics.length >= 3
                        spacing: 6

                        Repeater {
                            model: consoleRoot.nearbyLyrics.length >= 3 ? consoleRoot.nearbyLyrics : []
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool isCurrentRow: (modelData.role === 0)
                                readonly property bool hasLine: (modelData.text || "").length > 0
                                readonly property real rowTimeMs: (modelData && modelData.timeMs !== undefined) ? Number(modelData.timeMs) : -1
                                readonly property bool canSeek: hasLine && rowTimeMs >= 0
                                width: parent.width
                                height: rowInner.implicitHeight + (isCurrentRow ? 10 : 2)
                                radius: 8
                                color: (miniLyricRowMa.containsMouse && canSeek)
                                       ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, isCurrentRow ? 0.22 : 0.12)
                                       : ((isCurrentRow && modelData.active)
                                          ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.12)
                                          : "transparent")
                                border.color: (miniLyricRowMa.containsMouse && canSeek)
                                              ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.42)
                                              : ((isCurrentRow && modelData.active)
                                                 ? Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.25)
                                                 : "transparent")
                                border.width: ((isCurrentRow && modelData.active) || (miniLyricRowMa.containsMouse && canSeek)) ? 1 : 0
                                visible: hasLine || isCurrentRow

                                RowLayout {
                                    id: rowInner
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.leftMargin: isCurrentRow ? 8 : 4
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Rectangle {
                                        visible: isCurrentRow
                                        Layout.preferredWidth: 3
                                        Layout.preferredHeight: 15
                                        radius: 1.5
                                        color: (modelData.active) ? consoleRoot.accentColor : "#475569"
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.text || ""
                                        color: (miniLyricRowMa.containsMouse && canSeek)
                                               ? consoleRoot.fgPrimary
                                               : (isCurrentRow
                                                  ? ((modelData.active) ? consoleRoot.fgPrimary : consoleRoot.fgSecondary)
                                                  : (modelData.role < 0 ? consoleRoot.fgSecondary : consoleRoot.fgPrimary))
                                        opacity: (miniLyricRowMa.containsMouse && canSeek) ? 1.0 : (isCurrentRow ? 1.0 : (modelData.role < 0 ? 0.50 : 0.72))
                                        font.family: "Segoe UI"
                                        font.pixelSize: isCurrentRow ? 14 : 12
                                        font.weight: (isCurrentRow && modelData.active) ? Font.DemiBold : Font.Normal
                                        elide: Text.ElideRight
                                        Behavior on opacity { NumberAnimation { duration: 180 } }
                                        Behavior on color { ColorAnimation { duration: 180 } }
                                    }

                                    Text {
                                        visible: canSeek && miniLyricRowMa.containsMouse
                                        text: consoleRoot.fmtTime(rowTimeMs)
                                        color: consoleRoot.accentColor
                                        font.family: "Cascadia Mono"
                                        font.pixelSize: 9
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: miniLyricRowMa
                                    anchors.fill: parent
                                    enabled: canSeek
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (consoleRoot.musicLoader && canSeek) {
                                            consoleRoot.musicLoader.setPosition(rowTimeMs)
                                            consoleRoot.requestSeekCommitted(rowTimeMs)
                                        }
                                    }
                                    Controls.ToolTip.visible: containsMouse && canSeek
                                    Controls.ToolTip.delay: 350
                                    Controls.ToolTip.text: "Nhấp để tua tới câu này (" + consoleRoot.fmtTime(rowTimeMs) + ")"
                                }
                            }
                        }
                    }
                }

                // B. Compact 16-Band Live Mini-Spectrum
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: consoleRoot.showMiniSpectrum

                    RowLayout {
                        anchors.fill: parent
                        anchors.topMargin: 2
                        anchors.bottomMargin: 2
                        spacing: 3

                        Repeater {
                            model: 16
                            delegate: Item {
                                required property int index
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                readonly property real bandVal: (showMiniSpectrum && consoleRoot.visible && consoleRoot.dsp && consoleRoot.dsp.bands && consoleRoot.dsp.bands.length > index * 2)
                                                                ? Math.max(0.06, Math.min(1.0, consoleRoot.dsp.bands[index * 2]))
                                                                : 0.08

                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    height: Math.max(3, parent.height * bandVal)
                                    radius: 2
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: Qt.lighter(consoleRoot.accentColor, 1.25) }
                                        GradientStop { position: 1.0; color: Qt.rgba(consoleRoot.accentColor.r, consoleRoot.accentColor.g, consoleRoot.accentColor.b, 0.38) }
                                    }
                                    Behavior on height { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
