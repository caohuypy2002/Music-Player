import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CustomImage 1.0

Rectangle {
    id: stageRoot

    property var musicLoader: null
    property var currentTheme: null
    property bool isLyricsStageActive: false
    property bool isSplitMode: false
    property bool isResizing: false

    signal requestClose()
    signal requestToggleSplitMode()
    signal requestPlaylist()
    signal requestEqualizer()
    signal requestSongInfo(int tab)
    signal requestMoreMenu(var target)
    signal requestAddMenu(var target)
    signal requestSyncVinyl(real posMs)
    signal requestShareLyricPoster(string lyricQuote, string nextQuote)

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color albumCol: (musicLoader && musicLoader.albumDominantColor && musicLoader.albumDominantColor.valid)
                                      ? musicLoader.albumDominantColor : "#38bdf8"
    readonly property real albumLuma: 0.299 * albumCol.r + 0.587 * albumCol.g + 0.114 * albumCol.b
    readonly property bool brightArtDarkGuard: !isLight && albumLuma > 0.72
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color cardBgCol: currentTheme ? currentTheme.cardBg : "#45161f30"
    readonly property color brightAccent: isLight ? accentCol : Qt.lighter(accentCol, 1.35)
    readonly property color fgPrimary: isLight ? "#0F172A" : "#FFFFFF"
    readonly property color fgNext: isLight ? "#1E293B" : (brightArtDarkGuard ? "#F1F5F9" : "#E2E8F0")
    readonly property color fgUpcoming: isLight ? "#475569" : (brightArtDarkGuard ? "#E2E8F0" : "#CBD5E1")
    readonly property color fgPast: isLight ? "#64748B" : (brightArtDarkGuard ? "#CBD5E1" : "#94A3B8")
    readonly property color pillFill: isLight ? "#140F172A" : "#14FFFFFF"
    readonly property color pillHover: isLight ? "#220F172A" : "#26FFFFFF"
    readonly property color pillBorder: isLight ? "#280F172A" : "#25FFFFFF"

    // Frosted stage card letting live GLSL shader mesh glow gently beneath floating lyrics
    radius: (width > 550) ? 20 : 14
    color: isLight ? "#ECF4F1EA" : (currentTheme ? Qt.rgba(stageRoot.cardBgCol.r, stageRoot.cardBgCol.g, stageRoot.cardBgCol.b, brightArtDarkGuard ? 0.68 : 0.56) : "#8A0A0D14")
    border.color: currentTheme ? currentTheme.cardBorder : "#25ffffff"
    border.width: 1

    Behavior on color { ColorAnimation { duration: 350 } }
    Behavior on border.color { ColorAnimation { duration: 350 } }

    // State properties (Line-by-Line default minimizes micro-timing distractors while keeping sub-frame acoustic line sync)
    property var parsedLyrics: []
    property int activeLyricIndex: -1
    property bool hasTimeSync: false
    property bool hasWordSyncLyrics: false
    property bool wordByWordEnabled: true
    property bool isUserScrubbing: false

    function showOffsetToast() {
        offsetToastBadge.opacity = 1.0
        offsetToastBadge.scale = 1.0
        offsetToastTimer.restart()
    }

    // 1. Subtle Theme-Matched Sapphire Rim Highlight (replaces artificial rainbow bar)
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: parent.radius
        anchors.rightMargin: parent.radius
        height: 1.2
        radius: 0.6
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop {
                position: 0.50
                color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.42)
            }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: 0.85
    }

    // 2. Theme-Matched Ambient Stage Aura at bottom edge (replaces fixed orange heater bar & legacy rivets)
    Rectangle {
        id: bottomStageAura
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottomMargin: 2
        anchors.leftMargin: parent.radius
        anchors.rightMargin: parent.radius
        height: Math.min(parent.height * 0.28, 64)
        radius: parent.radius
        readonly property color auraCol: currentTheme ? currentTheme.accent : "#38bdf8"
        readonly property real liveBass: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.bassEnergy : 0.0
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.60; color: Qt.rgba(bottomStageAura.auraCol.r, bottomStageAura.auraCol.g, bottomStageAura.auraCol.b, (musicLoader && musicLoader.playing) ? (0.04 + 0.05 * bottomStageAura.liveBass) : 0.015) }
            GradientStop { position: 1.0; color: Qt.rgba(bottomStageAura.auraCol.r, bottomStageAura.auraCol.g, bottomStageAura.auraCol.b, (musicLoader && musicLoader.playing) ? (0.11 + 0.08 * bottomStageAura.liveBass) : 0.03) }
        }
        opacity: (musicLoader && musicLoader.playing) ? 0.90 : 0.35
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // Top specular glass highlight
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.topMargin: 1
        height: parent.height * 0.35
        radius: parent.radius - 2
        opacity: 0.06
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "white" }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    // Floating HUD Micro-Offset Calibrator Toast Badge
    Rectangle {
        id: offsetToastBadge
        anchors.top: parent.top
        anchors.topMargin: (stageRoot.width > 550) ? 46 : 36
        anchors.horizontalCenter: parent.horizontalCenter
        height: 28
        width: offsetToastRow.implicitWidth + 24
        radius: 14
        color: Qt.rgba(0.04, 0.06, 0.12, 0.94)
        border.color: currentTheme ? currentTheme.accent : "#38bdf8"
        border.width: 1
        z: 100
        opacity: 0.0
        scale: 0.85

        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }

        RowLayout {
            id: offsetToastRow
            anchors.centerIn: parent
            spacing: 6
            AppIcon {
                name: "bolt"
                size: 12
                color: currentTheme ? currentTheme.accent : "#38bdf8"
            }
            Text {
                text: "SYNC OFFSET: " + ((musicLoader && musicLoader.latencyOffsetMs > 0) ? "+" : "") + (musicLoader ? musicLoader.latencyOffsetMs : 0) + " ms"
                color: "#ffffff"
                font.pixelSize: 11
                font.bold: true
                font.family: "Cascadia Mono"
                font.letterSpacing: 0.6
            }
        }

        Timer {
            id: offsetToastTimer
            interval: 1800
            onTriggered: {
                offsetToastBadge.opacity = 0.0
                offsetToastBadge.scale = 0.85
            }
        }
    }

    // ================= MAIN LAYOUT =================
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: (stageRoot.width > 550) ? 22 : 14
        anchors.rightMargin: (stageRoot.width > 550) ? 22 : 14
        anchors.topMargin: (stageRoot.height > 360) ? 14 : 8
        anchors.bottomMargin: (stageRoot.height > 360) ? 14 : 8
        spacing: 4

        // ---------------- TOP HUD HEADER (APPLE MUSIC / COCKPIT HYBRID) ----------------
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: (stageRoot.width > 550) ? 46 : 32
            spacing: 10

            // 1. Mini Rounded Cover + Track Info + Live Status Telemetry
            RowLayout {
                Layout.maximumWidth: (stageRoot.width > 560) ? 300 : 175
                Layout.alignment: Qt.AlignVCenter
                spacing: 8

                Rectangle {
                    visible: stageRoot.width > 560
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 8
                    color: "#121826"
                    border.color: "#28FFFFFF"
                    border.width: 1
                    clip: true

                    CrossfadeArt {
                        id: stageMiniArt
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: 7
                        pixmap: stageRoot.musicLoader ? stageRoot.musicLoader.albumArt : null
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: (stageRoot.musicLoader && stageRoot.musicLoader.currentTitle)
                              ? stageRoot.musicLoader.currentTitle : "No Track"
                        color: stageRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: (stageRoot.width > 550) ? 13 : 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: currentTheme ? currentTheme.accent : "#38bdf8"
                            Layout.alignment: Qt.AlignVCenter

                            SequentialAnimation on opacity {
                                running: Boolean(stageRoot.visible && musicLoader && musicLoader.playing)
                                loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 1200; easing.type: Easing.InOutQuad }
                                NumberAnimation { to: 1.0; duration: 1200; easing.type: Easing.InOutQuad }
                            }
                        }

                        Text {
                            id: stageStatusBadgeText
                            readonly property real calcRpm: (33.33 * (musicLoader ? musicLoader.playbackRate : 1.0))
                            text: {
                                var artist = (musicLoader && musicLoader.currentArtist) ? musicLoader.currentArtist : ""
                                var fmt = musicLoader ? musicLoader.currentFileFormat : "MP3"
                                return (artist.length > 0 && stageRoot.width > 580)
                                       ? (artist + "  •  " + fmt)
                                       : (fmt + " • " + calcRpm.toFixed(1) + " RPM")
                            }
                            color: stageRoot.fgPast
                            font.family: "Segoe UI"
                            font.pixelSize: (stageRoot.width > 550) ? 11 : 9
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true } // Flexible spacer pushing tools to the right (matching Main.qml)

            // 3. Top Tools: Sync Offset Pill, Word/Line, Karaoke AI, Poster, Volume, EQ, Split, Close
            RowLayout {
                spacing: (stageRoot.width > 640) ? 6 : 4
                Layout.alignment: Qt.AlignVCenter

                // Interactive Vocal Sync Calibration Pill (-50ms / Reset / +50ms)
                Rectangle {
                    visible: stageRoot.width > 780
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: syncPillRow.implicitWidth + 14
                    radius: 13
                    readonly property int curOff: (stageRoot.musicLoader && stageRoot.musicLoader.latencyOffsetMs !== undefined) ? stageRoot.musicLoader.latencyOffsetMs : 0
                    color: curOff !== 0
                           ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.20)
                           : stageRoot.pillFill
                    border.color: curOff !== 0 ? (currentTheme ? currentTheme.accent : "#38bdf8") : stageRoot.pillBorder
                    border.width: 1
                    Layout.alignment: Qt.AlignVCenter

                    RowLayout {
                        id: syncPillRow
                        anchors.centerIn: parent
                        spacing: 4

                        Text {
                            text: "−"
                            color: syncMinusArea.containsMouse ? stageRoot.fgPrimary : stageRoot.fgPast
                            font.pixelSize: 12
                            font.bold: true
                            MouseArea {
                                id: syncMinusArea
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (stageRoot.musicLoader) stageRoot.musicLoader.adjustLatencyOffset(-50)
                                }
                            }
                        }

                        Item {
                            Layout.preferredWidth: syncResetRow.implicitWidth
                            Layout.preferredHeight: 18
                            Layout.alignment: Qt.AlignVCenter

                            Row {
                                id: syncResetRow
                                anchors.centerIn: parent
                                spacing: 4
                                AppIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: "bolt"
                                    size: 10
                                    color: (stageRoot.musicLoader && stageRoot.musicLoader.latencyOffsetMs !== 0)
                                           ? stageRoot.accentCol : stageRoot.fgPast
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    readonly property int offVal: (stageRoot.musicLoader && stageRoot.musicLoader.latencyOffsetMs !== undefined) ? stageRoot.musicLoader.latencyOffsetMs : 0
                                    text: (offVal > 0 ? "+" : "") + offVal + "ms"
                                    color: offVal !== 0 ? stageRoot.accentCol : stageRoot.fgUpcoming
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (stageRoot.musicLoader) stageRoot.musicLoader.latencyOffsetMs = 0
                                }
                            }
                        }

                        Text {
                            text: "+"
                            color: syncPlusArea.containsMouse ? stageRoot.fgPrimary : stageRoot.fgPast
                            font.pixelSize: 12
                            font.bold: true
                            MouseArea {
                                id: syncPlusArea
                                anchors.fill: parent
                                anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (stageRoot.musicLoader) stageRoot.musicLoader.adjustLatencyOffset(50)
                                }
                            }
                        }
                    }
                }

                // Display Mode Pill (Line-by-Line vs Word-by-Word Karaoke)
                Rectangle {
                    id: lyricModePill
                    visible: stageRoot.width > 640 && stageRoot.hasWordSyncLyrics
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: lyricModeText.implicitWidth + 16
                    radius: 13
                    color: stageRoot.wordByWordEnabled
                           ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.20)
                           : stageRoot.pillFill
                    border.width: 1
                    border.color: stageRoot.wordByWordEnabled ? stageRoot.accentCol : stageRoot.pillBorder
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        id: lyricModeText
                        anchors.centerIn: parent
                        text: stageRoot.wordByWordEnabled ? "Word" : "Line"
                        color: stageRoot.wordByWordEnabled ? stageRoot.accentCol : stageRoot.fgUpcoming
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        font.weight: Font.Bold
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stageRoot.wordByWordEnabled = !stageRoot.wordByWordEnabled
                    }
                }

                // Dual-Engine AI Neural + Zero-Phase Karaoke Pill
                Rectangle {
                    id: singPill
                    visible: stageRoot.width > 420 && stageRoot.musicLoader && stageRoot.musicLoader.dspEngine
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: singPillRow.implicitWidth + 16
                    Layout.alignment: Qt.AlignVCenter
                    radius: 13
                    readonly property bool isAiStem: Boolean(stageRoot.musicLoader && stageRoot.musicLoader.karaokeAiStemActive)
                    readonly property bool isAiWorking: Boolean(stageRoot.musicLoader && stageRoot.musicLoader.karaokeAiProcessing)
                    readonly property real vocalLvl: (stageRoot.musicLoader && stageRoot.musicLoader.dspEngine) ? stageRoot.musicLoader.dspEngine.vocalRemovalLevel : 0.0
                    readonly property bool isActive: Boolean(stageRoot.musicLoader && stageRoot.musicLoader.karaokeSingActive)
                    color: isActive ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.24) : stageRoot.pillFill
                    border.width: 1
                    border.color: isActive ? stageRoot.accentCol : stageRoot.pillBorder

                    Row {
                        id: singPillRow
                        anchors.centerIn: parent
                        spacing: 5
                        AppIcon {
                            name: "mic"
                            size: 11
                            color: singPill.isActive ? stageRoot.brightAccent : stageRoot.fgUpcoming
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: singPill.isAiStem
                                  ? "AI Beat 100%"
                                  : (singPill.isAiWorking
                                     ? "AI GPU..."
                                     : (singPill.isActive ? ("Karaoke -" + Math.round(singPill.vocalLvl * 100) + "%") : "Karaoke"))
                            color: singPill.isActive ? stageRoot.brightAccent : stageRoot.fgUpcoming
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: function(mouse) {
                            if (!stageRoot.musicLoader) return
                            if (mouse.button === Qt.RightButton) {
                                stageRoot.musicLoader.setKaraokeModeEnabled(false)
                                return
                            }
                            stageRoot.musicLoader.toggleKaraokeSingMode()
                        }
                    }
                }

                // 1-Click Share Lyric Poster Button
                Rectangle {
                    visible: stageRoot.width > 480 && stageRoot.parsedLyrics.length > 0
                    Layout.preferredHeight: 26
                    Layout.preferredWidth: shareTopRow.implicitWidth + (stageRoot.width > 640 ? 14 : 12)
                    radius: 13
                    color: shareTopMa.containsMouse ? stageRoot.pillHover : stageRoot.pillFill
                    border.width: 1
                    border.color: shareTopMa.containsMouse ? stageRoot.accentCol : stageRoot.pillBorder
                    Layout.alignment: Qt.AlignVCenter

                    Row {
                        id: shareTopRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon {
                            name: "camera"
                            size: 11
                            color: shareTopMa.containsMouse ? stageRoot.accentCol : stageRoot.fgNext
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            visible: stageRoot.width > 720
                            text: "Tạo Thẻ"
                            color: stageRoot.fgNext
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: shareTopMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var idx = Math.max(0, stageRoot.activeLyricIndex)
                            var q1 = (idx < stageRoot.parsedLyrics.length) ? (stageRoot.parsedLyrics[idx].text || "") : ""
                            var q2 = (idx + 1 < stageRoot.parsedLyrics.length) ? (stageRoot.parsedLyrics[idx + 1].text || "") : ""
                            stageRoot.requestShareLyricPoster(q1, q2)
                        }
                    }
                }

                VolumeBar {
                    id: stageVolumeBar
                    visible: stageRoot.width > 660
                    musicLoader: stageRoot.musicLoader
                    accentColor: stageRoot.accentCol
                    isLight: stageRoot.isLight
                    Layout.alignment: Qt.AlignVCenter
                }

                CustomButton {
                    id: stageEqualizerBtn
                    iconSource: "qrc:/Icon/equalizer.svg"
                    iconSize: (stageRoot.width > 550) ? 20 : 18
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth
                    onClicked: stageRoot.requestEqualizer()
                }

                CustomButton {
                    id: stageMoreBtn
                    iconSource: "qrc:/Icon/threedotvertical.svg"
                    iconSize: (stageRoot.width > 550) ? 20 : 18
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth
                    onClicked: stageRoot.requestMoreMenu(stageMoreBtn)
                }

                // Toggle Split-Beside-Artwork vs Full-Window Immersive Mode
                Rectangle {
                    id: stageSplitBtn
                    visible: stageRoot.isSplitMode || stageRoot.width > 740
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    radius: 16
                    color: stageRoot.isSplitMode
                           ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.22)
                           : (splitMa.containsMouse ? stageRoot.pillHover : stageRoot.pillFill)
                    border.color: stageRoot.isSplitMode ? stageRoot.accentCol : stageRoot.pillBorder
                    border.width: 1
                    AppIcon {
                        anchors.centerIn: parent
                        name: "split"
                        size: 14
                        color: stageRoot.isSplitMode ? stageRoot.accentCol : stageRoot.fgNext
                    }
                    MouseArea {
                        id: splitMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: stageRoot.requestToggleSplitMode()
                    }
                }

                // Return to Console Button (Cockpit style with lyrics icon & active halo)
                CustomButton {
                    id: stageCloseBtn
                    iconSource: "qrc:/Icon/lyrics.svg"
                    iconSize: (stageRoot.width > 550) ? 20 : 18
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.22)
                        border.color: currentTheme ? currentTheme.accent : "#38bdf8"
                        border.width: 1
                        z: -1
                    }

                    onClicked: stageRoot.requestClose()
                }
            }
        }

        // ---------------- LYRICS KINETIC VIEWPORT ----------------
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // Inline Karaoke Guide-Vocal Control Bar (visible when AI Stem or Zero-Phase Karaoke is active)
            Rectangle {
                id: karaokeGuideBar
                z: 8
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.topMargin: 4
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                height: 38
                radius: 12
                readonly property real vocalCut: (stageRoot.musicLoader && stageRoot.musicLoader.dspEngine)
                                                 ? stageRoot.musicLoader.dspEngine.vocalRemovalLevel : 0.0
                readonly property bool isKaraActive: Boolean(stageRoot.musicLoader && stageRoot.musicLoader.karaokeSingActive)
                readonly property bool isAiStem: Boolean(stageRoot.musicLoader && stageRoot.musicLoader.karaokeAiStemActive)
                readonly property bool isAiProc: Boolean(stageRoot.musicLoader && stageRoot.musicLoader.karaokeAiProcessing)
                visible: Boolean(isKaraActive && stageRoot.parsedLyrics.length > 0)
                color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.16)
                border.color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.48)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8

                    AppIcon { name: "mic"; size: 13; color: stageRoot.brightAccent }
                    Text {
                        Layout.fillWidth: karaokeGuideBar.isAiStem || stageRoot.width < 560
                        elide: Text.ElideRight
                        text: stageRoot.musicLoader ? stageRoot.musicLoader.karaokeStatusBadge : "Karaoke"
                        color: stageRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    Item {
                        id: guideSliderBox
                        visible: !karaokeGuideBar.isAiStem && stageRoot.width >= 540
                        Layout.fillWidth: true
                        Layout.maximumWidth: 160
                        Layout.preferredHeight: 20

                        Rectangle {
                            id: guideTrack
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 5
                            radius: 3
                            color: stageRoot.isLight ? "#280F172A" : "#28FFFFFF"
                            Rectangle {
                                width: Math.round(parent.width * Math.max(0.0, Math.min(1.0, karaokeGuideBar.vocalCut)))
                                height: parent.height
                                radius: 3
                                color: stageRoot.accentCol
                            }
                            Rectangle {
                                width: 12; height: 12; radius: 6
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.max(0, Math.min(parent.width - width, Math.round(parent.width * karaokeGuideBar.vocalCut) - 6))
                                color: stageRoot.isLight ? "#FFFFFF" : "#F8FAFC"
                                border.color: stageRoot.accentCol
                                border.width: 1
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            function applyX(mx) {
                                if (!stageRoot.musicLoader || !stageRoot.musicLoader.dspEngine || width <= 0) return
                                var v = Math.max(0.20, Math.min(1.0, mx / width))
                                stageRoot.musicLoader.dspEngine.vocalRemovalLevel = v
                            }
                            onPressed: (mouse) => applyX(mouse.x)
                            onPositionChanged: (mouse) => { if (pressed) applyX(mouse.x) }
                        }
                    }

                    // Manual GPU AI Separation trigger if stem is not generated yet
                    Rectangle {
                        visible: !karaokeGuideBar.isAiStem && !karaokeGuideBar.isAiProc && stageRoot.musicLoader
                        Layout.preferredHeight: 24
                        Layout.preferredWidth: aiGenTxt.implicitWidth + 12
                        radius: 12
                        color: aiGenMa.containsMouse ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.30) : stageRoot.pillFill
                        border.color: stageRoot.accentCol
                        border.width: 1
                        Text {
                            id: aiGenTxt
                            anchors.centerIn: parent
                            text: "Tách AI 100%"
                            color: stageRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                        MouseArea {
                            id: aiGenMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (stageRoot.musicLoader) stageRoot.musicLoader.requestAiKaraokeStemForCurrentTrack()
                        }
                    }

                    Item { visible: !karaokeGuideBar.isAiStem && stageRoot.width >= 560; Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredHeight: 24
                        Layout.preferredWidth: offKaraTxt.implicitWidth + 14
                        radius: 12
                        color: offKaraMa.containsMouse ? "#38EF4444" : stageRoot.pillFill
                        border.color: stageRoot.pillBorder
                        border.width: 1
                        Text {
                            id: offKaraTxt
                            anchors.centerIn: parent
                            text: "Tắt"
                            color: stageRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                        MouseArea {
                            id: offKaraMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (stageRoot.musicLoader) stageRoot.musicLoader.setKaraokeModeEnabled(false)
                        }
                    }
                }
            }

            // FALLBACK A: Instrumental / No Lyrics Card
            Item {
                anchors.fill: parent
                visible: stageRoot.parsedLyrics.length === 0

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 12
                    width: Math.min(parent.width - 32, 400)

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        radius: 28
                        color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.12)
                        border.color: currentTheme ? currentTheme.accent : "#38bdf8"
                        border.width: 2

                        Text {
                            anchors.centerIn: parent
                            text: "♫"
                            font.pixelSize: 26
                            color: currentTheme ? currentTheme.accent : "#38bdf8"
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "INSTRUMENTAL ACOUSTIC STAGE"
                        color: stageRoot.fgPrimary
                        font.pixelSize: (stageRoot.width > 550) ? 14 : 12
                        font.bold: true
                        font.letterSpacing: 1.5
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "Không có lời bài hát đồng bộ cho bản nhạc này.\nHãy thả lỏng và tận hưởng giai điệu thuần khiết trên mâm than."
                        color: stageRoot.fgPast
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                        lineHeight: 1.3
                    }
                }
            }

            // PRIMARY: Kinetic Typography ListView wrapped with Zero-FBO Apple Edge Feathers
            Item {
                id: lyricsMaskHost
                anchors.fill: parent
                anchors.topMargin: karaokeGuideBar.visible ? 44 : 4
                anchors.bottomMargin: 4
                visible: stageRoot.parsedLyrics.length > 0
                clip: true

                HoverHandler { id: lyricsListHover }

            ListView {
                id: lyricsListView
                anchors.fill: parent
                visible: stageRoot.parsedLyrics.length > 0
                clip: true

                model: stageRoot.parsedLyrics
                spacing: (stageRoot.width > 550) ? 16 : 10

                header: Item {
                    width: lyricsListView.width
                    height: Math.max(20, lyricsListView.height * 0.35)
                }
                footer: Item {
                    width: lyricsListView.width
                    height: Math.max(40, lyricsListView.height * 0.45)
                }

                preferredHighlightBegin: height * 0.38
                preferredHighlightEnd: height * 0.50
                highlightRangeMode: ListView.ApplyRange
                highlightMoveDuration: 320

                boundsBehavior: Flickable.StopAtBounds

                onMovementStarted: {
                    stageRoot.isUserScrubbing = true
                    autoResumeTimer.restart()
                }

                delegate: Item {
                    id: lineDelegate
                    required property var modelData
                    required property int index

                    readonly property bool isActive: index === stageRoot.activeLyricIndex
                    readonly property bool showWordKaraoke: stageRoot.wordByWordEnabled && isActive && !!modelData.hasWordSync
                    readonly property int dist: (stageRoot.activeLyricIndex >= 0) ? Math.abs(index - stageRoot.activeLyricIndex) : index
                    readonly property bool isPast: (stageRoot.activeLyricIndex >= 0) && (index < stageRoot.activeLyricIndex)
                    readonly property bool isNext: (stageRoot.activeLyricIndex >= 0) && (index === (stageRoot.activeLyricIndex + 1))
                    readonly property bool isFirstUpcoming: (stageRoot.activeLyricIndex === -1) && (index === 0)

                    width: lyricsListView.width
                    height: lineContentCol.implicitHeight + ((isActive && (stageRoot.width > 550)) ? 26 : 16)

                    // Subtle hover scrim only — no boxy rectangular outlines around phrases (Apple Music typography)
                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: (stageRoot.width > 550) ? 10 : 4
                        anchors.rightMargin: (stageRoot.width > 550) ? 10 : 4
                        radius: 14
                        color: lineHoverArea.containsMouse ? (stageRoot.isLight ? "#120F172A" : "#10FFFFFF") : "transparent"
                        Behavior on color { ColorAnimation { duration: 180 } }
                    }

                    ColumnLayout {
                        id: lineContentCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: (stageRoot.width > 550) ? 20 : 10
                        anchors.rightMargin: (stageRoot.width > 550) ? 56 : 44
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        layer.enabled: stageRoot.visible && !lineDelegate.isActive && lineDelegate.dist >= 2 && !stageRoot.isUserScrubbing && !lyricsListHover.hovered && !stageRoot.isResizing
                        layer.effect: MultiEffect {
                            blurEnabled: true
                            blur: Math.min(0.42, (lineDelegate.dist - 1) * 0.14)
                            blurMax: 10
                        }

                        // Row containing Play Glyph + Time Badge + Line Content
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            // Hover Play / Seek Indicator
                            Rectangle {
                                Layout.preferredWidth: (lineHoverArea.containsMouse && !lineDelegate.isActive) ? 46 : 0
                                Layout.preferredHeight: 20
                                radius: 10
                                color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.25)
                                border.color: currentTheme ? currentTheme.accent : "#38bdf8"
                                border.width: 1
                                visible: width > 0
                                clip: true

                                Behavior on Layout.preferredWidth {
                                    NumberAnimation { duration: 150; easing.type: Easing.OutQuad }
                                }

                                RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Text {
                                        text: "▶"
                                        font.pixelSize: 8
                                        color: currentTheme ? currentTheme.accent : "#38bdf8"
                                    }
                                    Text {
                                        text: lineDelegate.modelData.timeStr || ""
                                        font.pixelSize: 9
                                        font.bold: true
                                        color: stageRoot.isLight ? "#0F172A" : "#ffffff"
                                    }
                                }
                            }

                            // Active Line Indicator Bar on left edge
                            Rectangle {
                                Layout.preferredWidth: lineDelegate.isActive ? 3.5 : 0
                                Layout.preferredHeight: lineDelegate.isActive ? Math.min(36, Math.max(20, (wordSyncFlow.visible ? wordSyncFlow.implicitHeight : fullLineText.implicitHeight) * 0.72)) : 0
                                radius: 1.75
                                color: currentTheme ? currentTheme.accent : "#38bdf8"
                                visible: lineDelegate.isActive
                                Behavior on Layout.preferredWidth { NumberAnimation { duration: 200 } }
                            }

                            // 1) Crisp Line-by-Line Renderer (Default: immediate beat-locked transition with zero per-word jitter)
                            Text {
                                id: fullLineText
                                visible: !lineDelegate.showWordKaraoke
                                Layout.fillWidth: true
                                text: (lineDelegate.modelData.text && lineDelegate.modelData.text.length > 0)
                                      ? lineDelegate.modelData.text : "♪  ♪  ♪"
                                wrapMode: Text.WordWrap
                                font.family: "Segoe UI"
                                font.pixelSize: {
                                    if (lineDelegate.isActive) return (stageRoot.width >= 1680) ? 44 : ((stageRoot.width >= 1320) ? 40 : ((stageRoot.width > 800) ? 36 : ((stageRoot.width > 550) ? 28 : 17)))
                                    if (lineDelegate.isNext || lineDelegate.isFirstUpcoming) return (stageRoot.width >= 1320) ? 26 : ((stageRoot.width > 800) ? 24 : ((stageRoot.width > 550) ? 20 : 14))
                                    return (stageRoot.width >= 1320) ? 21 : ((stageRoot.width > 800) ? 19 : ((stageRoot.width > 550) ? 17 : 12))
                                }
                                font.weight: lineDelegate.isActive ? Font.DemiBold : ((lineDelegate.isNext || lineDelegate.isFirstUpcoming) ? Font.Medium : Font.Normal)
                                transformOrigin: Item.Left
                                scale: lineDelegate.isActive ? 1.0 : ((lineDelegate.isNext || lineDelegate.isFirstUpcoming) ? 0.96 : 0.92)
                                color: lineDelegate.isActive
                                       ? stageRoot.fgPrimary
                                       : ((lineDelegate.isNext || lineDelegate.isFirstUpcoming)
                                          ? stageRoot.fgNext
                                          : (lineDelegate.isPast ? stageRoot.fgPast : stageRoot.fgUpcoming))
                                opacity: {
                                    if (lineDelegate.isActive) return 1.0
                                    if (lyricsListHover.hovered || stageRoot.isUserScrubbing) return 0.78
                                    if (lineDelegate.isNext || lineDelegate.isFirstUpcoming) return 0.80
                                    if (lineDelegate.dist === 1) return 0.56
                                    if (lineDelegate.dist === 2) return 0.38
                                    return 0.24
                                }

                                Behavior on opacity { NumberAnimation { duration: 60 } }
                                Behavior on scale { NumberAnimation { duration: 95; easing.type: Easing.OutCubic } }
                                Behavior on color { ColorAnimation { duration: 50 } }
                            }

                            // 2) Optional Word-by-Word Karaoke Highlighting (only when user enables Word mode)
                            Flow {
                                id: wordSyncFlow
                                visible: lineDelegate.showWordKaraoke
                                Layout.fillWidth: true
                                spacing: (stageRoot.width > 800) ? 10 : ((stageRoot.width > 550) ? 8 : 5)

                                readonly property int activeFontPx: (stageRoot.width >= 1680) ? 44 : ((stageRoot.width >= 1320) ? 40 : ((stageRoot.width > 800) ? 36 : ((stageRoot.width > 550) ? 28 : 17)))
                                readonly property real curPos: (stageRoot.musicLoader && stageRoot.musicLoader.precisePositionMs !== undefined) ? stageRoot.musicLoader.precisePositionMs : 0

                                Repeater {
                                    model: wordSyncFlow.visible ? (lineDelegate.modelData.words || []) : []
                                    delegate: Item {
                                        id: wordItem
                                        required property var modelData
                                        readonly property bool isSinging: wordSyncFlow.curPos >= wordItem.modelData.startMs && wordSyncFlow.curPos <= wordItem.modelData.endMs
                                        readonly property bool isSung: wordSyncFlow.curPos > wordItem.modelData.endMs
                                        readonly property real wordSpan: Math.max(40, wordItem.modelData.endMs - wordItem.modelData.startMs)
                                        readonly property real wordProg: wordItem.isSung ? 1.0 : (wordItem.isSinging ? Math.max(0.0, Math.min(1.0, (wordSyncFlow.curPos - wordItem.modelData.startMs) / wordItem.wordSpan)) : 0.0)

                                        width: wordLabel.implicitWidth
                                        height: wordLabel.implicitHeight + 4

                                        readonly property real bounceY: wordItem.isSinging ? (-2.2 * Math.sin(wordItem.wordProg * Math.PI)) : (wordItem.isSung ? -0.4 : 0.0)

                                        // Base muted syllable
                                        Text {
                                            id: wordLabel
                                            text: wordItem.modelData.text || ""
                                            font.family: "Segoe UI"
                                            font.pixelSize: wordSyncFlow.activeFontPx
                                            font.weight: Font.DemiBold
                                            color: wordItem.isSung ? stageRoot.fgPrimary : stageRoot.fgPast
                                            opacity: wordItem.isSung ? 0.96 : 0.56
                                            transform: Translate { y: wordItem.bounceY }
                                        }

                                        // Smooth horizontal liquid syllable fill (Apple Music Sing sweep)
                                        Item {
                                            visible: wordItem.isSinging
                                            anchors.left: parent.left
                                            anchors.top: parent.top
                                            width: Math.max(0, Math.round(wordLabel.implicitWidth * wordItem.wordProg))
                                            height: wordLabel.implicitHeight
                                            clip: true
                                            transform: Translate { y: wordItem.bounceY }

                                            Text {
                                                text: wordLabel.text
                                                font.family: wordLabel.font.family
                                                font.pixelSize: wordLabel.font.pixelSize
                                                font.weight: wordLabel.font.weight
                                                color: stageRoot.isLight ? stageRoot.accentCol : "#FFFFFF"
                                            }
                                        }

                                        // Sub-word luminous progress underline
                                        Rectangle {
                                            anchors.left: parent.left
                                            anchors.bottom: parent.bottom
                                            height: 2
                                            radius: 1
                                            width: wordItem.isSinging ? Math.max(4, Math.round(wordLabel.implicitWidth * wordItem.wordProg)) : 0
                                            visible: wordItem.isSinging
                                            color: stageRoot.currentTheme ? stageRoot.currentTheme.accent : "#38bdf8"
                                            opacity: 0.92
                                        }
                                    }
                                }
                            }
                        }

                        // Subtle Vocal Phrase Sweep Line (actual last-word end time for ELRC, smooth fallback otherwise)
                        Item {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 3
                            Layout.topMargin: 2
                            visible: lineDelegate.isActive && !lineDelegate.modelData.isInstrumental && !instrumentalBadgeRow.isPostVocalLongBreak
                            readonly property real curPos: (musicLoader && musicLoader.precisePositionMs !== undefined) ? musicLoader.precisePositionMs : 0
                            readonly property real endPos: (lineDelegate.modelData.estEndMs !== undefined && lineDelegate.modelData.estEndMs > lineDelegate.modelData.timeMs)
                                                           ? lineDelegate.modelData.estEndMs
                                                           : (lineDelegate.modelData.timeMs + 2800)
                            readonly property real phraseRatio: Math.max(0.0, Math.min(1.0, (curPos - lineDelegate.modelData.timeMs) / Math.max(200, endPos - lineDelegate.modelData.timeMs)))

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 2
                                radius: 1
                                color: stageRoot.isLight ? "#200F172A" : "#14FFFFFF"

                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    anchors.bottom: parent.bottom
                                    radius: 1
                                    width: Math.round(parent.width * parent.parent.phraseRatio)
                                    color: currentTheme ? currentTheme.accent : "#38bdf8"
                                    opacity: lineDelegate.showWordKaraoke ? 0.34 : 0.78
                                }
                            }
                        }

                        // Instrumental, Intro & Interlude Breathing Tempo Dots
                        RowLayout {
                            id: instrumentalBadgeRow
                            spacing: 8
                            readonly property real curSyncPos: (musicLoader && musicLoader.precisePositionMs !== undefined ? musicLoader.precisePositionMs : 0)
                            readonly property bool isPreFirstLineIntro: lineDelegate.isFirstUpcoming && (curSyncPos < lineDelegate.modelData.timeMs)
                            readonly property bool isPostVocalLongBreak: (lineDelegate.modelData.estEndMs !== undefined && lineDelegate.modelData.nextLineMs !== undefined) &&
                                                                         (curSyncPos > lineDelegate.modelData.estEndMs + 250) &&
                                                                         ((lineDelegate.modelData.nextLineMs - lineDelegate.modelData.estEndMs) >= 4500)
                            visible: (lineDelegate.isActive && (lineDelegate.modelData.isInstrumental || isPostVocalLongBreak)) || isPreFirstLineIntro
                            Layout.topMargin: 6

                            Rectangle {
                                Layout.preferredHeight: 22
                                Layout.preferredWidth: tempoPillRow.implicitWidth + 14
                                radius: 11
                                color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.15)
                                border.color: currentTheme ? currentTheme.accent : "#38bdf8"
                                border.width: 1

                                RowLayout {
                                    id: tempoPillRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    // 3 Synchronized Breathing Tempo Dots
                                    Repeater {
                                        model: 3
                                        Rectangle {
                                            width: 5
                                            height: 5
                                            radius: 2.5
                                            color: currentTheme ? currentTheme.accent : "#38bdf8"
                                            readonly property real curPos: (musicLoader && musicLoader.precisePositionMs !== undefined) ? musicLoader.precisePositionMs : 0
                                            opacity: (musicLoader && musicLoader.playing) ? (0.25 + 0.75 * Math.abs(Math.sin(curPos * 0.005 + index * 0.85))) : 0.35
                                        }
                                    }

                                    Text {
                                        readonly property int introWaitSec: instrumentalBadgeRow.isPreFirstLineIntro
                                                                            ? Math.max(1, Math.ceil((lineDelegate.modelData.timeMs - instrumentalBadgeRow.curSyncPos) / 1000))
                                                                            : 0
                                        text: instrumentalBadgeRow.isPreFirstLineIntro
                                              ? ("INTRO • " + introWaitSec + "S")
                                              : (lineDelegate.modelData.isIntro
                                                 ? "INTRO"
                                                 : (lineDelegate.modelData.isInterlude ? "INTERLUDE" : "INSTRUMENTAL"))
                                        color: currentTheme ? currentTheme.accent : "#38bdf8"
                                        font.pixelSize: 9
                                        font.bold: true
                                        font.letterSpacing: 1.0
                                    }
                                }
                            }
                        }
                    }

                    // Click-to-Seek Mouse Area
                    MouseArea {
                        id: lineHoverArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && lineDelegate.modelData.timeMs !== undefined) {
                                musicLoader.setPosition(lineDelegate.modelData.timeMs)
                                stageRoot.isUserScrubbing = false
                                lyricsListView.currentIndex = lineDelegate.index
                            }
                        }
                    }

                    // 1-Click Share Lyric Quote Card Trigger (appears on hover or active line)
                    Rectangle {
                        z: 5
                        anchors.right: parent.right
                        anchors.rightMargin: (stageRoot.width > 550) ? 20 : 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28
                        height: 28
                        radius: 14
                        visible: Boolean((lineHoverArea.containsMouse || shareLineMa.containsMouse || lineDelegate.isActive)
                                         && !lineDelegate.modelData.isInstrumental
                                         && (lineDelegate.modelData.text || "").length > 0)
                        color: shareLineMa.containsMouse
                               ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.30)
                               : stageRoot.pillFill
                        border.color: shareLineMa.containsMouse ? stageRoot.accentCol : stageRoot.pillBorder
                        border.width: 1

                        AppIcon {
                            anchors.centerIn: parent
                            name: "camera"
                            size: 13
                            color: shareLineMa.containsMouse ? stageRoot.fgPrimary : stageRoot.fgUpcoming
                        }

                        MouseArea {
                            id: shareLineMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var nxt = ""
                                if (lineDelegate.index + 1 < stageRoot.parsedLyrics.length) {
                                    nxt = stageRoot.parsedLyrics[lineDelegate.index + 1].text || ""
                                }
                                stageRoot.requestShareLyricPoster(lineDelegate.modelData.text || "", nxt)
                            }
                        }
                    }
                }
            }

                // Zero-FBO Apple Music Top & Bottom Edge Feathers (expand gently during scroll)
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: lyricsListView.moving ? 56 : 38
                    z: 8
                    enabled: false
                    Behavior on height { NumberAnimation { duration: 160 } }
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: stageRoot.isLight
                                   ? "#F2F4F1EA"
                                   : Qt.rgba(stageRoot.color.r, stageRoot.color.g, stageRoot.color.b, 0.96)
                        }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: lyricsListView.moving ? 56 : 38
                    z: 8
                    enabled: false
                    Behavior on height { NumberAnimation { duration: 160 } }
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop {
                            position: 1.0
                            color: stageRoot.isLight
                                   ? "#F2F4F1EA"
                                   : Qt.rgba(stageRoot.color.r, stageRoot.color.g, stageRoot.color.b, 0.96)
                        }
                    }
                }
            } // end lyricsMaskHost

            // Floating "Bắt nhịp bài hát" (Return to Live Sync) Pill Button
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                anchors.horizontalCenter: parent.horizontalCenter
                height: 26
                width: syncBtnRow.implicitWidth + 20
                radius: 13
                color: Qt.rgba(0.05, 0.08, 0.14, 0.90)
                border.color: currentTheme ? currentTheme.accent : "#38bdf8"
                border.width: 1.2
                visible: stageRoot.isUserScrubbing && stageRoot.activeLyricIndex >= 0
                opacity: visible ? 1.0 : 0.0
                scale: visible ? 1.0 : 0.85

                Behavior on opacity { NumberAnimation { duration: 200 } }
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                RowLayout {
                    id: syncBtnRow
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        text: "✦"
                        color: currentTheme ? currentTheme.accent : "#38bdf8"
                        font.pixelSize: 11
                    }
                    Text {
                        text: "Bắt nhịp bài hát"
                        color: "#ffffff"
                        font.pixelSize: 11
                        font.bold: true
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        stageRoot.isUserScrubbing = false
                        stageRoot.centerOnActiveLyric()
                    }
                }
            }
        }

        // ---------------- TIER 3: SEEK PROGRESS & TIMESTAMPS ----------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.preferredHeight: (stageRoot.width > 550) ? 30 : 24
            spacing: 2

            // Seek Progress Bar (Exact same luxury component as normal mode!)
            ProgressBar {
                id: stageProgressBar
                Layout.fillWidth: true
                Layout.preferredHeight: (stageRoot.width > 550) ? 18 : 14
                duration: (musicLoader && musicLoader.duration > 0) ? musicLoader.duration : 1
                accentColor: currentTheme ? currentTheme.accent : "#38bdf8"
                isLight: stageRoot.isLight
                musicLoader: stageRoot.musicLoader

                onDraggingChanged: {
                    stageRoot.isUserScrubbing = dragging
                    if (!dragging && musicLoader) {
                        stageRoot.requestSyncVinyl(musicLoader.position)
                    }
                }
                onSeekPositionChanged: (posMs) => {
                    stageRoot.requestSyncVinyl(posMs)
                }
                onSeekCommitted: (posMs) => {
                    stageRoot.requestSyncVinyl(posMs)
                }
            }

            // Timestamps (Current on Left, Total on Right - exactly matching Main.qml!)
            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: (musicLoader && musicLoader.precisePositionMs !== undefined)
                          ? formatTime(musicLoader.precisePositionMs)
                          : ((musicLoader && musicLoader.position !== undefined) ? formatTime(musicLoader.position) : "0:00")
                    color: currentTheme ? currentTheme.textSecondary : "#94a3b8"
                    font.pixelSize: (stageRoot.width > 550) ? 11 : 10
                    Layout.alignment: Qt.AlignLeft
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: (musicLoader && musicLoader.duration !== undefined) ? formatTime(musicLoader.duration) : "0:00"
                    color: currentTheme ? currentTheme.textSecondary : "#94a3b8"
                    font.pixelSize: (stageRoot.width > 550) ? 11 : 10
                    Layout.alignment: Qt.AlignRight
                }
            }
        }

        // ---------------- TIER 4: BOTTOM PLAYBACK & UTILITY BAR (FULL COCKPIT TRANSPORT) ----------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: (stageRoot.width > 550) ? 46 : 38
            Layout.fillHeight: false
            spacing: 4

            // Left Utility: Playlist Button
            CustomButton {
                id: stagePlaylistBtn
                iconSource: "qrc:/Icon/playlist.svg"
                iconSize: (stageRoot.width > 550) ? 22 : 18
                isLight: stageRoot.isLight
                Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                Layout.preferredHeight: Layout.preferredWidth
                onClicked: stageRoot.requestPlaylist()
            }

            Item { Layout.fillWidth: true } // Centering spacer

            // Center Transport Controls
            RowLayout {
                spacing: (stageRoot.width > 550) ? 10 : 6
                Layout.alignment: Qt.AlignHCenter

                CustomButton {
                    id: stageShuffle
                    iconSource: "qrc:/Icon/shuffle.svg"
                    iconSize: (stageRoot.width > 550) ? 18 : 15
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 34 : 28
                    Layout.preferredHeight: Layout.preferredWidth
                    opacity: (musicLoader && musicLoader.isShuffle) ? 1.0 : 0.5
                    onClicked: {
                        if (musicLoader) {
                            musicLoader.setShuffle(!musicLoader.isShuffle)
                        }
                    }
                }

                CustomButton {
                    id: stagePrevTrack
                    iconSource: "qrc:/Icon/next-track.svg"
                    iconRotation: 180
                    iconSize: (stageRoot.width > 550) ? 20 : 16
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth
                    onClicked: {
                        if (musicLoader) {
                            musicLoader.previousMusic()
                        }
                    }
                }

                // Prominent Play/Pause with Luxury Halo
                CustomButton {
                    id: stagePlayPause
                    iconSource: (musicLoader && musicLoader.deckActive) ? "qrc:/Icon/pause.svg" : "qrc:/Icon/play.svg"
                    iconSize: (stageRoot.width > 550) ? 24 : 20
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 44 : 36
                    Layout.preferredHeight: Layout.preferredWidth

                    // Subtle luxury frosted circle under play/pause
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: stagePlayPause.containsMouse
                               ? Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.28)
                               : stageRoot.pillFill
                        border.color: stagePlayPause.containsMouse
                                      ? (currentTheme ? currentTheme.accent : "#38bdf8")
                                      : stageRoot.pillBorder
                        border.width: 1
                        z: -1
                        Behavior on color { ColorAnimation { duration: 150 } }
                    }

                    onClicked: {
                        if (musicLoader) {
                            musicLoader.playPauseToggle()
                        }
                    }
                }

                CustomButton {
                    id: stageNextTrack
                    iconSource: "qrc:/Icon/next-track.svg"
                    iconSize: (stageRoot.width > 550) ? 20 : 16
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth
                    onClicked: {
                        if (musicLoader) {
                            musicLoader.nextMusic()
                        }
                    }
                }

                CustomButton {
                    id: stageReplayButton
                    iconSource: "qrc:/Icon/autoplay.svg"
                    iconSize: (stageRoot.width > 550) ? 18 : 15
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 34 : 28
                    Layout.preferredHeight: Layout.preferredWidth
                    readonly property int repMode: (musicLoader && musicLoader.repeatMode !== undefined)
                                                   ? musicLoader.repeatMode
                                                   : (musicLoader && musicLoader.isReplay ? 2 : 0)
                    opacity: repMode > 0 ? 1.0 : 0.45
                    onClicked: {
                        if (musicLoader) {
                            musicLoader.cycleRepeatMode()
                        }
                    }
                    Rectangle {
                        visible: stageReplayButton.repMode === 2
                        width: 12; height: 12; radius: 6
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 1
                        anchors.rightMargin: 1
                        color: stageRoot.accentCol
                        Text {
                            anchors.centerIn: parent
                            text: "1"
                            color: (stageRoot.currentTheme && stageRoot.currentTheme.isLight) ? "#FFFFFF" : "#0b0f17"
                            font.pixelSize: 8
                            font.weight: Font.Black
                        }
                    }
                    Rectangle {
                        width: 4; height: 4; radius: 2
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: stageRoot.accentCol
                        visible: stageReplayButton.repMode > 0
                    }
                }
            }

            Item { Layout.fillWidth: true } // Centering spacer

            // Right Utilities: Lyrics & Add
            RowLayout {
                spacing: (stageRoot.width > 550) ? 6 : 4
                Layout.alignment: Qt.AlignVCenter

                CustomButton {
                    id: stageLyricsBtn
                    iconSource: "qrc:/Icon/lyrics.svg"
                    iconSize: (stageRoot.width > 550) ? 20 : 16
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth
                    // Active indicator
                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: Qt.rgba(stageRoot.accentCol.r, stageRoot.accentCol.g, stageRoot.accentCol.b, 0.25)
                        border.color: currentTheme ? currentTheme.accent : "#38bdf8"
                        border.width: 1
                        z: -1
                    }
                    onClicked: stageRoot.requestClose()
                }

                CustomButton {
                    id: stagePlusBtn
                    iconSource: "qrc:/Icon/plus.svg"
                    iconSize: (stageRoot.width > 550) ? 20 : 16
                    isLight: stageRoot.isLight
                    Layout.preferredWidth: (stageRoot.width > 550) ? 36 : 30
                    Layout.preferredHeight: Layout.preferredWidth
                    onClicked: stageRoot.requestAddMenu(stagePlusBtn)
                }
            }
        }
    }

    // ---------------- TIMERS & CONNECTIONS ----------------
    Timer {
        id: autoResumeTimer
        interval: 4000
        repeat: false
        onTriggered: {
            stageRoot.isUserScrubbing = false
            if (stageRoot.activeLyricIndex >= 0) {
                lyricsListView.currentIndex = stageRoot.activeLyricIndex
            }
        }
    }

    onVisibleChanged: {
        if (visible && stageRoot.parsedLyrics.length > 0 && musicLoader) {
            var p = (musicLoader.precisePositionMs !== undefined) ? musicLoader.precisePositionMs : musicLoader.position
            stageRoot.updateActiveLyric(p)
        }
    }

    Connections {
        target: musicLoader
        function onPrecisePositionMsChanged() {
            if (!stageRoot.visible) return
            if (stageRoot.parsedLyrics.length > 0 && musicLoader) {
                stageRoot.updateActiveLyric(musicLoader.precisePositionMs)
            }
        }
        function onPositionChanged() {
            if (!stageRoot.visible) return
            if (stageRoot.parsedLyrics.length > 0 && musicLoader) {
                var p = (musicLoader.precisePositionMs !== undefined) ? musicLoader.precisePositionMs : musicLoader.position
                stageRoot.updateActiveLyric(p)
            }
        }
        function onCurrentSongChanged() {
            stageRoot.reloadLyrics()
        }
        function onParsedLyricsChanged() {
            stageRoot.reloadLyrics()
        }
        function onLatencyOffsetMsChanged() {
            stageRoot.showOffsetToast()
        }
    }

    Component.onCompleted: {
        stageRoot.reloadLyrics()
    }

    // ---------------- ENGINE HELPER FUNCTIONS ----------------
    function formatTime(ms) {
        var totalSec = Math.max(0, Math.floor(ms / 1000))
        var m = Math.floor(totalSec / 60)
        var s = totalSec % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    function reloadLyrics() {
        parsedLyrics = (musicLoader && musicLoader.parsedLyrics) ? musicLoader.parsedLyrics : []
        hasTimeSync = parsedLyrics.length > 0
        var hasWords = false
        for (var i = 0; i < parsedLyrics.length; ++i) {
            if (parsedLyrics[i].hasWordSync) {
                hasWords = true
                break
            }
        }
        hasWordSyncLyrics = hasWords
        if (musicLoader) {
            var p = (musicLoader.precisePositionMs !== undefined) ? musicLoader.precisePositionMs : musicLoader.position
            updateActiveLyric(p)
        } else {
            activeLyricIndex = -1
        }
    }

    // High performance binary search for active lyric line (< 0.01ms)
    function updateActiveLyric(pos) {
        if (!parsedLyrics || parsedLyrics.length === 0) {
            activeLyricIndex = -1
            return
        }

        var low = 0
        var high = parsedLyrics.length - 1
        var best = -1

        while (low <= high) {
            var mid = Math.floor((low + high) / 2)
            if (parsedLyrics[mid].timeMs <= pos) {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        if (best !== activeLyricIndex) {
            activeLyricIndex = best
            if (!isUserScrubbing) {
                var targetIdx = (best >= 0) ? best : 0
                lyricsListView.currentIndex = targetIdx
                lyricsListView.positionViewAtIndex(targetIdx, ListView.Center)
            }
        } else if (best === -1 && !isUserScrubbing && lyricsListView.currentIndex !== 0) {
            lyricsListView.currentIndex = 0
            lyricsListView.positionViewAtIndex(0, ListView.Center)
        }
    }

    function centerOnActiveLyric() {
        if (!isUserScrubbing && parsedLyrics && parsedLyrics.length > 0) {
            var targetIdx = (activeLyricIndex >= 0) ? activeLyricIndex : 0
            lyricsListView.currentIndex = targetIdx
            lyricsListView.positionViewAtIndex(targetIdx, ListView.Center)
        }
    }
}
