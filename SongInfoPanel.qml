import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

Item {
    id: infoPanel

    property var musicLoader: null
    property var currentTheme: null
    property int currentTab: 0 // 0: Details, 1: Lyrics & Sync

    signal requestClose()
    signal requestOpenStageLyrics()

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color accentSecCol: currentTheme ? currentTheme.accentSecondary : "#a855f7"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#334155" : "#CBD5E1"
    readonly property color fgMuted: isLight ? "#64748B" : "#94A3B8"
    readonly property color cardSurface: isLight ? "#B8EBE5D9" : "#56070B14"
    readonly property color pillFill: isLight ? "#120F172A" : "#14FFFFFF"
    readonly property color pillHover: isLight ? "#200F172A" : "#24FFFFFF"
    readonly property color pillBorder: isLight ? "#240F172A" : "#22FFFFFF"
    readonly property int syncOffsetMs: (musicLoader && musicLoader.latencyOffsetMs !== undefined) ? musicLoader.latencyOffsetMs : 0
    readonly property real effectiveSmoothPos: (musicLoader && musicLoader.precisePositionMs !== undefined) ? musicLoader.precisePositionMs : 0

    property var parsedLyrics: []
    property bool hasTimeSync: false
    property string cleanLyricsText: ""
    property int activeLyricIndex: -1

    function formatTime(ms) {
        var totalSeconds = Math.max(0, Math.floor(ms / 1000))
        var minutes = Math.floor(totalSeconds / 60)
        var seconds = totalSeconds % 60
        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds
    }

    function parseLyrics() {
        var list = (musicLoader && musicLoader.parsedLyrics) ? musicLoader.parsedLyrics : []
        parsedLyrics = list
        hasTimeSync = list.length > 0
        cleanLyricsText = (musicLoader && musicLoader.plainLyricsText) ? musicLoader.plainLyricsText : ""
        updateActiveLyric(effectiveSmoothPos)
    }

    function updateActiveLyric(posMs) {
        if (!hasTimeSync || parsedLyrics.length === 0) {
            activeLyricIndex = -1
            return
        }
        // precisePositionMs already incorporates DSP buffer latency and user syncOffsetMs.
        var eff = posMs
        var lo = 0, hi = parsedLyrics.length - 1, idx = -1
        while (lo <= hi) {
            var mid = (lo + hi) >> 1
            if (parsedLyrics[mid].timeMs <= eff) {
                idx = mid
                lo = mid + 1
            } else {
                hi = mid - 1
            }
        }
        if (idx !== activeLyricIndex) {
            activeLyricIndex = idx
            if (visible && currentTab === 1 && idx >= 0 && lrcList.visible) {
                lrcList.positionViewAtIndex(idx, ListView.Center)
            }
        }
    }

    onVisibleChanged: if (visible) parseLyrics()
    Component.onCompleted: parseLyrics()

    Connections {
        target: infoPanel.musicLoader
        function onCurrentSongChanged() { infoPanel.parseLyrics() }
        function onParsedLyricsChanged() { infoPanel.parseLyrics() }
        function onPrecisePositionMsChanged() {
            if (infoPanel.visible && infoPanel.currentTab === 1 && infoPanel.hasTimeSync) {
                infoPanel.updateActiveLyric(infoPanel.effectiveSmoothPos)
            }
        }
        function onLatencyOffsetMsChanged() {
            if (infoPanel.visible && infoPanel.currentTab === 1 && infoPanel.hasTimeSync) {
                infoPanel.updateActiveLyric(infoPanel.effectiveSmoothPos)
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 14

        // ================= 1. STUDIO HEADER BAR =================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 4
                Layout.preferredHeight: 18
                radius: 2
                color: infoPanel.accentCol
            }

            Text {
                text: "TRACK INSPECTOR & LINER NOTES"
                color: infoPanel.fgPrimary
                font.family: "Segoe UI"
                font.pixelSize: 13
                font.weight: Font.Bold
                font.letterSpacing: 1.0
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            // Segmented Tab Switcher: Track Details | Lyrics & Sync
            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: tabPillRow.implicitWidth + 8
                radius: 15
                color: infoPanel.pillFill
                border.color: infoPanel.pillBorder
                border.width: 1

                RowLayout {
                    id: tabPillRow
                    anchors.centerIn: parent
                    spacing: 4

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: dTabRow.implicitWidth + 16
                        radius: 11
                        color: infoPanel.currentTab === 0 ? infoPanel.accentCol : (dTabMa.containsMouse ? infoPanel.pillHover : "transparent")
                        RowLayout {
                            id: dTabRow; anchors.centerIn: parent; spacing: 5
                            AppIcon { name: "info"; size: 11; color: infoPanel.currentTab === 0 ? (infoPanel.isLight ? "#FFFFFF" : "#060911") : infoPanel.fgSecondary }
                            Text {
                                text: "DETAILS"
                                color: infoPanel.currentTab === 0 ? (infoPanel.isLight ? "#FFFFFF" : "#060911") : infoPanel.fgSecondary
                                font.family: "Segoe UI"; font.pixelSize: 10; font.bold: true
                            }
                        }
                        MouseArea {
                            id: dTabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: infoPanel.currentTab = 0
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: lTabRow.implicitWidth + 16
                        radius: 11
                        color: infoPanel.currentTab === 1 ? infoPanel.accentCol : (lTabMa.containsMouse ? infoPanel.pillHover : "transparent")
                        RowLayout {
                            id: lTabRow; anchors.centerIn: parent; spacing: 5
                            AppIcon { name: "lyrics"; size: 11; color: infoPanel.currentTab === 1 ? (infoPanel.isLight ? "#FFFFFF" : "#060911") : infoPanel.fgSecondary }
                            Text {
                                text: "LYRICS"
                                color: infoPanel.currentTab === 1 ? (infoPanel.isLight ? "#FFFFFF" : "#060911") : infoPanel.fgSecondary
                                font.family: "Segoe UI"; font.pixelSize: 10; font.bold: true
                            }
                        }
                        MouseArea {
                            id: lTabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: infoPanel.currentTab = 1
                        }
                    }
                }
            }

            // Launch Full Stage Lyrics Pill
            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: stageRow.implicitWidth + 16
                radius: 9
                color: stageBtnMa.containsMouse
                       ? Qt.rgba(infoPanel.accentCol.r, infoPanel.accentCol.g, infoPanel.accentCol.b, 0.25)
                       : infoPanel.pillFill
                border.color: stageBtnMa.containsMouse ? infoPanel.accentCol : infoPanel.pillBorder
                border.width: 1
                RowLayout {
                    id: stageRow; anchors.centerIn: parent; spacing: 5
                    AppIcon { name: "lyrics"; size: 12; color: infoPanel.accentCol }
                    Text {
                        text: "Stage Sing"
                        color: infoPanel.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
                MouseArea {
                    id: stageBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: infoPanel.requestOpenStageLyrics()
                }
            }

            // Close Modal Sheet Button
            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: 10
                color: closeMa.containsMouse ? "#38EF4444" : infoPanel.pillFill
                border.color: closeMa.containsMouse ? "#F87171" : infoPanel.pillBorder
                border.width: 1
                AppIcon { anchors.centerIn: parent; name: "close"; size: 12; color: infoPanel.fgPrimary }
                MouseArea {
                    id: closeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: infoPanel.requestClose()
                }
            }
        }

        // ================= 2. TAB 0: AUDIOPHILE TRACK DETAILS =================
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: infoPanel.currentTab === 0
            spacing: 14

            // Hero Track Card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 112
                radius: 14
                color: infoPanel.cardSurface
                border.color: infoPanel.pillBorder
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 16

                    Rectangle {
                        Layout.preferredWidth: 84
                        Layout.preferredHeight: 84
                        radius: 12
                        color: infoPanel.isLight ? "#DFD9CE" : "#0F172A"
                        border.color: Qt.rgba(infoPanel.accentCol.r, infoPanel.accentCol.g, infoPanel.accentCol.b, 0.55)
                        border.width: 1
                        clip: true

                        CrossfadeArt {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 11
                            pixmap: infoPanel.musicLoader ? infoPanel.musicLoader.albumArt : null
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 5

                        Text {
                            Layout.fillWidth: true
                            text: (infoPanel.musicLoader && infoPanel.musicLoader.currentTitle) ? infoPanel.musicLoader.currentTitle : "No Track"
                            color: infoPanel.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 19
                            font.weight: Font.Bold
                            elide: Text.ElideRight
                        }

                        Text {
                            Layout.fillWidth: true
                            text: (infoPanel.musicLoader && infoPanel.musicLoader.currentArtist) ? infoPanel.musicLoader.currentArtist : "Unknown Artist"
                            color: infoPanel.accentCol
                            font.family: "Segoe UI"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        RowLayout {
                            spacing: 8
                            Repeater {
                                model: [
                                    (infoPanel.musicLoader && infoPanel.musicLoader.currentFileFormat) ? infoPanel.musicLoader.currentFileFormat.toUpperCase() : "AUDIO",
                                    (infoPanel.musicLoader && infoPanel.musicLoader.currentFileSize) ? infoPanel.musicLoader.currentFileSize : "-",
                                    infoPanel.formatTime(infoPanel.musicLoader ? infoPanel.musicLoader.duration : 0)
                                ]
                                Rectangle {
                                    height: 20
                                    width: chipLbl.implicitWidth + 14
                                    radius: 6
                                    color: infoPanel.pillFill
                                    border.color: infoPanel.pillBorder
                                    Text {
                                        id: chipLbl; anchors.centerIn: parent
                                        text: modelData
                                        color: infoPanel.fgSecondary
                                        font.family: "Cascadia Mono"
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Detailed Metadata Specification Table
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: infoPanel.cardSurface
                border.color: infoPanel.pillBorder
                border.width: 1

                GridLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    columns: 2
                    columnSpacing: 18
                    rowSpacing: 8

                    Text { text: "ALBUM"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        text: (infoPanel.musicLoader && infoPanel.musicLoader.currentAlbum) ? infoPanel.musicLoader.currentAlbum : "-"
                        color: infoPanel.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true
                    }

                    Text { text: "COMPOSER"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        text: (infoPanel.musicLoader && infoPanel.musicLoader.currentComposer && infoPanel.musicLoader.currentComposer !== "") ? infoPanel.musicLoader.currentComposer : "-"
                        color: infoPanel.fgSecondary; font.family: "Segoe UI"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true
                    }

                    Text { text: "YEAR / GENRE"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        text: ((infoPanel.musicLoader && infoPanel.musicLoader.currentYear) ? infoPanel.musicLoader.currentYear : "-") + "  •  " +
                              ((infoPanel.musicLoader && infoPanel.musicLoader.currentGenre) ? infoPanel.musicLoader.currentGenre : "-")
                        color: infoPanel.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true
                    }

                    Text { text: "FILE NAME"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        text: (infoPanel.musicLoader && infoPanel.musicLoader.currentFileName) ? infoPanel.musicLoader.currentFileName : "-"
                        color: infoPanel.fgSecondary; font.family: "Cascadia Mono"; font.pixelSize: 11; elide: Text.ElideMiddle; Layout.fillWidth: true
                    }

                    Text { text: "SOURCE PATH"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        readonly property string fullPath: (infoPanel.musicLoader && infoPanel.musicLoader.currentFilePath) ? infoPanel.musicLoader.currentFilePath : ""
                        text: {
                            if (!fullPath) return "-"
                            var parts = fullPath.split("/")
                            return parts.length >= 2 ? ("…/" + parts[parts.length - 2] + "/" + parts[parts.length - 1]) : fullPath
                        }
                        color: infoPanel.accentCol
                        font.family: "Cascadia Mono"
                        font.pixelSize: 11
                        font.underline: locMouse.containsMouse
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                        ToolTip.visible: locMouse.containsMouse && fullPath.length > 0
                        ToolTip.text: fullPath + " (Click to reveal)"
                        MouseArea {
                            id: locMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (infoPanel.musicLoader) infoPanel.musicLoader.openCurrentFileLocation()
                        }
                    }

                    Text { text: "SIGNAL ROUTE"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        readonly property string routeText: (infoPanel.musicLoader && infoPanel.musicLoader.signalPathNodes && infoPanel.musicLoader.signalPathNodes.length > 0)
                                                            ? infoPanel.musicLoader.signalPathNodes.join(" -> ")
                                                            : "Direct PCM"
                        text: routeText
                        color: infoPanel.fgPrimary; font.family: "Cascadia Mono"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true
                        ToolTip.visible: routeHoverMa.containsMouse && truncated
                        ToolTip.text: routeText
                        MouseArea { id: routeHoverMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                    }

                    Text { text: "AUTOMIX MIR"; color: infoPanel.fgMuted; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 100 }
                    Text {
                        text: {
                            if (!infoPanel.musicLoader || infoPanel.musicLoader.currentBpm <= 0) return "Analyzing on demand"
                            var ml = infoPanel.musicLoader
                            var outroMs = ml.getTrackOutroStartMs(ml.currentFilePath)
                            var outroStr = outroMs > 0 ? ("Outro " + infoPanel.formatTime(outroMs)) : "Phrase Auto"
                            var keyPart = ml.currentCamelotKey ? (ml.currentCamelotKey + " (" + ml.currentMusicalKey + ")") : "-"
                            return ml.currentBpm.toFixed(1) + " BPM  •  " + keyPart + "  •  " + outroStr + "  •  " + ml.nextTrackMixPreview
                        }
                        color: infoPanel.accentCol; font.family: "Cascadia Mono"; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true
                    }
                }
            }
        }

        // ================= 3. TAB 1: SYNCHRONIZED LYRICS INSPECTOR =================
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: infoPanel.currentTab === 1
            radius: 14
            color: infoPanel.cardSurface
            border.color: infoPanel.pillBorder
            border.width: 1
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 8

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: infoPanel.hasTimeSync ? "TIME-SYNCED TIMELINE (CLICK LINE TO SEEK)" : "UNSYNCED LINER LYRICS"
                        color: infoPanel.fgMuted
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                        Layout.fillWidth: true
                    }

                    // Offset adjust pills (-25ms / reset / +25ms)
                    RowLayout {
                        visible: infoPanel.hasTimeSync
                        spacing: 4
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 22
                            radius: 6; color: mMa.containsMouse ? infoPanel.pillHover : infoPanel.pillFill
                            Text { anchors.centerIn: parent; text: "-"; color: infoPanel.fgPrimary; font.family: "Cascadia Mono"; font.pixelSize: 11; font.bold: true }
                            MouseArea { id: mMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (infoPanel.musicLoader) infoPanel.musicLoader.adjustLatencyOffset(-25) }
                        }
                        Rectangle {
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: offTxt.implicitWidth + 14
                            radius: 6; color: infoPanel.pillFill; border.color: infoPanel.pillBorder
                            Text { id: offTxt; anchors.centerIn: parent; text: (infoPanel.syncOffsetMs >= 0 ? "+" : "") + infoPanel.syncOffsetMs + "ms"; color: infoPanel.accentCol; font.family: "Cascadia Mono"; font.pixelSize: 10; font.bold: true }
                        }
                        Rectangle {
                            Layout.preferredWidth: 28
                            Layout.preferredHeight: 22
                            radius: 6; color: pMa.containsMouse ? infoPanel.pillHover : infoPanel.pillFill
                            Text { anchors.centerIn: parent; text: "+"; color: infoPanel.fgPrimary; font.family: "Cascadia Mono"; font.pixelSize: 11; font.bold: true }
                            MouseArea { id: pMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (infoPanel.musicLoader) infoPanel.musicLoader.adjustLatencyOffset(25) }
                        }
                    }
                }

                ListView {
                    id: lrcList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: infoPanel.hasTimeSync && infoPanel.parsedLyrics.length > 0
                    model: infoPanel.parsedLyrics
                    clip: true
                    spacing: 4

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool isCurrent: index === infoPanel.activeLyricIndex
                        width: lrcList.width
                        height: 36
                        radius: 9
                        color: isCurrent
                               ? Qt.rgba(infoPanel.accentCol.r, infoPanel.accentCol.g, infoPanel.accentCol.b, 0.20)
                               : (rowMa.containsMouse ? infoPanel.pillHover : "transparent")
                        border.color: isCurrent ? infoPanel.accentCol : "transparent"
                        border.width: isCurrent ? 1 : 0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 12

                            Text {
                                text: modelData.timeStr
                                color: isCurrent ? infoPanel.accentCol : infoPanel.fgMuted
                                font.family: "Cascadia Mono"
                                font.pixelSize: 10
                                font.bold: isCurrent
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.text
                                color: isCurrent ? infoPanel.fgPrimary : infoPanel.fgSecondary
                                font.family: "Segoe UI"
                                font.pixelSize: isCurrent ? 13 : 12
                                font.weight: isCurrent ? Font.Bold : Font.Normal
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: rowMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (infoPanel.musicLoader) infoPanel.musicLoader.setPosition(modelData.timeMs)
                        }
                    }
                }

                ScrollView {
                    id: unsyncedScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !infoPanel.hasTimeSync
                    clip: true

                    Text {
                        width: Math.max(100, unsyncedScroll.availableWidth - 12)
                        text: infoPanel.cleanLyricsText.length > 0 ? infoPanel.cleanLyricsText : "No embedded or .lrc lyrics found for this track."
                        color: infoPanel.cleanLyricsText.length > 0 ? infoPanel.fgPrimary : infoPanel.fgMuted
                        font.family: "Segoe UI"
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                        lineHeight: 1.45
                    }
                }
            }
        }

        // ================= 4. FOOTER BAR =================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: openExpRow.implicitWidth + 18
                radius: 9
                color: openExpMa.containsMouse ? (infoPanel.isLight ? "#1E0F172A" : "#24FFFFFF") : (infoPanel.isLight ? "#100F172A" : "#12FFFFFF")
                border.color: infoPanel.isLight ? "#240F172A" : "#24FFFFFF"
                border.width: 1
                RowLayout {
                    id: openExpRow; anchors.centerIn: parent; spacing: 6
                    AppIcon { name: "folder"; size: 12; color: infoPanel.accentCol }
                    Text { text: "Open File Location"; color: infoPanel.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                }
                MouseArea {
                    id: openExpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: if (infoPanel.musicLoader) infoPanel.musicLoader.openCurrentFileLocation()
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                Layout.preferredHeight: 30
                Layout.preferredWidth: 82
                radius: 9
                color: infoPanel.accentCol
                Text {
                    anchors.centerIn: parent
                    text: "Done"
                    color: ((0.299 * infoPanel.accentCol.r + 0.587 * infoPanel.accentCol.g + 0.114 * infoPanel.accentCol.b) > 0.54) ? "#060911" : "#FFFFFF"
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    font.bold: true
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: infoPanel.requestClose()
                }
            }
        }
    }
}
