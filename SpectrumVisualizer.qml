import QtQuick
import QtQuick.Layouts
import CustomImage 1.0

Item {
    id: spectrumRoot

    property var dspEngine: null
    property var currentTheme: null
    property bool activeVisual: true
    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    property color accentColor: currentTheme ? currentTheme.accent : "#38bdf8"
    property color accentSecondary: currentTheme ? currentTheme.accentSecondary : "#60a5fa"
    readonly property bool updatesEnabled: activeVisual && visible && (!Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized))
    property int vizMode: 0 // 0: BARS, 1: SCOPE (Phosphor Oscilloscope), 2: MIRROR (Symmetrical Spline)

    function cssRgba(col, a) {
        return "rgba(" + Math.round(col.r * 255) + "," + Math.round(col.g * 255) + "," + Math.round(col.b * 255) + "," + a.toFixed(3) + ")"
    }

    readonly property var bandFrequencies: [
        "25", "32", "40", "50", "63", "80", "100", "125",
        "160", "200", "250", "315", "400", "500", "630", "800",
        "1k", "1.2k", "1.6k", "2k", "2.5k", "3.1k", "4k", "5k",
        "6.3k", "8k", "10k", "12k", "14k", "16k", "18k", "20k"
    ]

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: spectrumRoot.isLight ? "#C8E8E2D6" : "#BA070B14"
        border.color: spectrumRoot.isLight ? "#240F172A" : "#24FFFFFF"
        border.width: 1

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Header Telemetry Bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 8
                    Layout.preferredHeight: 8
                    radius: 4
                    color: (dspEngine && dspEngine.isClipping) ? "#EF4444" : spectrumRoot.accentColor
                }

                Text {
                    text: spectrumRoot.vizMode === 0
                          ? "32-BAND FFT SPECTRUM • BARK SCALE"
                          : (spectrumRoot.vizMode === 1
                             ? "CALIBRATED PHOSPHOR OSCILLOSCOPE"
                             : "SYMMETRICAL SPECTRAL WAVEFORM")
                    color: spectrumRoot.isLight ? "#0F172A" : "#CBD5E1"
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 1.0
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                // Multi-Mode Segmented Pill: BARS | SCOPE | MIRROR
                Rectangle {
                    Layout.preferredHeight: 24
                    Layout.preferredWidth: modeRow.implicitWidth + 6
                    radius: 12
                    color: spectrumRoot.isLight ? "#140F172A" : "#12FFFFFF"
                    border.color: spectrumRoot.isLight ? "#240F172A" : "#24FFFFFF"
                    border.width: 1

                    RowLayout {
                        id: modeRow
                        anchors.centerIn: parent
                        spacing: 2

                        Repeater {
                            model: [
                                { label: "BARS", idx: 0 },
                                { label: "SCOPE", idx: 1 },
                                { label: "MIRROR", idx: 2 }
                            ]
                            Rectangle {
                                required property var modelData
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: mlbl.implicitWidth + 12
                                radius: 9
                                color: spectrumRoot.vizMode === modelData.idx
                                       ? spectrumRoot.accentColor
                                       : (mMa.containsMouse ? (spectrumRoot.isLight ? "#200F172A" : "#22FFFFFF") : "transparent")

                                Text {
                                    id: mlbl
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    color: spectrumRoot.vizMode === modelData.idx ? (spectrumRoot.isLight ? "#FFFFFF" : "#060911") : (spectrumRoot.isLight ? "#334155" : "#CBD5E1")
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                                MouseArea {
                                    id: mMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: spectrumRoot.vizMode = modelData.idx
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    spacing: 6

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: bassTxt.implicitWidth + 14
                        radius: 6
                        color: spectrumRoot.isLight ? "#140F172A" : "#14FFFFFF"
                        border.color: spectrumRoot.isLight ? "#240F172A" : "#22FFFFFF"
                        Text {
                            id: bassTxt
                            anchors.centerIn: parent
                            text: "BASS " + Math.round((dspEngine ? dspEngine.bassEnergy : 0) * 100) + "%"
                            color: spectrumRoot.accentColor
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: midTxt.implicitWidth + 14
                        radius: 6
                        color: spectrumRoot.isLight ? "#140F172A" : "#14FFFFFF"
                        border.color: spectrumRoot.isLight ? "#240F172A" : "#22FFFFFF"
                        Text {
                            id: midTxt
                            anchors.centerIn: parent
                            text: "MID " + Math.round((dspEngine ? dspEngine.midEnergy : 0) * 100) + "%"
                            color: spectrumRoot.accentSecondary
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 22
                        Layout.preferredWidth: trebTxt.implicitWidth + 14
                        radius: 6
                        color: spectrumRoot.isLight ? "#140F172A" : "#14FFFFFF"
                        border.color: spectrumRoot.isLight ? "#240F172A" : "#22FFFFFF"
                        Text {
                            id: trebTxt
                            anchors.centerIn: parent
                            text: "TREB " + Math.round((dspEngine ? dspEngine.trebleEnergy : 0) * 100) + "%"
                            color: spectrumRoot.isLight ? "#334155" : "#E2E8F0"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }
            }

            // Spectrum Plotting Canvas
            Item {
                id: spectrumArea
                Layout.fillWidth: true
                Layout.fillHeight: true

                // Subtle Horizontal Reference Grid
                Column {
                    anchors.fill: parent
                    anchors.bottomMargin: 20
                    spacing: (height - 4) / 4
                    Repeater {
                        model: 5
                        Rectangle {
                            width: spectrumArea.width
                            height: 1
                            color: index === 0 ? "#18F43F5E" : (spectrumRoot.isLight ? "#180F172A" : "#14FFFFFF")
                        }
                    }
                }

                // Mode 0: 32 Calibrated FFT Pill Bars
                Row {
                    id: barsRow
                    visible: spectrumRoot.vizMode === 0
                    anchors.fill: parent
                    anchors.bottomMargin: 20
                    spacing: 4

                    readonly property real barW: Math.max(4, Math.floor((spectrumArea.width - (31 * spacing)) / 32))

                    Repeater {
                        model: 32

                        Item {
                            required property int index
                            width: barsRow.barW
                            height: barsRow.height

                            // Gentle bass headroom roll-off (< 120Hz) + perceptual compression so lows don't saturate ceiling
                            readonly property real headroomCalib: index < 5 ? 0.78 : (index < 12 ? 0.90 : 1.0)
                            readonly property real rawVal: (spectrumRoot.updatesEnabled && dspEngine && dspEngine.bands && dspEngine.bands.length > index)
                                                           ? dspEngine.bands[index] : 0.0
                            readonly property real peakVal: (spectrumRoot.updatesEnabled && dspEngine && dspEngine.peakBands && dspEngine.peakBands.length > index)
                                                            ? dspEngine.peakBands[index] : 0.0
                            readonly property real shapedVal: spectrumRoot.updatesEnabled ? Math.max(0.0, Math.min(1.0, Math.pow(rawVal * headroomCalib, 0.82))) : 0.0
                            readonly property real shapedPeak: spectrumRoot.updatesEnabled ? Math.max(0.0, Math.min(1.0, Math.pow(peakVal * headroomCalib, 0.82))) : 0.0

                            // Muted Pillar Channel Backdrop
                            Rectangle {
                                anchors.fill: parent
                                radius: Math.min(4, width * 0.45)
                                color: spectrumRoot.isLight ? "#160F172A" : "#0BFFFFFF"
                            }

                            // Active Vertical Gradient Pillar
                            Rectangle {
                                id: activeBar
                                width: parent.width
                                height: Math.max(2, Math.round(parent.height * parent.shapedVal))
                                anchors.bottom: parent.bottom
                                radius: Math.min(4, width * 0.45)
                                clip: true

                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: parent.parent.shapedVal > 0.88 ? "#FB7185" : spectrumRoot.accentColor }
                                    GradientStop { position: 0.45; color: spectrumRoot.accentSecondary }
                                    GradientStop { position: 1.0; color: Qt.rgba(spectrumRoot.accentColor.r, spectrumRoot.accentColor.g, spectrumRoot.accentColor.b, 0.25) }
                                }
                            }

                            // Crisp LED Peak Hold Cap Marker
                            Rectangle {
                                width: parent.width
                                height: 2.5
                                radius: 1.25
                                visible: parent.shapedPeak > 0.02
                                color: parent.shapedPeak > 0.88 ? "#FB7185" : (spectrumRoot.isLight ? "#0F172A" : "#F8FAFC")
                                opacity: 0.92
                                y: Math.max(0, Math.round(parent.height * (1.0 - parent.shapedPeak)) - 2)
                            }
                        }
                    }
                }

                // Mode 1: Hardware-Accelerated GPU Phosphor Oscilloscope
                GpuScopeItem {
                    id: scopeCanvas
                    visible: spectrumRoot.vizMode === 1
                    anchors.fill: parent
                    anchors.bottomMargin: 20
                    dspEngine: spectrumRoot.dspEngine
                    mode: 3
                    playing: spectrumRoot.updatesEnabled
                    lightMode: spectrumRoot.isLight
                    activeVisual: spectrumRoot.updatesEnabled && visible
                    coreColor: spectrumRoot.isLight ? "#0F172A" : Qt.alpha(spectrumRoot.accentColor, 0.96)
                    glowColor: spectrumRoot.isLight ? "#475569" : Qt.alpha(spectrumRoot.accentColor, 0.34)
                    auxColor: spectrumRoot.accentSecondary
                    gridColor: spectrumRoot.isLight ? "#180F172A" : "#10FFFFFF"
                    gridBoldColor: spectrumRoot.isLight ? "#300F172A" : "#24FFFFFF"
                }

                // Mode 2: Symmetrical Mirror Spectral Waveform (30 FPS throttled)
                Canvas {
                    id: mirrorCanvas
                    visible: spectrumRoot.vizMode === 2
                    anchors.fill: parent
                    anchors.bottomMargin: 20
                    renderStrategy: Canvas.Cooperative
                    property bool _frameSkip: false

                    Connections {
                        target: spectrumRoot.dspEngine
                        function onSpectrumUpdated() {
                            if (!spectrumRoot.updatesEnabled || !mirrorCanvas.visible) return
                            mirrorCanvas._frameSkip = !mirrorCanvas._frameSkip
                            if (!mirrorCanvas._frameSkip) mirrorCanvas.requestPaint()
                        }
                    }
                    Timer {
                        id: mirrorResizeTimer
                        interval: 65
                        repeat: false
                        onTriggered: if (spectrumRoot.updatesEnabled && mirrorCanvas.visible && mirrorCanvas.width >= 40) mirrorCanvas.requestPaint()
                    }
                    onVisibleChanged: if (visible) requestPaint()
                    onWidthChanged: if (visible) mirrorResizeTimer.restart()
                    Connections {
                        target: spectrumRoot
                        function onAccentColorChanged() { if (mirrorCanvas.visible) mirrorCanvas.requestPaint() }
                    }

                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        if (width < 40 || height < 20) return

                        var midY = height * 0.5
                        var bands = (spectrumRoot.dspEngine && spectrumRoot.dspEngine.bands) ? spectrumRoot.dspEngine.bands : []
                        var count = Math.max(2, bands.length > 0 ? bands.length : 32)
                        var xs = [], amps = []
                        for (var i = 0; i < count; i++) {
                            var cal = i < 5 ? 0.78 : (i < 12 ? 0.90 : 1.0)
                            var v = (i < bands.length) ? Math.max(0.0, Math.min(1.0, Math.pow(bands[i] * cal, 0.80))) : 0.02
                            xs.push((i / (count - 1)) * width)
                            amps.push(Math.max(2.0, v * (height * 0.45)))
                        }

                        var grad = ctx.createLinearGradient(0, 0, 0, height)
                        grad.addColorStop(0.0, spectrumRoot.cssRgba(spectrumRoot.accentColor, 0.72))
                        grad.addColorStop(0.5, spectrumRoot.cssRgba(spectrumRoot.accentSecondary, 0.16))
                        grad.addColorStop(1.0, spectrumRoot.cssRgba(spectrumRoot.accentColor, 0.72))

                        ctx.beginPath()
                        ctx.moveTo(xs[0], midY - amps[0])
                        for (var k = 0; k < count - 1; k++) {
                            var cxMid = (xs[k] + xs[k + 1]) * 0.5
                            var cyMid = ((midY - amps[k]) + (midY - amps[k + 1])) * 0.5
                            ctx.quadraticCurveTo(xs[k], midY - amps[k], cxMid, cyMid)
                        }
                        ctx.lineTo(xs[count - 1], midY - amps[count - 1])
                        ctx.lineTo(xs[count - 1], midY + amps[count - 1])
                        for (var r = count - 1; r > 0; r--) {
                            var cxMid2 = (xs[r] + xs[r - 1]) * 0.5
                            var cyMid2 = ((midY + amps[r]) + (midY + amps[r - 1])) * 0.5
                            ctx.quadraticCurveTo(xs[r], midY + amps[r], cxMid2, cyMid2)
                        }
                        ctx.lineTo(xs[0], midY + amps[0])
                        ctx.closePath()
                        ctx.fillStyle = grad
                        ctx.fill()

                        ctx.strokeStyle = spectrumRoot.cssRgba(spectrumRoot.accentColor, 0.92)
                        ctx.lineWidth = 1.6
                        ctx.stroke()

                        ctx.strokeStyle = "rgba(255, 255, 255, 0.16)"
                        ctx.lineWidth = 1
                        ctx.beginPath()
                        ctx.moveTo(0, midY)
                        ctx.lineTo(width, midY)
                        ctx.stroke()
                    }
                }

                // Bottom Axis Legend Strip (Frequency Bark Scale for Bars/Mirror, Timebase for Oscilloscope)
                Row {
                    visible: spectrumRoot.vizMode !== 1
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 16
                    spacing: 4

                    Repeater {
                        model: 32
                        Item {
                            required property int index
                            width: barsRow.barW
                            height: 16

                            Text {
                                anchors.centerIn: parent
                                visible: index === 0 || index === 4 || index === 10 || index === 16 || index === 22 || index === 27 || index === 31
                                text: spectrumRoot.bandFrequencies[index]
                                color: "#64748B"
                                font.family: "Cascadia Mono"
                                font.pixelSize: 8
                                font.bold: true
                            }
                        }
                    }
                }

                RowLayout {
                    visible: spectrumRoot.vizMode === 1
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 16
                    Text { text: "-7.2ms"; color: "#64748B"; font.family: "Cascadia Mono"; font.pixelSize: 8; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Text { text: "TRIGGER: 0.0 dBFS STEREO"; color: spectrumRoot.accentColor; font.family: "Cascadia Mono"; font.pixelSize: 8; font.bold: true }
                    Item { Layout.fillWidth: true }
                    Text { text: "+7.2ms"; color: "#64748B"; font.family: "Cascadia Mono"; font.pixelSize: 8; font.bold: true }
                }
            }
        }
    }
}
