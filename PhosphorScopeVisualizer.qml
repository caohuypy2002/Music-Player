import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import CustomImage 1.0

Item {
    id: scopeRoot

    property var dspEngine: null
    property var currentTheme: null
    property bool playing: false
    property bool activeVisual: true

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property bool _windowFocused: !Window.window || Window.window.active
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color accentOnText: (accentCol.r * 0.299 + accentCol.g * 0.587 + accentCol.b * 0.114) > 0.58 ? "#060911" : "#FFFFFF"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#334155" : "#CBD5E1"
    readonly property color fgMuted: isLight ? "#64748B" : "#94A3B8"
    readonly property color pillFill: isLight ? "#140F172A" : "#16FFFFFF"
    readonly property color pillBorder: isLight ? "#240F172A" : "#26FFFFFF"

    property int scopeMode: 0 // 0: SPLIT, 1: GONIOMETER, 2: OSCILLOSCOPE
    property int phosphorColorIdx: 0 // 0: EMERALD/BRAUN, 1: CYAN/COBALT, 2: AMBER/FOREST
    property bool frozen: false
    property int timebaseZoom: 1 // 1, 2, 4
    property bool peakHoldEnabled: true
    property real phaseCorr: dspEngine ? Math.max(-1.0, Math.min(1.0, dspEngine.stereoCorrelation)) : 0.0
    readonly property real truePeakDb: dspEngine ? dspEngine.truePeakDb : -60.0
    readonly property real momentaryLufs: dspEngine ? dspEngine.momentaryLufs : -60.0

    readonly property var phosphorPalettes: [
        { name: "EMERALD", core: "#6EE7B7", glow: "#10B981", aux: "#38BDF8" },
        { name: "CYAN", core: "#7DD3FC", glow: "#0284C7", aux: "#A855F7" },
        { name: "AMBER", core: "#FDE68A", glow: "#F59E0B", aux: "#FB7185" }
    ]
    readonly property var lightPalettes: [
        { name: "BRAUN", core: "#0F172A", glow: "#475569", aux: "#EA580C" },
        { name: "COBALT", core: "#1D4ED8", glow: "#3B82F6", aux: "#0F766E" },
        { name: "FOREST", core: "#166534", glow: "#15803D", aux: "#B45309" }
    ]
    readonly property var activePal: (isLight ? lightPalettes : phosphorPalettes)[phosphorColorIdx]

    function requestCleanPaint() {
        gpuScope.clearTrails()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // Top Scope Mode & Phosphor Palette Strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Row {
                spacing: 4
                Repeater {
                    model: [
                        { idx: 0, label: "SPLIT" },
                        { idx: 1, label: "GONIOMETER" },
                        { idx: 2, label: "OSCILLOSCOPE" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: scopeRoot.scopeMode === modelData.idx
                        height: 24
                        width: modeTxt.implicitWidth + 16
                        radius: 12
                        color: sel ? scopeRoot.accentCol : (modeMa.containsMouse ? "#28FFFFFF" : scopeRoot.pillFill)
                        border.color: sel ? scopeRoot.accentCol : scopeRoot.pillBorder
                        border.width: 1
                        Text {
                            id: modeTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: sel ? scopeRoot.accentOnText : scopeRoot.fgSecondary
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                        MouseArea {
                            id: modeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: scopeRoot.scopeMode = modelData.idx
                            ToolTip.visible: containsMouse
                            ToolTip.delay: 400
                            ToolTip.text: modelData.idx === 0
                                ? "Chia đôi Goniometer (pha Stereo) + Oscilloscope (dạng sóng)"
                                : (modelData.idx === 1
                                   ? "Chế độ Goniometer: phân tích độ rộng & tương quan pha M/S"
                                   : "Chế độ Oscilloscope: soi dạng sóng kênh L / R theo thời gian thực")
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Studio Controls: FREEZE + Timebase (1x/2x/4x) + Goniometer PEAK Hold
            Row {
                spacing: 4

                // Freeze / Hold Button
                Rectangle {
                    height: 22
                    width: freezeTxt.implicitWidth + 14
                    radius: 11
                    color: scopeRoot.frozen
                           ? "#28F59E0B"
                           : (freezeMa.containsMouse ? (scopeRoot.isLight ? "#200F172A" : "#22FFFFFF") : scopeRoot.pillFill)
                    border.color: scopeRoot.frozen ? "#F59E0B" : scopeRoot.pillBorder
                    border.width: 1
                    Text {
                        id: freezeTxt
                        anchors.centerIn: parent
                        text: scopeRoot.frozen ? "HOLD" : "FREEZE"
                        color: scopeRoot.frozen ? (scopeRoot.isLight ? "#B45309" : "#FDE68A") : scopeRoot.fgSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                    MouseArea {
                        id: freezeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: scopeRoot.frozen = !scopeRoot.frozen
                        ToolTip.visible: containsMouse
                        ToolTip.delay: 400
                        ToolTip.text: "Đóng băng / Tiếp tục dạng sóng để soi chi tiết"
                    }
                }

                // Timebase Zoom (1x / 2x / 4x)
                Repeater {
                    model: [1, 2, 4]
                    delegate: Rectangle {
                        required property int modelData
                        readonly property bool sel: scopeRoot.timebaseZoom === modelData
                        height: 22
                        width: zoomTxt.implicitWidth + 10
                        radius: 11
                        color: sel
                               ? Qt.rgba(scopeRoot.accentCol.r, scopeRoot.accentCol.g, scopeRoot.accentCol.b, scopeRoot.isLight ? 0.16 : 0.24)
                               : (zoomMa.containsMouse ? (scopeRoot.isLight ? "#200F172A" : "#22FFFFFF") : scopeRoot.pillFill)
                        border.color: sel ? scopeRoot.accentCol : scopeRoot.pillBorder
                        border.width: 1
                        Text {
                            id: zoomTxt
                            anchors.centerIn: parent
                            text: modelData + "x"
                            color: sel ? (scopeRoot.isLight ? "#C2410C" : scopeRoot.accentCol) : scopeRoot.fgMuted
                            font.family: "Cascadia Mono"
                            font.pixelSize: 8
                            font.bold: true
                        }
                        MouseArea {
                            id: zoomMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: scopeRoot.timebaseZoom = modelData
                            ToolTip.visible: containsMouse
                            ToolTip.delay: 400
                            ToolTip.text: "Phóng đại trục thời gian Oscilloscope (" + modelData + "x)"
                        }
                    }
                }

                // Goniometer Peak Hold Vector Toggle
                Rectangle {
                    visible: scopeRoot.scopeMode !== 2
                    height: 22
                    width: peakTxt.implicitWidth + 12
                    radius: 11
                    color: scopeRoot.peakHoldEnabled
                           ? Qt.rgba(scopeRoot.accentCol.r, scopeRoot.accentCol.g, scopeRoot.accentCol.b, scopeRoot.isLight ? 0.14 : 0.20)
                           : (peakMa.containsMouse ? (scopeRoot.isLight ? "#200F172A" : "#22FFFFFF") : scopeRoot.pillFill)
                    border.color: scopeRoot.peakHoldEnabled ? scopeRoot.accentCol : scopeRoot.pillBorder
                    border.width: 1
                    Text {
                        id: peakTxt
                        anchors.centerIn: parent
                        text: "PEAK"
                        color: scopeRoot.peakHoldEnabled ? (scopeRoot.isLight ? "#C2410C" : scopeRoot.accentCol) : scopeRoot.fgMuted
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                    MouseArea {
                        id: peakMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: scopeRoot.peakHoldEnabled = !scopeRoot.peakHoldEnabled
                        ToolTip.visible: containsMouse
                        ToolTip.delay: 400
                        ToolTip.text: "Bật/tắt đường bao đỉnh Peak Hold trên Goniometer"
                    }
                }
            }

            // Trace Ink / CRT Phosphor Dye Selector (Dark & Light Modes)
            Row {
                spacing: 4
                Repeater {
                    model: scopeRoot.isLight ? scopeRoot.lightPalettes : scopeRoot.phosphorPalettes
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool sel: scopeRoot.phosphorColorIdx === index
                        readonly property color pillAccent: Qt.color(scopeRoot.isLight ? modelData.core : modelData.glow)
                        height: 22
                        width: phosRow.implicitWidth + 14
                        radius: 11
                        color: sel
                               ? Qt.rgba(pillAccent.r, pillAccent.g, pillAccent.b, scopeRoot.isLight ? 0.14 : 0.22)
                               : (palMa.containsMouse ? (scopeRoot.isLight ? "#200F172A" : "#22FFFFFF") : scopeRoot.pillFill)
                        border.color: sel ? modelData.core : scopeRoot.pillBorder
                        border.width: 1
                        Row {
                            id: phosRow
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: modelData.core
                            }
                            Text {
                                text: modelData.name
                                color: sel ? modelData.core : scopeRoot.fgMuted
                                font.family: "Cascadia Mono"
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: palMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: scopeRoot.phosphorColorIdx = index
                            ToolTip.visible: containsMouse
                            ToolTip.delay: 400
                            ToolTip.text: "Đổi bảng màu nét vẽ Scope: " + modelData.name
                        }
                    }
                }
            }
        }

        // Real-PCM CRT Phosphor Scope Frame
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 14
            color: scopeRoot.isLight ? "#EAE4D7" : "#040A0E"
            border.color: scopeRoot.isLight ? "#300F172A" : "#2E38BDF8"
            border.width: 1
            clip: true

            GpuScopeItem {
                id: gpuScope
                anchors.fill: parent
                anchors.margins: 6
                dspEngine: scopeRoot.dspEngine
                mode: scopeRoot.scopeMode
                playing: scopeRoot.playing
                lightMode: scopeRoot.isLight
                activeVisual: scopeRoot.activeVisual && scopeRoot._windowFocused && scopeRoot.visible
                frozen: scopeRoot.frozen
                timebaseZoom: scopeRoot.timebaseZoom
                peakHoldEnabled: scopeRoot.peakHoldEnabled
                coreColor: scopeRoot.activePal.core
                glowColor: scopeRoot.activePal.glow
                auxColor: scopeRoot.activePal.aux
                gridColor: scopeRoot.isLight ? "#240F172A" : "#2494A3B8"
                gridBoldColor: scopeRoot.isLight ? "#3D0F172A" : "#3E94A3B8"

                readonly property real splitX: Math.round(width * 0.43)
                readonly property real gW: scopeRoot.scopeMode === 0 ? (splitX - 10) : (width - 8)
                readonly property real gH: height - 8
                readonly property real gCx: 4 + gW * 0.5
                readonly property real gCy: 4 + gH * 0.5
                readonly property real gRad: Math.max(24, Math.min(gW, gH) * 0.44)
                readonly property real gDiag: gRad * 0.7071
                readonly property color lblCol: scopeRoot.isLight ? "#940F172A" : "#85E2E8F0"

                // Static zero-CPU graticule labels (Goniometer)
                Text {
                    visible: scopeRoot.scopeMode !== 2 && gpuScope.width >= 60
                    x: gpuScope.gCx - width * 0.5
                    y: gpuScope.gCy - gpuScope.gRad - height - 2
                    text: "M"; color: gpuScope.lblCol; font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                }
                Text {
                    visible: scopeRoot.scopeMode !== 2 && gpuScope.width >= 60
                    x: gpuScope.gCx - gpuScope.gDiag - width - 2
                    y: gpuScope.gCy - gpuScope.gDiag - height * 0.5
                    text: "+L"; color: gpuScope.lblCol; font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                }
                Text {
                    visible: scopeRoot.scopeMode !== 2 && gpuScope.width >= 60
                    x: gpuScope.gCx + gpuScope.gDiag + 3
                    y: gpuScope.gCy - gpuScope.gDiag - height * 0.5
                    text: "+R"; color: gpuScope.lblCol; font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                }
                Text {
                    visible: scopeRoot.scopeMode !== 2 && gpuScope.width >= 60
                    x: gpuScope.gCx + gpuScope.gRad + 4
                    y: gpuScope.gCy - height * 0.5
                    text: "S"; color: gpuScope.lblCol; font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                }

                // Static zero-CPU channel tags (Oscilloscope)
                Row {
                    visible: scopeRoot.scopeMode !== 1 && gpuScope.width >= 60
                    x: (scopeRoot.scopeMode === 0 ? gpuScope.splitX + 14 : 10)
                    y: 8
                    spacing: 8
                    Text {
                        text: "L CH"
                        color: scopeRoot.isLight ? scopeRoot.activePal.core : gpuScope.lblCol
                        font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                    }
                    Text {
                        text: "R CH"
                        color: scopeRoot.activePal.aux
                        font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                    }
                }

                // Frozen-state indicator badge
                Rectangle {
                    visible: scopeRoot.frozen
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 8
                    height: 20
                    width: frozenBadgeTxt.implicitWidth + 14
                    radius: 10
                    color: scopeRoot.isLight ? "#E8FEF3C7" : "#D8291B07"
                    border.color: "#F59E0B"
                    border.width: 1
                    Text {
                        id: frozenBadgeTxt
                        anchors.centerIn: parent
                        text: "ĐÃ ĐÓNG BĂNG · " + scopeRoot.timebaseZoom + "x"
                        color: scopeRoot.isLight ? "#92400E" : "#FDE68A"
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                }

                // Clear paused-state indicator
                Rectangle {
                    visible: !scopeRoot.playing && !scopeRoot.frozen
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10
                    height: 24
                    width: pausedScopeTxt.implicitWidth + 20
                    radius: 12
                    color: scopeRoot.isLight ? "#D8F5F3ED" : "#C80B121D"
                    border.color: scopeRoot.pillBorder
                    border.width: 1
                    Text {
                        id: pausedScopeTxt
                        anchors.centerIn: parent
                        text: "Đang tạm dừng — nhấn Play để xem sóng PCM thực"
                        color: scopeRoot.fgSecondary
                        font.family: "Segoe UI"
                        font.pixelSize: 10
                    }
                }
            }
        }

        // Bottom Stereo Phase Correlation Meter (-1.0 ... 0 ... +1.0)
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "CORRELATION"
                color: scopeRoot.fgMuted
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
            }

            Text {
                text: "-1"
                color: "#FB7185"
                font.family: "Cascadia Mono"
                font.pixelSize: 9
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 12

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 6
                    radius: 3
                    color: scopeRoot.isLight ? "#200F172A" : "#1E293B"

                    // Center 0 tick
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 10
                        color: scopeRoot.fgMuted
                    }

                    // Active Correlation Bar from center 0 toward -1 or +1
                    Rectangle {
                        readonly property real cVal: scopeRoot.phaseCorr
                        readonly property real midX: parent.width * 0.5
                        readonly property real tipX: midX + cVal * (parent.width * 0.5)
                        x: Math.min(midX, tipX)
                        width: Math.max(2, Math.abs(tipX - midX))
                        height: parent.height
                        radius: 3
                        color: cVal >= 0.0 ? (scopeRoot.isLight ? "#15803D" : "#34D399") : "#F43F5E"
                    }
                }
            }

            Text {
                text: "+1"
                color: scopeRoot.isLight ? "#15803D" : "#34D399"
                font.family: "Cascadia Mono"
                font.pixelSize: 9
            }

            Text {
                readonly property string corrStatus: scopeRoot.phaseCorr > 0.82 ? "MONO-SAFE"
                                                   : (scopeRoot.phaseCorr >= 0.0 ? "WIDE STEREO" : "OUT OF PHASE")
                text: (scopeRoot.phaseCorr >= 0 ? "+" : "") + scopeRoot.phaseCorr.toFixed(2) + " · " + corrStatus
                color: scopeRoot.phaseCorr >= 0.0 ? scopeRoot.fgSecondary : "#FB7185"
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
            }

            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 12; color: scopeRoot.pillBorder }

            Text {
                readonly property string tpStr: scopeRoot.truePeakDb <= -59.5
                    ? "-∞"
                    : ((scopeRoot.truePeakDb >= 0.0 ? "+" : "") + scopeRoot.truePeakDb.toFixed(1))
                text: "TP " + tpStr + "dB"
                color: scopeRoot.truePeakDb > -0.5 ? "#FB7185" : scopeRoot.fgSecondary
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
            }

            Text {
                readonly property string lufsStr: scopeRoot.momentaryLufs <= -59.5
                    ? "-∞"
                    : scopeRoot.momentaryLufs.toFixed(1)
                text: lufsStr + " LUFS"
                color: scopeRoot.fgMuted
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
            }
        }
    }
}
