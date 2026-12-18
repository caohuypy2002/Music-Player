import QtQuick
import QtQuick.Layouts
import QtQuick.Window

Item {
    id: microRoot

    property var currentTheme: null
    property var musicLoader: null
    readonly property color safeAccent: (currentTheme && currentTheme.accent !== undefined) ? currentTheme.accent : "#38bdf8"

    signal closeRequested()
    signal cueToggleRequested()

    readonly property var dsp: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine : null
    readonly property int cartType: dsp ? Math.max(0, Math.min(3, dsp.cartridgeType)) : 0
    readonly property bool _windowActive: !Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized)
    readonly property var cartNames: ["AUTO DIRECT", "WARM 2M RED", "WIDE MC 3D", "CLUB CONCORDE"]
    readonly property var cartForces: ["FORCE 1.75g", "FORCE 1.80g", "FORCE 1.50g", "FORCE 3.00g"]
    readonly property var cartSeps: ["BIT-EXACT", "WARM +3.6dB", "3D M/S +38%", "SUB +5dB"]
    readonly property color activeAccent: cartType === 0 ? Qt.lighter(safeAccent, 1.20)
                                        : (cartType === 1 ? "#F87171" : (cartType === 2 ? "#FBBF24" : "#38BDF8"))
    readonly property color activeBg: Qt.alpha(activeAccent, 0.14)
    readonly property real dspLeft: dsp ? dsp.vuLeft : 0.0
    readonly property real dspRight: dsp ? dsp.vuRight : 0.0
    readonly property real dspBass: dsp ? dsp.bassEnergy : 0.0
    readonly property real dspTreb: dsp ? dsp.trebleEnergy : 0.0
    readonly property bool isTouching: dsp ? dsp.isNeedleTouching : false
    readonly property bool isMotionActive: {
        if (!musicLoader) return false
        if (musicLoader.playing) return true
        if (dsp && (Math.abs(dsp.currentRpm) > 0.25 || Math.abs(dsp.scratchVelocity) > 0.1)) return true
        return false
    }

    Rectangle {
        anchors.fill: parent
        radius: 16
        color: "#E8070B14"
        border.color: microRoot.safeAccent
        border.width: 1.2
        clip: true

        // Absorb stray pointer taps/hovers so clicks never fall through onto turntable controls
        // (TapHandler/HoverHandler coexist seamlessly with parent DragHandler)
        TapHandler { }
        HoverHandler { cursorShape: Qt.OpenHandCursor }

        // Top Bar Telemetry & Close Control
        RowLayout {
            id: camTopBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 10
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 7
                Layout.preferredHeight: 7
                radius: 3.5
                color: microRoot.isTouching ? "#4ADE80" : "#F59E0B"
            }

            Text {
                text: "STYLUS 100X OPTICAL CAM"
                color: "#F8FAFC"
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
                Layout.fillWidth: true
            }

            Text {
                text: microRoot.isTouching ? "GROOVE LOCKED" : "CUED UP"
                color: microRoot.isTouching ? "#86EFAC" : "#FBBF24"
                font.family: "Cascadia Mono"
                font.pixelSize: 8
                font.bold: true
            }

            Rectangle {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                radius: 10
                color: camCloseMa.containsMouse ? "#38F43F5E" : "#18FFFFFF"
                AppIcon {
                    anchors.centerIn: parent
                    name: "close"
                    size: 10
                    color: camCloseMa.containsMouse ? "#FB7185" : "#CBD5E1"
                }
                MouseArea {
                    id: camCloseMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (microRoot.dsp) microRoot.dsp.stylusCamActive = false
                        microRoot.closeRequested()
                    }
                }
            }
        }

        // Optical Groove Microscope Canvas
        Canvas {
            id: grooveCanvas
            anchors.top: camTopBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: specBottomBar.top
            anchors.margins: 8
            renderStrategy: Canvas.Cooperative

            property real phaseShift: 0.0

            Timer {
                interval: 33
                repeat: true
                running: microRoot.visible && microRoot.isMotionActive
                         && microRoot._windowActive
                onTriggered: {
                    var rpm = microRoot.dsp ? Math.max(0.0, microRoot.dsp.currentRpm) : 33.33
                    grooveCanvas.phaseShift += 0.14 * (rpm / 33.33)
                    grooveCanvas.requestPaint()
                }
            }

            // Repaint settled static geometry whenever playback stops, cartridge swaps, or cue changes
            onVisibleChanged: if (visible) requestPaint()
            Connections {
                target: microRoot
                function onIsTouchingChanged() { grooveCanvas.requestPaint() }
                function onIsMotionActiveChanged() { grooveCanvas.requestPaint() }
                function onCartTypeChanged() { grooveCanvas.requestPaint() }
            }

            onPaint: {
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)

                var w = width
                var h = height
                if (w < 20 || h < 20) return

                // Subtle radial optical illumination tinted by active cartridge
                var bgGrad = ctx.createRadialGradient(w * 0.5, h * 0.45, 8, w * 0.5, h * 0.45, w * 0.62)
                bgGrad.addColorStop(0.0, Qt.alpha(microRoot.activeAccent, 0.16))
                bgGrad.addColorStop(1.0, "rgba(4, 7, 15, 0.0)")
                ctx.fillStyle = bgGrad
                ctx.fillRect(0, 0, w, h)

                // Live Stereo PCM Ring-Buffer Samples (64 points)
                var samples = (microRoot.dsp && microRoot.isMotionActive)
                              ? microRoot.dsp.readRecentWaveformSamples(64, 4)
                              : []
                var midY = h * 0.56
                var grooveSpan = 16.0
                var ampScale = (microRoot.isMotionActive && microRoot.isTouching) ? 22.0 : 4.0

                // Render Upper (Left Wall), Lower (Right Wall), and Center V-Cut Shadow
                var tracks = [-24, 0, 24]
                for (var t = 0; t < tracks.length; ++t) {
                    var offset = tracks[t]
                    var isActiveGroove = (offset === 0)
                    ctx.beginPath()
                    ctx.lineWidth = isActiveGroove ? 2.2 : 1.0
                    ctx.strokeStyle = isActiveGroove
                                      ? microRoot.safeAccent.toString()
                                      : "rgba(148, 163, 184, 0.28)"

                    for (var i = 0; i < 64; ++i) {
                        var px = (i / 63.0) * w
                        var pcm = (i < samples.length) ? Number(samples[i]) : 0.0
                        var microMod = isActiveGroove
                                       ? (pcm * ampScale)
                                       : (Math.sin(i * 0.35 + phaseShift + offset) * (microRoot.isMotionActive ? 3.5 : 0.5))
                        var py = midY + offset + microMod
                        if (i === 0) ctx.moveTo(px, py)
                        else ctx.lineTo(px, py)
                    }
                    ctx.stroke()

                    // Stereo opposing groove wall for central active groove
                    if (isActiveGroove) {
                        ctx.beginPath()
                        ctx.lineWidth = 1.4
                        ctx.strokeStyle = "rgba(248, 250, 252, 0.55)"
                        for (var j = 0; j < 64; ++j) {
                            var gx = (j / 63.0) * w
                            var gpcm = (j < samples.length) ? Number(samples[j]) : 0.0
                            var gy = midY + grooveSpan * 0.45 - gpcm * ampScale * 0.85
                            if (j === 0) ctx.moveTo(gx, gy)
                            else ctx.lineTo(gx, gy)
                        }
                        ctx.stroke()
                    }
                }

                // 100X Cartridge Nose Housing Silhouette + Cantilever & Diamond Stylus Tip
                var sx = w * 0.5
                var tipOffset = (samples.length > 32) ? Number(samples[32]) * ampScale * 0.7 : 0.0
                var sy = microRoot.isTouching ? (midY + tipOffset) : (midY - 22)
                var ct = microRoot.cartType

                // Cartridge Housing Snout Profile in Upper Frame
                ctx.beginPath()
                if (ct === 3) {
                    // Concorde DJ Spear Nose: streamlined sharp tapered profile + cyan strip
                    ctx.moveTo(w - 6, 0)
                    ctx.lineTo(sx + 10, 14)
                    ctx.lineTo(sx + 16, 20)
                    ctx.lineTo(w - 6, 12)
                    ctx.closePath()
                    ctx.fillStyle = "#0F172A"
                    ctx.fill()
                    ctx.lineWidth = 1.4
                    ctx.strokeStyle = "#38BDF8"
                    ctx.stroke()
                } else if (ct === 2) {
                    // MC Shibata Walnut/Gold Chassis
                    ctx.moveTo(sx + 8, 0)
                    ctx.lineTo(sx + 8, 12)
                    ctx.lineTo(w - 8, 14)
                    ctx.lineTo(w - 8, 0)
                    ctx.closePath()
                    ctx.fillStyle = "#78350F"
                    ctx.fill()
                    ctx.lineWidth = 1.4
                    ctx.strokeStyle = "#FDE047"
                    ctx.stroke()
                } else if (ct === 1) {
                    // MM 2M Red Faceted Crimson Housing
                    ctx.moveTo(sx + 6, 0)
                    ctx.lineTo(sx + 4, 15)
                    ctx.lineTo(w - 8, 13)
                    ctx.lineTo(w - 8, 0)
                    ctx.closePath()
                    ctx.fillStyle = "#B91C1C"
                    ctx.fill()
                    ctx.lineWidth = 1.2
                    ctx.strokeStyle = "#FCA5A5"
                    ctx.stroke()
                } else {
                    // AUTO Adaptive Album-Sync Titanium Housing
                    ctx.moveTo(sx + 6, 0)
                    ctx.lineTo(sx + 5, 14)
                    ctx.lineTo(w - 8, 13)
                    ctx.lineTo(w - 8, 0)
                    ctx.closePath()
                    ctx.fillStyle = "#1E293B"
                    ctx.fill()
                    ctx.lineWidth = 1.35
                    ctx.strokeStyle = String(microRoot.activeAccent)
                    ctx.stroke()
                }

                // Cantilever Tube (2M Aluminium, MC Gold-Boron, Concorde Heavy DJ Shaft, or Adaptive Album Accent)
                ctx.beginPath()
                ctx.lineWidth = (ct === 2) ? 3.0 : (ct === 3 ? 5.0 : 4.0)
                ctx.strokeStyle = (ct === 2) ? "#FDE047" : (ct === 3 ? "#7DD3FC" : (ct === 0 ? String(microRoot.activeAccent) : "#CBD5E1"))
                ctx.moveTo(sx + 22, 7)
                ctx.lineTo(sx, sy - 6)
                ctx.stroke()

                // Diamond Stylus Tip Cone
                ctx.beginPath()
                ctx.moveTo(sx - (ct === 2 ? 4 : 5), sy - 9)
                ctx.lineTo(sx + (ct === 2 ? 4 : 5), sy - 9)
                ctx.lineTo(sx, sy + 2)
                ctx.closePath()
                ctx.fillStyle = microRoot.isTouching ? "#F8FAFC" : "#94A3B8"
                ctx.fill()

                // Laser Tracking Point Halo
                if (microRoot.isTouching && microRoot.isMotionActive) {
                    ctx.beginPath()
                    ctx.arc(sx, sy, 6.5, 0, Math.PI * 2)
                    ctx.fillStyle = Qt.alpha(microRoot.activeAccent, 0.42)
                    ctx.fill()
                }
            }
        }

        // Bottom Spec Pills
        Row {
            id: specBottomBar
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 8
            height: 22
            spacing: 6

            Rectangle {
                height: parent.height
                width: 68
                radius: 6
                color: "#121824"
                border.color: "#25FFFFFF"
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: microRoot.cartForces[microRoot.cartType]
                    color: "#CBD5E1"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 8
                    font.bold: true
                }
            }

            Rectangle {
                height: parent.height
                width: 68
                radius: 6
                color: "#121824"
                border.color: "#25FFFFFF"
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: microRoot.cartSeps[microRoot.cartType]
                    color: "#CBD5E1"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 8
                    font.bold: true
                }
            }

            Rectangle {
                height: parent.height
                width: parent.width - 148
                radius: 6
                color: microRoot.activeBg
                border.color: cartBadgeMa.containsMouse ? "#F8FAFC" : microRoot.activeAccent
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: microRoot.cartNames[microRoot.cartType]
                    color: microRoot.activeAccent
                    font.family: "Cascadia Mono"
                    font.pixelSize: 8
                    font.bold: true
                }

                MouseArea {
                    id: cartBadgeMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (microRoot.dsp) {
                            microRoot.dsp.cycleCartridgeMode()
                        }
                    }
                }
            }
        }
    }
}
