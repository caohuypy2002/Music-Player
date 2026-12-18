import QtQuick
import QtQuick.Layouts

Item {
    id: vuRoot

    property var dspEngine: null
    property var currentTheme: null
    property bool activeVisual: true
    readonly property bool updatesEnabled: activeVisual && visible && (!Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized))
    property color accentColor: currentTheme ? currentTheme.accent : "#38bdf8"
    property color dialColor: currentTheme ? currentTheme.bgMid : "#101826"

    RowLayout {
        anchors.fill: parent
        spacing: 14

        Repeater {
            model: 2

            Item {
                id: channelSlot
                Layout.fillWidth: true
                Layout.fillHeight: true

                readonly property bool isRight: index === 1
                readonly property real vuLevel: (vuRoot.updatesEnabled && dspEngine) ? (isRight ? dspEngine.vuRight : dspEngine.vuLeft) : 0.0
                readonly property bool isRedZone: vuLevel > 0.78

                Rectangle {
                    id: dialCard
                    anchors.fill: parent
                    radius: 16
                    color: "#D8070B13"
                    border.color: channelSlot.isRedZone ? "#EF4444" : "#26FFFFFF"
                    border.width: 1.3
                    clip: true

                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    // Warm McIntosh Instrument Halo Glow + Upward Tungsten Backlight
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Qt.rgba(vuRoot.accentColor.r, vuRoot.accentColor.g, vuRoot.accentColor.b, 0.12) }
                            GradientStop { position: 0.45; color: Qt.rgba(0.96, 0.62, 0.04, 0.06) }
                            GradientStop { position: 0.85; color: Qt.rgba(0.98, 0.72, 0.22, 0.18) }
                            GradientStop { position: 1.0; color: Qt.rgba(0.96, 0.58, 0.08, 0.26) }
                        }
                    }

                    // Dynamic Peak-Zone Red Lamp Wash when Needle hits +0..+3 dB
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        opacity: channelSlot.isRedZone ? 0.22 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 100 } }
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.55; color: "transparent" }
                            GradientStop { position: 1.0; color: "#EF4444" }
                        }
                    }

                    // Channel Tag Badge
                    Text {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.margins: 14
                        text: channelSlot.isRight ? "VU • CH 2 (R)" : "VU • CH 1 (L)"
                        color: "#CBD5E1"
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.0
                    }

                    // Digital Peak Alert LED
                    Row {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 14
                        spacing: 5
                        Rectangle {
                            width: 7; height: 7; radius: 3.5
                            anchors.verticalCenter: parent.verticalCenter
                            color: channelSlot.isRedZone ? "#EF4444" : "#1E293B"
                            border.color: channelSlot.isRedZone ? "#FCA5A5" : "#475569"
                            border.width: 1
                        }
                        Text {
                            text: "PEAK"
                            color: channelSlot.isRedZone ? "#FCA5A5" : "#64748B"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    // Precision Analog Arc Meter Canvas
                    Canvas {
                        id: meterCanvas
                        anchors.fill: parent
                        anchors.topMargin: 28
                        anchors.bottomMargin: 36
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        property real level: channelSlot.vuLevel
                        property color accentCol: vuRoot.accentColor
                        property bool _paintedOnce: false
                        Timer {
                            id: vuResizeTimer
                            interval: 70
                            repeat: false
                            onTriggered: if (vuRoot.updatesEnabled && meterCanvas.visible && meterCanvas.width >= 20 && meterCanvas.height >= 20) { meterCanvas._paintedOnce = true; meterCanvas.requestPaint() }
                        }
                        function _scheduleResizePaint() {
                            if (width < 20 || height < 20) return
                            if (!_paintedOnce) { _paintedOnce = true; requestPaint() }
                            else if (visible && vuRoot.updatesEnabled) vuResizeTimer.restart()
                        }
                        onLevelChanged: if (visible && vuRoot.updatesEnabled) requestPaint()
                        onAccentColChanged: if (visible && vuRoot.updatesEnabled) requestPaint()
                        onWidthChanged: _scheduleResizePaint()
                        onHeightChanged: _scheduleResizePaint()

                        readonly property real pivotX: width * 0.5
                        readonly property real pivotY: height * 0.94
                        readonly property real radiusLen: Math.min(width * 0.45, height * 0.80)

                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)

                            var cx = pivotX
                            var cy = pivotY
                            var r = radiusLen
                            if (r <= 10) return

                            // 1. Warm Incandescent Dial Backlight Illumination + Engraved Bezel Ring
                            var dialGrad = ctx.createRadialGradient(cx, cy, r * 0.08, cx, cy, r * 1.18)
                            dialGrad.addColorStop(0.0, "rgba(253, 224, 71, 0.18)")
                            dialGrad.addColorStop(0.45, "rgba(251, 191, 36, 0.10)")
                            dialGrad.addColorStop(0.85, "rgba(245, 158, 11, 0.04)")
                            dialGrad.addColorStop(1.0, "rgba(0, 0, 0, 0.0)")
                            ctx.fillStyle = dialGrad
                            ctx.beginPath()
                            ctx.moveTo(cx, cy)
                            ctx.arc(cx, cy, r * 1.14, -Math.PI * 0.78, -Math.PI * 0.22, false)
                            ctx.closePath()
                            ctx.fill()

                            // Outer engraved brass hairline scale ring
                            ctx.beginPath()
                            ctx.lineWidth = 0.8
                            ctx.strokeStyle = "rgba(251, 191, 36, 0.20)"
                            ctx.arc(cx, cy, r * 1.09, -Math.PI * 0.75, -Math.PI * 0.25, false)
                            ctx.stroke()

                            // 2. Main Safe Scale Arc (-20 dB to 0 dB)
                            ctx.lineWidth = 2.6
                            ctx.strokeStyle = "rgba(226, 232, 240, 0.48)"
                            ctx.beginPath()
                            ctx.arc(cx, cy, r * 0.86, -Math.PI * 0.74, -Math.PI * 0.36, false)
                            ctx.stroke()

                            // 3. Red Overload Zone Arc (0 dB to +3 dB)
                            ctx.lineWidth = 3.5
                            ctx.strokeStyle = "#EF4444"
                            ctx.beginPath()
                            ctx.arc(cx, cy, r * 0.86, -Math.PI * 0.36, -Math.PI * 0.26, false)
                            ctx.stroke()

                            // 4. Precision Tick Marks & dB Labels
                            var ticks = [
                                { norm: 0.00, label: "-20", red: false },
                                { norm: 0.22, label: "-10", red: false },
                                { norm: 0.44, label: "-5",  red: false },
                                { norm: 0.62, label: "-3",  red: false },
                                { norm: 0.78, label: "0",   red: true  },
                                { norm: 1.00, label: "+3",  red: true  }
                            ]
                            ctx.font = "bold 9px 'Cascadia Mono'"
                            ctx.textAlign = "center"
                            ctx.textBaseline = "middle"

                            for (var i = 0; i < ticks.length; ++i) {
                                var t = ticks[i]
                                var a = -Math.PI * 0.74 + t.norm * (Math.PI * 0.48)
                                var rx1 = cx + Math.cos(a) * (r * 0.80)
                                var ry1 = cy + Math.sin(a) * (r * 0.80)
                                var rx2 = cx + Math.cos(a) * (r * 0.93)
                                var ry2 = cy + Math.sin(a) * (r * 0.93)

                                ctx.beginPath()
                                ctx.lineWidth = t.red ? 2.0 : 1.3
                                ctx.strokeStyle = t.red ? "#EF4444" : "rgba(241, 245, 249, 0.65)"
                                ctx.moveTo(rx1, ry1)
                                ctx.lineTo(rx2, ry2)
                                ctx.stroke()

                                var tx = cx + Math.cos(a) * (r * 1.04)
                                var ty = cy + Math.sin(a) * (r * 1.04)
                                ctx.fillStyle = t.red ? "#FCA5A5" : "#94A3B8"
                                ctx.fillText(t.label, tx, ty)
                            }

                            // 5. Needle Angle (mapped across 86 deg sweep)
                            var norm = Math.max(0.0, Math.min(1.0, level))
                            var needleAngle = -Math.PI * 0.74 + norm * (Math.PI * 0.48)
                            var nx = cx + Math.cos(needleAngle) * (r * 0.96)
                            var ny = cy + Math.sin(needleAngle) * (r * 0.96)

                            // Subtle cast needle shadow
                            ctx.beginPath()
                            ctx.lineWidth = 3.2
                            ctx.lineCap = "round"
                            ctx.strokeStyle = "rgba(0, 0, 0, 0.48)"
                            ctx.moveTo(cx + 3, cy + 5)
                            ctx.lineTo(nx + 3, ny + 5)
                            ctx.stroke()

                            // Glowing Main Indicator Needle
                            ctx.beginPath()
                            ctx.lineWidth = 2.4
                            ctx.lineCap = "round"
                            ctx.strokeStyle = norm > 0.78 ? "#FB7185" : accentCol.toString()
                            ctx.moveTo(cx, cy)
                            ctx.lineTo(nx, ny)
                            ctx.stroke()

                            // Core needle filament highlight
                            ctx.beginPath()
                            ctx.lineWidth = 1.0
                            ctx.strokeStyle = "#FFFFFF"
                            ctx.moveTo(cx, cy)
                            ctx.lineTo(cx + Math.cos(needleAngle) * (r * 0.88), cy + Math.sin(needleAngle) * (r * 0.88))
                            ctx.stroke()

                            // Brass / Gunmetal Pivot Jewel Cap
                            ctx.beginPath()
                            ctx.arc(cx, cy, 7, 0, Math.PI * 2)
                            ctx.fillStyle = "#1E293B"
                            ctx.fill()
                            ctx.lineWidth = 1.5
                            ctx.strokeStyle = "#94A3B8"
                            ctx.stroke()
                        }
                    }

                    // Angled Engraved Crystal Lens Specular Sheen
                    Rectangle {
                        anchors.fill: parent
                        radius: 16
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#14FFFFFF" }
                            GradientStop { position: 0.28; color: "#05FFFFFF" }
                            GradientStop { position: 0.65; color: "#00FFFFFF" }
                            GradientStop { position: 0.85; color: "#07FBBF24" }
                            GradientStop { position: 1.0; color: "#00FFFFFF" }
                        }
                    }

                    // 4 Corner Brushed Steel Bezel Screws
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            x: (index % 2 === 0) ? 6 : (dialCard.width - 11)
                            y: (index < 2) ? 6 : (dialCard.height - 11)
                            width: 5
                            height: 5
                            radius: 2.5
                            color: "#334155"
                            border.color: "#64748B"
                            border.width: 0.8
                        }
                    }

                    // Bottom Live dB Telemetry
                    RowLayout {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 14

                        Text {
                            text: {
                                var v = channelSlot.vuLevel
                                if (v <= 0.02) return "-∞ dB"
                                var db = (v * 23.0) - 20.0
                                return (db >= 0 ? "+" : "") + db.toFixed(1) + " dB"
                            }
                            color: channelSlot.isRedZone ? "#FB7185" : vuRoot.accentColor
                            font.family: "Cascadia Mono"
                            font.pixelSize: 12
                            font.bold: true
                        }

                        Item { Layout.fillWidth: true }

                        Text {
                            text: "0 VU = +4 dBu • BALANCED"
                            color: "#64748B"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                        }
                    }
                }
            }
        }
    }
}
