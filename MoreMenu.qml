import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: rootMenu
    width: 248
    readonly property real maxAllowedHeight: parent ? Math.max(260, parent.height - 28) : 560
    implicitHeight: Math.min(contentColumn.implicitHeight + 18, maxAllowedHeight)
    height: implicitHeight
    visible: opacity > 0.01
    opacity: isOpen ? 1.0 : 0.0
    z: 100

    property bool isOpen: false
    property var musicLoader
    property var currentTheme: null
    property Item backdropSource: null
    property bool minimizeToTray: false
    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color accentReadable: isLight && (accentCol.r * 0.299 + accentCol.g * 0.587 + accentCol.b * 0.114) > 0.65 ? "#B45309" : accentCol
    readonly property color accentOnText: (accentCol.r * 0.299 + accentCol.g * 0.587 + accentCol.b * 0.114) > 0.62 ? "#0F172A" : "#FFFFFF"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#FFFFFF"
    readonly property color fgMuted: isLight ? "#475569" : "#94A3B8"
    readonly property color fgIcon: isLight ? "#334155" : "#CBD5E1"
    readonly property color dividerCol: isLight ? "#1A0F172A" : "#18FFFFFF"
    readonly property color rowHover: isLight ? "#140F172A" : "#20FFFFFF"
    readonly property color chipIdle: isLight ? "#100F172A" : "#18FFFFFF"

    signal requestAddFiles()
    signal requestAddFolder()
    signal requestSongInfo(int tab)
    signal requestToggleMiniDock()
    signal requestToggleDesktopLyrics()
    signal requestToggleGallery()
    signal requestToggleGalaxy()
    signal requestToggleCinema()
    signal requestSelectDeckMode(string mode)
    signal requestOpenPosterShare()
    signal requestOpenQuickTour()
    signal requestToggleCloseToTray()
    signal requestCommandPalette()
    signal requestQuitApp()

    Behavior on opacity {
        NumberAnimation { duration: 150; easing.type: Easing.InOutQuad }
    }

    function toggle(targetItem) {
        if (isOpen) {
            close()
        } else {
            open(targetItem)
        }
    }

    function open(targetItem) {
        var effH = Math.min(contentColumn.implicitHeight + 18, maxAllowedHeight)
        if (targetItem) {
            var pt = targetItem.mapToItem(null, 0, 0)
            var targetX = pt.x + targetItem.width - width
            var targetY = pt.y + targetItem.height + 6
            if (parent && targetY + effH > parent.height - 8) {
                targetY = pt.y - effH - 6
            }
            if (parent) {
                targetX = Math.max(8, Math.min(parent.width - width - 8, targetX))
                targetY = Math.max(8, Math.min(parent.height - effH - 8, targetY))
            }
            x = targetX
            y = targetY
        }
        if (menuScroll) menuScroll.contentY = 0
        isOpen = true
    }

    function close() {
        isOpen = false
    }

    Item {
        id: menuCard
        anchors.fill: parent

        FrostedSurface {
            anchors.fill: parent
            radius: 14
            tintColor: rootMenu.isLight ? "#F6F3EC" : "#090D18"
            tintOpacity: rootMenu.isLight ? 0.96 : 0.90
            borderColor: Qt.alpha(rootMenu.accentCol, 0.48)
            backdropSource: rootMenu.backdropSource
        }

        Flickable {
            id: menuScroll
            anchors.fill: parent
            anchors.margins: 7
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: contentColumn.implicitHeight
            interactive: contentHeight > height

            ScrollBar.vertical: ScrollBar {
                policy: menuScroll.contentHeight > menuScroll.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                width: 4
            }

            ColumnLayout {
                id: contentColumn
                width: menuScroll.width - (menuScroll.contentHeight > menuScroll.height ? 6 : 0)
                spacing: 4

            // 1. Cockpit Ambient Theme Selector
            Text {
                text: "CHỦ ĐỀ GIAO DIỆN"
                color: rootMenu.fgMuted
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 1
                Layout.leftMargin: 4
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                rowSpacing: 4
                columnSpacing: 4

                Repeater {
                    model: [
                        { name: "Cyan", index: 0, color: "#38bdf8" },
                        { name: "Amber", index: 1, color: "#f59e0b" },
                        { name: "Sport", index: 2, color: "#ef4444" },
                        { name: "Auto", index: 3, color: (musicLoader && musicLoader.albumDominantColor && musicLoader.albumDominantColor.valid) ? musicLoader.albumDominantColor : "#a855f7" },
                        { name: "Braun", index: 4, color: "#F5F3ED" },
                        { name: "Neon", index: 5, color: "#E879F9" }
                    ]
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        radius: 5
                        color: (musicLoader && musicLoader.themeIndex === modelData.index)
                               ? (rootMenu.isLight ? "#1E0F172A" : "#25ffffff")
                               : (themeArea.containsMouse ? rootMenu.rowHover : (rootMenu.isLight ? "#0C0F172A" : "#0dffffff"))
                        border.color: (musicLoader && musicLoader.themeIndex === modelData.index)
                                      ? (modelData.index === 4 ? "#EA580C" : modelData.color)
                                      : (rootMenu.isLight ? "#240F172A" : "#20ffffff")
                        border.width: (musicLoader && musicLoader.themeIndex === modelData.index) ? 2 : 1

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 3
                            Rectangle {
                                Layout.preferredWidth: 5
                                Layout.preferredHeight: 5
                                radius: 2
                                color: modelData.color
                                border.color: modelData.index === 4 ? "#64748B" : "transparent"
                                border.width: modelData.index === 4 ? 1 : 0
                            }
                            Text {
                                text: modelData.name
                                color: rootMenu.fgPrimary
                                font.pixelSize: 10
                                font.bold: (musicLoader && musicLoader.themeIndex === modelData.index)
                            }
                        }

                        MouseArea {
                            id: themeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (musicLoader) musicLoader.setThemeIndex(modelData.index)
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: rootMenu.dividerCol
            }

            // 2. Playback Speed
            Text {
                text: "TỐC ĐỘ PHÁT"
                color: rootMenu.fgMuted
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 1
                Layout.leftMargin: 4
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 3

                Repeater {
                    model: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        radius: 5
                        color: (musicLoader && Math.abs(musicLoader.playbackRate - modelData) < 0.05)
                               ? rootMenu.accentCol
                               : (speedArea.containsMouse ? rootMenu.rowHover : rootMenu.chipIdle)

                        Text {
                            anchors.centerIn: parent
                            text: modelData + "x"
                            color: (musicLoader && Math.abs(musicLoader.playbackRate - modelData) < 0.05) ? rootMenu.accentOnText : rootMenu.fgPrimary
                            font.pixelSize: 9
                            font.bold: true
                        }

                        MouseArea {
                            id: speedArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (musicLoader) musicLoader.setPlaybackRate(modelData)
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: rootMenu.dividerCol
            }

            // 3. Studio Playback Controls (Smart AutoMix, Sleep Timer, -14 LUFS Norm, Output Device)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                radius: 5
                color: crossfadeRowArea.containsMouse ? rootMenu.rowHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 6
                    AppIcon { name: "sparkles"; size: 12; color: (musicLoader && musicLoader.smartAutoMix) ? rootMenu.accentReadable : rootMenu.fgMuted }
                    Text { text: "Smart AutoMix"; color: rootMenu.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                    Rectangle {
                        readonly property bool isSmart: musicLoader && musicLoader.smartAutoMix
                        readonly property bool isClassic: musicLoader && !musicLoader.smartAutoMix && musicLoader.crossfadeSeconds > 0
                        readonly property bool isLiveMix: musicLoader && musicLoader.isAutoMixing
                        radius: 4
                        color: (isSmart || isClassic) ? Qt.alpha(rootMenu.accentCol, isLiveMix ? 0.36 : 0.22) : rootMenu.chipIdle
                        implicitWidth: cfValTxt.implicitWidth + 10
                        implicitHeight: 17
                        Text {
                            id: cfValTxt
                            anchors.centerIn: parent
                            text: {
                                if (!musicLoader) return "Off"
                                if (musicLoader.isAutoMixing) return "MIX " + Math.round(musicLoader.autoMixProgress * 100) + "%"
                                if (musicLoader.smartAutoMix) {
                                    var key = musicLoader.currentCamelotKey
                                    return key ? ("AI · " + key) : "AI Auto"
                                }
                                if (musicLoader.crossfadeSeconds > 0) return "Fade " + musicLoader.crossfadeSeconds + "s"
                                return "Off"
                            }
                            color: (parent.isSmart || parent.isClassic) ? rootMenu.accentReadable : rootMenu.fgMuted
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }
                }

                MouseArea {
                    id: crossfadeRowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (musicLoader) musicLoader.cycleAutoMixOrCrossfade()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                radius: 5
                color: sleepRowArea.containsMouse ? rootMenu.rowHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 6
                    AppIcon { name: "clock"; size: 12; color: rootMenu.isLight ? "#7C3AED" : "#A78BFA" }
                    Text { text: "Hẹn Giờ Tắt Nhạc"; color: rootMenu.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                    Rectangle {
                        radius: 4
                        color: (musicLoader && musicLoader.sleepTimerMinutes > 0) ? "#28a78bfa" : rootMenu.chipIdle
                        implicitWidth: sleepValTxt.implicitWidth + 10
                        implicitHeight: 17
                        Text {
                            id: sleepValTxt
                            anchors.centerIn: parent
                            text: (musicLoader && musicLoader.sleepTimerMinutes > 0) ? (musicLoader.sleepTimerMinutes + "m") : "Off"
                            color: (musicLoader && musicLoader.sleepTimerMinutes > 0) ? (rootMenu.isLight ? "#6D28D9" : "#c4b5fd") : rootMenu.fgMuted
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }
                }

                MouseArea {
                    id: sleepRowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!musicLoader) return
                        var steps = [0, 15, 30, 45, 60]
                        var cur = musicLoader.sleepTimerMinutes
                        var next = 15
                        for (var i = 0; i < steps.length; ++i) {
                            if (cur < steps[i]) { next = steps[i]; break }
                            if (i === steps.length - 1) next = 0
                        }
                        if (cur >= 60) next = 0
                        musicLoader.setSleepTimer(next)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                radius: 5
                color: pomoRowArea.containsMouse ? rootMenu.rowHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 6
                    AppIcon { name: "flame"; size: 12; color: "#FB7185" }
                    Text { text: "Focus Pomodoro"; color: rootMenu.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                    Rectangle {
                        radius: 4
                        readonly property int pMode: musicLoader ? musicLoader.pomodoroMode : 0
                        readonly property int pSec: musicLoader ? musicLoader.pomodoroRemainingSec : 0
                        color: pMode > 0 ? Qt.alpha(rootMenu.accentCol, 0.22) : rootMenu.chipIdle
                        implicitWidth: pomoValTxt.implicitWidth + 10
                        implicitHeight: 17
                        Text {
                            id: pomoValTxt
                            anchors.centerIn: parent
                            text: {
                                if (!musicLoader || musicLoader.pomodoroMode === 0) return "25/5 Off"
                                var mm = Math.floor(musicLoader.pomodoroRemainingSec / 60)
                                var ss = musicLoader.pomodoroRemainingSec % 60
                                return (musicLoader.pomodoroMode === 1 ? "F " : "B ") + mm + ":" + (ss < 10 ? "0" : "") + ss
                            }
                            color: (musicLoader && musicLoader.pomodoroMode > 0) ? rootMenu.accentReadable : rootMenu.fgMuted
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }
                    }
                }

                MouseArea {
                    id: pomoRowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!musicLoader) return
                        if (musicLoader.pomodoroMode === 0) musicLoader.startPomodoro(25, 5)
                        else musicLoader.stopPomodoro()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                radius: 5
                color: normRowArea.containsMouse ? rootMenu.rowHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 6
                    AppIcon { name: "eq"; size: 12; color: rootMenu.fgMuted }
                    Text { text: "Normalize (-14 LUFS)"; color: rootMenu.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                    Rectangle {
                        radius: 4
                        readonly property bool isOn: musicLoader && musicLoader.dspEngine && musicLoader.dspEngine.loudnessNormalization
                        color: isOn ? "#2822c55e" : rootMenu.chipIdle
                        implicitWidth: normValTxt.implicitWidth + 10
                        implicitHeight: 17
                        Text {
                            id: normValTxt
                            anchors.centerIn: parent
                            text: parent.isOn ? "ON" : "OFF"
                            color: parent.isOn ? (rootMenu.isLight ? "#15803D" : "#4ade80") : rootMenu.fgMuted
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }
                }

                MouseArea {
                    id: normRowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (musicLoader && musicLoader.dspEngine) {
                            musicLoader.dspEngine.loudnessNormalization = !musicLoader.dspEngine.loudnessNormalization
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                radius: 5
                color: devRowArea.containsMouse ? rootMenu.rowHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 6
                    AppIcon { name: "volumeHigh"; size: 12; color: rootMenu.fgMuted }
                    Text { text: "Thiết Bị Phát"; color: rootMenu.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11 }
                    Text {
                        readonly property var devs: (musicLoader && musicLoader.audioOutputDevices) ? musicLoader.audioOutputDevices : []
                        readonly property int devIdx: (musicLoader && musicLoader.currentAudioDeviceIndex >= 0) ? musicLoader.currentAudioDeviceIndex : 0
                        text: (devs.length > 0 && devIdx < devs.length) ? devs[devIdx] : "System Default"
                        color: rootMenu.accentReadable
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignRight
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    id: devRowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!musicLoader) return
                        musicLoader.refreshAudioOutputDevices()
                        var devs = musicLoader.audioOutputDevices
                        if (devs && devs.length > 1) {
                            var nextIdx = (musicLoader.currentAudioDeviceIndex + 1) % devs.length
                            musicLoader.setCurrentAudioDeviceIndex(nextIdx)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                radius: 5
                color: trayCloseArea.containsMouse ? rootMenu.rowHover : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 6
                    AppIcon { name: "close"; size: 11; color: rootMenu.fgMuted }
                    Text { text: "Khi Đóng Cửa Sổ (X)"; color: rootMenu.fgPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                    Rectangle {
                        radius: 4
                        color: rootMenu.minimizeToTray ? "#2838BDF8" : "#28EF4444"
                        implicitWidth: trayCloseTxt.implicitWidth + 10
                        implicitHeight: 17
                        Text {
                            id: trayCloseTxt
                            anchors.centerIn: parent
                            text: rootMenu.minimizeToTray ? "TRAY" : "QUIT"
                            color: rootMenu.minimizeToTray ? (rootMenu.isLight ? "#0369A1" : "#7DD3FC") : (rootMenu.isLight ? "#DC2626" : "#FCA5A5")
                            font.pixelSize: 9
                            font.weight: Font.Bold
                        }
                    }
                }

                MouseArea {
                    id: trayCloseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: rootMenu.requestToggleCloseToTray()
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: rootMenu.dividerCol
            }

            // 4. Library & View Actions
            Repeater {
                model: [
                    { icon: "filePlus", label: "Thêm File Nhạc...", action: "addFiles" },
                    { icon: "folderPlus", label: "Thêm Thư Mục Nhạc...", action: "addFolder" },
                    { icon: "folder", label: "Mở Thư Mục Chứa Bài", action: "openFolder" },
                    { icon: "repeat", label: "Quét Lại Thư Viện Nhạc", action: "rescan" },
                    { icon: "sparkles", label: "AI Master Bài Hiện Tại", action: "studioMaster" },
                    { icon: "eq", label: "Keylock Giữ Tông Giọng", action: "keylockToggle" },
                    { icon: "lyrics", label: "Cửa Sổ Lời & Karaoke", action: "lyrics" },
                    { icon: "info", label: "Chi Tiết Bài Hát", action: "details" },
                    { icon: "search", label: "Bảng Lệnh Nhanh (Ctrl+K)", action: "palette" },
                    { icon: "vinyl", label: "Mâm Đĩa Than Direct-Drive", action: "deckVinyl" },
                    { icon: "cassette", label: "Đầu Băng Cassette C-90", action: "deckCassette" },
                    { icon: "vinyl", label: "Máy Băng Cối 10.5\" Open-Reel", action: "deckOpenReel" },
                    { icon: "cover", label: "Bìa Đĩa 3D & Liner Notes", action: "deckCover" },
                    { icon: "galaxy", label: "Sonic Galaxy (X)", action: "galaxy" },
                    { icon: "popout", label: "Mini Dock Nổi (D)", action: "minidock" },
                    { icon: "lyrics", label: "Thanh Lời Nổi Desktop (G)", action: "desktopLyrics" },
                    { icon: "grid", label: "Gallery & Gu Nhạc", action: "gallery" },
                    { icon: "maximize", label: "Sân Khấu Toàn Màn (F11)", action: "cinema" },
                    { icon: "camera", label: "Tạo Thẻ Câu Hát", action: "poster" },
                    { icon: "help", label: "Hướng Dẫn Nhanh (?)", action: "tour" },
                    { icon: "close", label: "Thoát Ứng Dụng (Ctrl+Q)", action: "quit" }
                ]

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22
                    radius: 5
                    color: actionItemArea.containsMouse ? rootMenu.rowHover : "transparent"

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 7
                        AppIcon { name: modelData.icon; size: 12; color: modelData.action === "quit" ? (rootMenu.isLight ? "#DC2626" : "#F87171") : rootMenu.fgIcon }
                        Text {
                            text: modelData.label
                            color: rootMenu.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        id: actionItemArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            switch (modelData.action) {
                            case "addFiles":
                                rootMenu.requestAddFiles()
                                break
                            case "addFolder":
                                rootMenu.requestAddFolder()
                                break
                            case "openFolder":
                                if (musicLoader) musicLoader.openCurrentFileLocation()
                                break
                            case "rescan":
                                if (musicLoader) musicLoader.ScanMusicFiles()
                                break
                            case "studioMaster":
                                if (musicLoader) musicLoader.masterCurrentTrackInStudio()
                                break
                            case "keylockToggle":
                                if (musicLoader && musicLoader.dspEngine) {
                                    musicLoader.dspEngine.keylockEnabled = !musicLoader.dspEngine.keylockEnabled
                                }
                                break
                            case "lyrics":
                                rootMenu.requestSongInfo(1)
                                break
                            case "details":
                                rootMenu.requestSongInfo(0)
                                break
                            case "palette":
                                rootMenu.requestCommandPalette()
                                break
                            case "deckVinyl":
                                rootMenu.requestSelectDeckMode("vinyl")
                                break
                            case "deckCassette":
                                rootMenu.requestSelectDeckMode("cassette")
                                break
                            case "deckOpenReel":
                                rootMenu.requestSelectDeckMode("open_reel")
                                break
                            case "deckCover":
                                rootMenu.requestSelectDeckMode("cover")
                                break
                            case "galaxy":
                                rootMenu.requestToggleGalaxy()
                                break
                            case "minidock":
                                rootMenu.requestToggleMiniDock()
                                break
                            case "desktopLyrics":
                                rootMenu.requestToggleDesktopLyrics()
                                break
                            case "gallery":
                                rootMenu.requestToggleGallery()
                                break
                            case "cinema":
                                rootMenu.requestToggleCinema()
                                break
                            case "poster":
                                rootMenu.requestOpenPosterShare()
                                break
                            case "tour":
                                rootMenu.requestOpenQuickTour()
                                break
                            case "quit":
                                rootMenu.requestQuitApp()
                                break
                            }
                            rootMenu.close()
                        }
                    }
                }
            }
        }
        }
    }
}
