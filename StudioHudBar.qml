import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: hudRoot

    property var musicLoader
    property var currentTheme
    property Item backdropSource: null
    property real vinylRotation: 0.0
    property real armElevation: 1.0
    property real layoutWidth: width
    property bool liveRefreshAllowed: true

    signal requestOpenMiniDock()
    signal requestToggleMoreMenu(var anchorItem)

    readonly property var dsp: musicLoader ? musicLoader.dspEngine : null
    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color accentReadable: isLight && (accentCol.r * 0.299 + accentCol.g * 0.587 + accentCol.b * 0.114) > 0.65 ? "#B45309" : accentCol
    readonly property color fgPrimary: isLight ? "#0F172A" : "#E2E8F0"
    readonly property color fgStrong: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgMuted: isLight ? "#475569" : "#94A3B8"
    readonly property color fgLabel: isLight ? "#64748B" : "#64748B"
    readonly property color fgSecondary: isLight ? "#334155" : "#CBD5E1"
    readonly property color chipIdle: isLight ? "#100F172A" : "#14FFFFFF"
    readonly property color chipHover: isLight ? "#1C0F172A" : "#28FFFFFF"
    readonly property color chipBorder: isLight ? "#240F172A" : "#28FFFFFF"
    readonly property color dividerCol: isLight ? "#220F172A" : "#20FFFFFF"
    readonly property real liveRpm: dsp ? dsp.currentRpm : 0.0
    readonly property real liveCrest: dsp ? dsp.crestFactorDb : 12.0
    readonly property real liveRms: dsp ? (dsp.rmsEnergy * 100.0) : 0.0
    readonly property real headroomDb: Math.max(0.0, 24.0 - liveRms * 0.24)
    readonly property int motorMode: dsp ? dsp.motorMode : 0
    readonly property int cartType: dsp ? dsp.cartridgeType : 0
    readonly property bool tubeOn: dsp ? (dsp.tubeWarmth > 0.05) : false
    readonly property bool camActive: dsp ? dsp.stylusCamActive : false
    readonly property bool abActive: musicLoader ? (musicLoader.loopStartMs >= 0) : false
    readonly property bool keylockOn: dsp ? dsp.keylockEnabled : true
    readonly property bool compactHud: hudRoot.layoutWidth < 1260
    readonly property bool tightHud: hudRoot.layoutWidth < 1100

    implicitHeight: 54
    height: 54

    FrostedSurface {
        anchors.fill: parent
        radius: 14
        tintColor: hudRoot.isLight ? "#F2EFE8" : "#0B111E"
        tintOpacity: hudRoot.isLight ? 0.92 : 0.78
        borderColor: hudRoot.isLight ? "#240F172A" : "#26FFFFFF"
        backdropSource: hudRoot.backdropSource
        liveRefreshAllowed: hudRoot.liveRefreshAllowed
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: hudRoot.compactHud ? 10 : 14
        anchors.rightMargin: hudRoot.compactHud ? 10 : 12
        spacing: hudRoot.compactHud ? 8 : 12

        // Fixed-width Tabular Monospace Telemetry Strip (Zero horizontal digits jitter)
        RowLayout {
            id: leftTelemetryRow
            spacing: hudRoot.compactHud ? 10 : 14
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: false

            Column {
                spacing: 1
                Text {
                    text: hudRoot.compactHud ? "RPM" : "PLATTER RPM"
                    color: "#64748B"
                    font.family: "Segoe UI"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                }
                Text {
                    text: hudRoot.liveRpm.toFixed(2)
                    color: Math.abs(hudRoot.liveRpm) > 0.05 ? hudRoot.accentReadable : hudRoot.fgMuted
                    font.family: "Cascadia Mono"
                    font.pixelSize: 12
                    font.bold: true
                    width: 46
                }
            }

            Rectangle {
                visible: !hudRoot.tightHud
                Layout.preferredWidth: 1
                Layout.preferredHeight: 24
                color: hudRoot.dividerCol
            }

            Column {
                spacing: 1
                visible: !hudRoot.compactHud
                Text {
                    text: "CREST"
                    color: hudRoot.fgLabel
                    font.family: "Segoe UI"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                }
                Text {
                    text: hudRoot.liveCrest.toFixed(1) + "dB"
                    color: hudRoot.fgPrimary
                    font.family: "Cascadia Mono"
                    font.pixelSize: 12
                    width: 52
                }
            }

            Column {
                spacing: 1
                visible: !hudRoot.compactHud
                Text {
                    text: "HDRM"
                    color: hudRoot.fgLabel
                    font.family: "Segoe UI"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                }
                Text {
                    text: hudRoot.headroomDb.toFixed(1) + "dB"
                    color: hudRoot.fgPrimary
                    font.family: "Cascadia Mono"
                    font.pixelSize: 12
                    width: 52
                }
            }

            Column {
                spacing: 1
                visible: !hudRoot.tightHud
                Text {
                    text: "RMS"
                    color: hudRoot.fgLabel
                    font.family: "Segoe UI"
                    font.pixelSize: 9
                    font.weight: Font.Bold
                }
                Text {
                    text: Math.round(hudRoot.liveRms).toString().padStart(2, "0") + "%"
                    color: hudRoot.fgPrimary
                    font.family: "Cascadia Mono"
                    font.pixelSize: 12
                    width: 34
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 24
                color: hudRoot.dividerCol
                visible: automixHudChip.visible
            }

            // Smart AutoMix Key / BPM Telemetry Readout
            Rectangle {
                id: automixHudChip
                visible: Boolean(hudRoot.musicLoader && (hudRoot.musicLoader.currentBpm > 0 || hudRoot.musicLoader.isAutoMixing) && hudRoot.layoutWidth >= 780)
                readonly property int chipW: Math.min(hudRoot.compactHud ? 155 : 220, amHudCol.implicitWidth + 14)
                Layout.preferredHeight: 30
                Layout.preferredWidth: chipW
                Layout.maximumWidth: chipW
                radius: 8
                readonly property bool mixLive: Boolean(hudRoot.musicLoader && hudRoot.musicLoader.isAutoMixing)
                readonly property bool mixSmart: Boolean(hudRoot.musicLoader && hudRoot.musicLoader.smartAutoMix)
                color: mixLive
                    ? Qt.alpha(hudRoot.accentCol, 0.28)
                    : (amHudMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle)
                border.color: mixLive ? hudRoot.accentReadable : (mixSmart ? Qt.alpha(hudRoot.accentCol, 0.50) : hudRoot.chipBorder)
                border.width: 1

                RowLayout {
                    id: amHudCol
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 10, implicitWidth)
                    spacing: 5
                    AppIcon {
                        name: "sparkles"
                        size: 11
                        color: automixHudChip.mixSmart || automixHudChip.mixLive ? hudRoot.accentReadable : hudRoot.fgMuted
                    }
                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: {
                            if (!hudRoot.musicLoader) return ""
                            if (automixHudChip.mixLive) {
                                return "AUTOMIX " + Math.round(hudRoot.musicLoader.autoMixProgress * 100) + "%"
                            }
                            var cam = hudRoot.musicLoader.currentCamelotKey || "--"
                            var bpm = Math.round(hudRoot.musicLoader.currentBpm)
                            var tag = automixHudChip.mixSmart ? (cam + " · " + bpm + " BPM")
                                                             : (hudRoot.musicLoader.crossfadeSeconds > 0 ? ("FADE " + hudRoot.musicLoader.crossfadeSeconds + "S") : "GAPLESS")
                            return tag
                        }
                        color: automixHudChip.mixLive ? hudRoot.fgStrong : (automixHudChip.mixSmart ? (hudRoot.isLight ? hudRoot.accentReadable : Qt.lighter(hudRoot.accentCol, 1.42)) : hudRoot.fgMuted)
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }

                ToolTip.visible: amHudMa.containsMouse
                ToolTip.text: hudRoot.musicLoader ? ("AutoMix: " + (hudRoot.musicLoader.nextTrackMixPreview || "Click to cycle")) : "AutoMix"

                MouseArea {
                    id: amHudMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (hudRoot.musicLoader) hudRoot.musicLoader.cycleAutoMixOrCrossfade()
                }
            }

            // In-App AI Studio Ingest Live Status Chip
            Rectangle {
                id: studioIngestChip
                visible: Boolean(hudRoot.musicLoader
                                 && (hudRoot.musicLoader.aiIngestActive || hudRoot.musicLoader.aiIngestStatus.length > 0)
                                 && hudRoot.layoutWidth >= 900)
                readonly property int chipW: Math.min(hudRoot.compactHud ? 130 : 220, studioIngestRow.implicitWidth + 14)
                Layout.preferredHeight: 30
                Layout.preferredWidth: chipW
                Layout.maximumWidth: chipW
                radius: 8
                readonly property bool isWorking: Boolean(hudRoot.musicLoader && hudRoot.musicLoader.aiIngestActive)
                color: isWorking
                       ? Qt.alpha(hudRoot.accentCol, 0.24)
                       : (studioIngestMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle)
                border.color: isWorking ? hudRoot.accentReadable : (hudRoot.isLight ? "#400284C7" : "#3038BDF8")
                border.width: 1

                RowLayout {
                    id: studioIngestRow
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 10, implicitWidth)
                    spacing: 5
                    AppIcon {
                        name: "sparkles"
                        size: 11
                        color: studioIngestChip.isWorking ? (hudRoot.isLight ? "#B45309" : "#FDE047") : hudRoot.accentReadable
                    }
                    Text {
                        text: hudRoot.musicLoader ? hudRoot.musicLoader.aiIngestStatus : ""
                        color: hudRoot.fgStrong
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                ToolTip.visible: studioIngestMa.containsMouse
                ToolTip.text: isWorking ? "Click to cancel AI Studio mastering queue" : "Click to dismiss status"

                MouseArea {
                    id: studioIngestMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!hudRoot.musicLoader) return
                        if (hudRoot.musicLoader.aiIngestActive) {
                            hudRoot.musicLoader.cancelStudioIngest()
                        } else {
                            hudRoot.musicLoader.clearAiIngestStatus()
                        }
                    }
                }
            }
        }

        // Clipped & Smoothly Scrollable Analog Hardware Controls Strip (Guarantees Zero Overlap at Any Width)
        Flickable {
            id: rightControlsFlick
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            Layout.alignment: Qt.AlignVCenter
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.HorizontalFlick
            interactive: contentWidth > width
            contentHeight: 32
            contentWidth: rightControlsRow.implicitWidth

            RowLayout {
                id: rightControlsRow
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, rightControlsFlick.width - implicitWidth)
                spacing: hudRoot.compactHud ? 6 : 8

                // Motor Torque: Direct / Belt / Mag-Lev
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: motorRow.implicitWidth + (hudRoot.compactHud ? 12 : 16)
                    radius: 9
                    color: motorMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle
                    border.color: hudRoot.chipBorder
                    border.width: 1
                    RowLayout {
                        id: motorRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon { name: "vinyl"; size: 12; color: hudRoot.accentReadable }
                        Text {
                            text: hudRoot.motorMode === 0 ? "DIRECT" : (hudRoot.motorMode === 1 ? "BELT" : "MAG-LEV")
                            color: hudRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: motorMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.dsp) hudRoot.dsp.motorMode = (hudRoot.dsp.motorMode + 1) % 3
                    }
                }

                // Backspin trigger
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: spinRow.implicitWidth + (hudRoot.compactHud ? 12 : 14)
                    radius: 9
                    color: spinMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle
                    border.color: hudRoot.chipBorder
                    border.width: 1
                    RowLayout {
                        id: spinRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon { name: "prev"; size: 11; color: hudRoot.fgPrimary }
                        Text {
                            visible: !hudRoot.tightHud
                            text: hudRoot.compactHud ? "SPIN" : "BACKSPIN"
                            color: hudRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    ToolTip.visible: spinMa.containsMouse
                    ToolTip.text: "Trigger DJ Turntable Backspin"
                    MouseArea {
                        id: spinMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.dsp) hudRoot.dsp.triggerBackspin(-4.0)
                    }
                }

                // Cartridge: AUTO (Album-Sync Direct) / WARM (2M Red) / WIDE (MC Shibata 3D) / CLUB (Concorde DJ)
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: cartRow.implicitWidth + (hudRoot.compactHud ? 12 : 14)
                    radius: 9
                    color: cartMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle
                    border.color: hudRoot.cartType === 3 ? (hudRoot.isLight ? "#0284C7" : "#38BDF8")
                                : (hudRoot.cartType === 2 ? (hudRoot.isLight ? "#CA8A04" : "#FACC15")
                                : (hudRoot.cartType === 1 ? (hudRoot.isLight ? "#DC2626" : "#F87171") : Qt.alpha(hudRoot.accentCol, 0.65)))
                    border.width: 1
                    RowLayout {
                        id: cartRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: hudRoot.cartType === 3
                                  ? (hudRoot.compactHud ? "CLUB" : "CLUB DJ")
                                  : (hudRoot.cartType === 2
                                     ? (hudRoot.compactHud ? "WIDE" : "WIDE MC")
                                     : (hudRoot.cartType === 1
                                        ? (hudRoot.compactHud ? "WARM" : "WARM 2M")
                                        : "AUTO"))
                            color: hudRoot.cartType === 3 ? (hudRoot.isLight ? "#0369A1" : "#7DD3FC")
                                 : (hudRoot.cartType === 2 ? (hudRoot.isLight ? "#A16207" : "#FDE047")
                                 : (hudRoot.cartType === 1 ? (hudRoot.isLight ? "#B91C1C" : "#FCA5A5") : (hudRoot.isLight ? hudRoot.accentReadable : Qt.lighter(hudRoot.accentCol, 1.25))))
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: cartMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.dsp) hudRoot.dsp.cycleCartridgeMode()
                        ToolTip.visible: containsMouse
                        ToolTip.text: hudRoot.cartType === 0
                                      ? "Stylus AUTO: Đổi màu theo bìa bài hát · Bit-Exact Direct (nhấn để đổi chất âm)"
                                      : (hudRoot.cartType === 1
                                         ? "Stylus WARM (2M Red): Vocal & Mid-Bass ấm áp (+3.6 dB @ 115 Hz)"
                                         : (hudRoot.cartType === 2
                                            ? "Stylus WIDE (MC Shibata): Sân khấu Stereo 3D (+38% Side + Air 8.5 kHz)"
                                            : "Stylus CLUB (Concorde DJ): Sub-Bass +5 dB @ 65 Hz + Mono-Bass + Đèn rọi rãnh"))
                    }
                }

                // 12AX7 Tube Preamp with Live Miniature Glow Filament Indicator
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: tubeRow.implicitWidth + (hudRoot.compactHud ? 12 : 16)
                    radius: 9
                    color: hudRoot.tubeOn ? Qt.rgba(249/255, 115/255, 22/255, 0.25) : (tubeMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle)
                    border.color: hudRoot.tubeOn ? (hudRoot.isLight ? "#EA580C" : "#FB923C") : hudRoot.chipBorder
                    border.width: 1
                    RowLayout {
                        id: tubeRow
                        anchors.centerIn: parent
                        spacing: 4
                        Rectangle {
                            Layout.preferredWidth: 6
                            Layout.preferredHeight: 6
                            radius: 3
                            color: hudRoot.tubeOn ? "#FDE047" : (hudRoot.isLight ? "#94A3B8" : "#475569")
                            border.color: hudRoot.tubeOn ? "#F97316" : (hudRoot.isLight ? "#64748B" : "#334155")
                            border.width: 1
                        }
                        Text {
                            text: hudRoot.tubeOn ? (hudRoot.compactHud ? "TUBE ON" : "TUBE 12AX7 ON") : (hudRoot.compactHud ? "TUBE" : "TUBE OFF")
                            color: hudRoot.tubeOn ? (hudRoot.isLight ? "#C2410C" : "#FDBA74") : hudRoot.fgSecondary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: tubeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.dsp) hudRoot.dsp.tubeWarmth = (hudRoot.dsp.tubeWarmth > 0.05) ? 0.0 : 0.65
                    }
                }

                // 100x Micro-Cam Toggle
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: camRow.implicitWidth + (hudRoot.compactHud ? 12 : 14)
                    radius: 9
                    color: hudRoot.camActive ? Qt.alpha(hudRoot.accentCol, 0.26) : (camMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle)
                    border.color: hudRoot.camActive ? hudRoot.accentReadable : hudRoot.chipBorder
                    border.width: 1
                    RowLayout {
                        id: camRow
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon { name: "microcam"; size: 12; color: hudRoot.camActive ? hudRoot.accentReadable : hudRoot.fgSecondary }
                        Text {
                            visible: !hudRoot.tightHud
                            text: hudRoot.compactHud ? "CAM" : "MICRO-CAM"
                            color: hudRoot.camActive ? hudRoot.accentReadable : hudRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: camMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.dsp) hudRoot.dsp.stylusCamActive = !hudRoot.dsp.stylusCamActive
                    }
                }

                // A-B Loop Quick Button
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: abLbl.implicitWidth + 14
                    radius: 9
                    color: hudRoot.abActive ? Qt.alpha(hudRoot.accentCol, 0.24) : (abMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle)
                    border.color: hudRoot.abActive ? hudRoot.accentReadable : hudRoot.chipBorder
                    border.width: 1
                    Text {
                        id: abLbl
                        anchors.centerIn: parent
                        text: {
                            if (!hudRoot.musicLoader || hudRoot.musicLoader.loopStartMs < 0) return "A-B"
                            if (hudRoot.musicLoader.loopEndMs < 0) return "A→"
                            return "A-B ON"
                        }
                        color: hudRoot.abActive ? hudRoot.accentReadable : hudRoot.fgSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                    }
                    MouseArea {
                        id: abMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.musicLoader) hudRoot.musicLoader.toggleAbLoopStep()
                    }
                }

                // WSOLA Pitch Keylock Toggle
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: keylockLbl.implicitWidth + 12
                    radius: 9
                    color: hudRoot.keylockOn
                           ? Qt.alpha(hudRoot.accentCol, 0.24)
                           : (keylockMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle)
                    border.color: hudRoot.keylockOn ? hudRoot.accentReadable : hudRoot.chipBorder
                    border.width: 1
                    Text {
                        id: keylockLbl
                        anchors.centerIn: parent
                        text: hudRoot.keylockOn ? (hudRoot.compactHud ? "KEY" : "KEYLOCK") : (hudRoot.compactHud ? "PITCH" : "VARISPEED")
                        color: hudRoot.keylockOn ? (hudRoot.isLight ? hudRoot.accentReadable : Qt.lighter(hudRoot.accentCol, 1.45)) : hudRoot.fgSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                    }
                    ToolTip.visible: keylockMa.containsMouse
                    ToolTip.text: hudRoot.keylockOn ? "WSOLA Pitch Keylock ON (tempo changes keep musical key)" : "Turntable Varispeed (tempo shifts pitch)"
                    MouseArea {
                        id: keylockMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (hudRoot.dsp) hudRoot.dsp.keylockEnabled = !hudRoot.dsp.keylockEnabled
                    }
                }

                // Mini Dock Float Toggle
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: 30
                    radius: 9
                    color: dockMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle
                    border.color: hudRoot.chipBorder
                    border.width: 1
                    AppIcon { anchors.centerIn: parent; name: "popout"; size: 13; color: hudRoot.fgPrimary }
                    ToolTip.visible: dockMa.containsMouse
                    ToolTip.text: "Floating Mini Dock (D)"
                    MouseArea {
                        id: dockMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: hudRoot.requestOpenMiniDock()
                    }
                }

                // More Actions Button
                Rectangle {
                    id: hudMoreBtn
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: 30
                    radius: 9
                    color: hudMoreMa.containsMouse ? hudRoot.chipHover : hudRoot.chipIdle
                    border.color: hudRoot.chipBorder
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: "•••"
                        color: hudRoot.fgPrimary
                        font.pixelSize: 12
                        font.bold: true
                    }
                    MouseArea {
                        id: hudMoreMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: hudRoot.requestToggleMoreMenu(hudMoreBtn)
                    }
                }
            }
        }
    }
}
