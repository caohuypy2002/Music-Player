import QtQuick
import QtQuick.Layouts
import CustomImage 1.0

Item {
    id: cinemaRoot
    anchors.fill: parent
    z: 140

    property bool isOpen: false
    property var musicLoader: null
    property var currentTheme: null
    property color albumColor: "#38bdf8"
    property real vinylRotation: 0.0
    property real shaderTime: 0.0
    property real bassEnergy: 0.0
    property bool controlsAwake: true
    // 0 = 360° Radial Halo + Ribbon | 1 = Phosphor CRT Oscilloscope | 2 = Editorial Magazine | 3 = Minimal Silk Aurora | 4 = Liquid Ferrofluid 3D GLSL
    property int cinemaArtMode: 0
    readonly property var cinemaArtModeNames: ["Halo 360°", "CRT Wave", "Tạp Chí", "Lụa", "Ferrofluid"]

    signal requestClose()
    signal requestShareLyricPoster(string lyricQuote, string nextQuote)

    visible: opacity > 0.01
    opacity: isOpen ? 1.0 : 0.0
    enabled: isOpen
    Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.InOutQuad } }

    readonly property real albumLuma: 0.299 * albumColor.r + 0.587 * albumColor.g + 0.114 * albumColor.b
    readonly property bool brightArtGuard: albumLuma > 0.72
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color brightAccent: Qt.lighter(accentCol, 1.42)
    readonly property var lyricLines: (musicLoader && musicLoader.parsedLyrics) ? musicLoader.parsedLyrics : []
    readonly property int curIdx: (musicLoader && musicLoader.currentLyricIndex !== undefined) ? musicLoader.currentLyricIndex : -1
    readonly property var activeLine: (curIdx >= 0 && curIdx < lyricLines.length) ? lyricLines[curIdx] : null
    readonly property var prevLine: (curIdx - 1 >= 0 && curIdx - 1 < lyricLines.length) ? lyricLines[curIdx - 1] : null
    readonly property var nextLine1: (curIdx + 1 >= 0 && curIdx + 1 < lyricLines.length) ? lyricLines[curIdx + 1] : null
    readonly property var nextLine2: (curIdx + 2 >= 0 && curIdx + 2 < lyricLines.length) ? lyricLines[curIdx + 2] : null
    readonly property real curPosMs: musicLoader ? musicLoader.precisePositionMs : 0
    readonly property string trackIssueStr: {
        var idx = musicLoader ? (musicLoader.currentIndex + 1) : 1
        return (idx < 10 ? "0" : "") + idx
    }

    function wakeControls() {
        controlsAwake = true
        hideTimer.restart()
    }

    CustomImage {
        id: emptyCinemaArt
        visible: false
        width: 0
        height: 0
    }

    onIsOpenChanged: {
        if (isOpen) {
            wakeControls()
        } else {
            hideTimer.stop()
        }
    }

    Timer {
        id: hideTimer
        interval: 3200
        repeat: false
        onTriggered: {
            if (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) return
            cinemaRoot.controlsAwake = false
        }
    }

    // Full-Viewport Liquid Aurora Mesh Shader + GPU-Scaled Ultra-Blurred Album Wash
    Rectangle {
        anchors.fill: parent
        color: "#05070E"
    }

    ShaderEffect {
        anchors.fill: parent
        visible: cinemaRoot.visible && cinemaRoot.cinemaArtMode !== 4
        opacity: cinemaRoot.cinemaArtMode === 2 ? 0.80 : 0.94
        property color colorPrimary: Qt.lighter(cinemaRoot.albumColor, 1.15)
        property color colorSecondary: cinemaRoot.accentCol
        property color colorAccent: cinemaRoot.currentTheme ? cinemaRoot.currentTheme.accentSecondary : "#a855f7"
        property color colorBase: "#060913"
        property real uTime: cinemaRoot.shaderTime
        property real uEnergy: Math.min(1.0, Math.max(0.0, cinemaRoot.bassEnergy))
        property real uPlaying: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.playing) ? 1.0 : 0.0
        property real uLightMode: 0.0
        fragmentShader: "qrc:/shaders/ambient_mesh.frag.qsb"
    }

    Item {
        anchors.fill: parent
        visible: cinemaRoot.visible && cinemaRoot.cinemaArtMode !== 4
        clip: true
        opacity: 0.16 + Math.min(0.12, cinemaRoot.bassEnergy * 0.12)
        CrossfadeArt {
            anchors.centerIn: parent
            width: 192
            height: 192
            scale: Math.max(0.5, (Math.max(parent.width, parent.height) * 1.18) / 192.0)
            transformOrigin: Item.Center
            radius: 0
            pixmap: cinemaRoot.musicLoader ? cinemaRoot.musicLoader.albumArt : emptyCinemaArt.pixmap
            fadeDuration: 650
            subtleZoomPulse: false
        }
        Rectangle {
            anchors.fill: parent
            color: cinemaRoot.brightArtGuard ? "#CE05070E" : "#B805070E"
        }
    }

    // Mode 4: Full-Viewport 3D Raymarched Liquid Ferrofluid Stage Shader
    ShaderEffect {
        id: ferrofluidStageShader
        anchors.fill: parent
        visible: cinemaRoot.visible && cinemaRoot.cinemaArtMode === 4
        property color colorPrimary: Qt.lighter(cinemaRoot.albumColor, 1.18)
        property color colorSecondary: cinemaRoot.accentCol
        property color colorAccent: cinemaRoot.currentTheme ? cinemaRoot.currentTheme.accentSecondary : "#a855f7"
        property real uTime: cinemaRoot.shaderTime
        property real uBass: Math.min(1.0, Math.max(0.0, cinemaRoot.bassEnergy))
        property real uMid: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.dspEngine) ? Math.min(1.0, Math.max(0.0, cinemaRoot.musicLoader.dspEngine.midEnergy)) : 0.0
        property real uTreble: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.dspEngine) ? Math.min(1.0, Math.max(0.0, cinemaRoot.musicLoader.dspEngine.trebleEnergy)) : 0.0
        property real uKick: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.dspEngine && cinemaRoot.musicLoader.dspEngine.isKickHit) ? 1.0 : 0.0
        property real uPlaying: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.playing) ? 1.0 : 0.0
        property real uAspect: height > 0 ? (width / height) : 1.777
        fragmentShader: "qrc:/shaders/ferrofluid_stage.frag.qsb"
    }

    // Mode 2 (Editorial Magazine Stage): Oversized Swiss/Japanese Track Number Watermark
    Text {
        visible: cinemaRoot.cinemaArtMode === 2
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: Math.round(parent.width * 0.05)
        anchors.topMargin: 12
        text: cinemaRoot.trackIssueStr
        color: cinemaRoot.brightAccent
        opacity: 0.09
        font.family: "Cascadia Mono"
        font.pixelSize: 168
        font.bold: true
    }

    WeatherParticlesOverlay {
        anchors.fill: parent
        rainLevel: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.ambientRainLevel : 0.0
        fireLevel: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.ambientFireplaceLevel : 0.0
        activeAllowed: cinemaRoot.isOpen
    }

    // Bottom Visualizer Stage A: Mirrored Silk Ribbon Aurora (Modes 0 & 3, GPU-scaled fixed 640x160 Canvas)
    Item {
        id: ribbonStageBox
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.min(176, parent.height * 0.23)
        opacity: 0.72
        visible: cinemaRoot.visible && (cinemaRoot.cinemaArtMode === 0 || cinemaRoot.cinemaArtMode === 3)

        Canvas {
            id: cinemaRibbonCanvas
            width: 640
            height: 160
            renderStrategy: Canvas.Cooperative
            transform: Scale {
                xScale: Math.max(0.1, ribbonStageBox.width / 640.0)
                yScale: Math.max(0.1, ribbonStageBox.height / 160.0)
            }

            property real _lastPaintT: -1
            Connections {
                target: cinemaRoot
                function onShaderTimeChanged() {
                    if (ribbonStageBox.visible && (cinemaRoot.shaderTime < _lastPaintT || cinemaRoot.shaderTime - _lastPaintT >= 0.032)) {
                        _lastPaintT = cinemaRoot.shaderTime
                        cinemaRibbonCanvas.requestPaint()
                    }
                }
                function onIsOpenChanged() { if (cinemaRoot.isOpen && ribbonStageBox.visible) { _lastPaintT = -1; cinemaRibbonCanvas.requestPaint() } }
                function onCinemaArtModeChanged() { if (ribbonStageBox.visible) { _lastPaintT = -1; cinemaRibbonCanvas.requestPaint() } }
            }
            Component.onCompleted: if (ribbonStageBox.visible) requestPaint()

            onPaint: {
                if (!ribbonStageBox.visible) return
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                var bands = (cinemaRoot.musicLoader && cinemaRoot.musicLoader.dspEngine && cinemaRoot.musicLoader.dspEngine.bands)
                            ? cinemaRoot.musicLoader.dspEngine.bands : []
                var N = 32
                var baseY = height * 0.68
                var pts = []
                for (var i = 0; i < N; i++) {
                    var liveB = (bands.length > i) ? bands[i] : 0.0
                    var v = (liveB > 0.02)
                            ? Math.max(0.06, Math.min(1.0, liveB))
                            : (0.14 + 0.22 * Math.abs(Math.sin(cinemaRoot.shaderTime * 1.9 + i * 0.34)))
                    var px = (i / (N - 1)) * width
                    var py = baseY - v * (height * 0.62)
                    pts.push({ x: px, y: py, v: v })
                }

                var grad = ctx.createLinearGradient(0, 0, width, 0)
                grad.addColorStop(0.0, Qt.alpha(cinemaRoot.albumColor, 0.35))
                grad.addColorStop(0.5, Qt.alpha(cinemaRoot.brightAccent, 0.62))
                grad.addColorStop(1.0, Qt.alpha(cinemaRoot.accentCol, 0.35))

                ctx.beginPath()
                ctx.moveTo(0, height)
                ctx.lineTo(pts[0].x, pts[0].y)
                for (var j = 0; j < N - 1; j++) {
                    var mx = (pts[j].x + pts[j + 1].x) * 0.5
                    var my = (pts[j].y + pts[j + 1].y) * 0.5
                    ctx.quadraticCurveTo(pts[j].x, pts[j].y, mx, my)
                }
                ctx.lineTo(width, pts[N - 1].y)
                ctx.lineTo(width, height)
                ctx.closePath()
                ctx.fillStyle = grad
                ctx.fill()

                ctx.beginPath()
                ctx.moveTo(pts[0].x, pts[0].y)
                for (var k = 0; k < N - 1; k++) {
                    var cx2 = (pts[k].x + pts[k + 1].x) * 0.5
                    var cy2 = (pts[k].y + pts[k + 1].y) * 0.5
                    ctx.quadraticCurveTo(pts[k].x, pts[k].y, cx2, cy2)
                }
                ctx.lineTo(width, pts[N - 1].y)
                ctx.strokeStyle = Qt.alpha(cinemaRoot.brightAccent, 0.92)
                ctx.lineWidth = 2.0
                ctx.stroke()

                ctx.beginPath()
                ctx.moveTo(0, baseY)
                for (var r = 0; r < N - 1; r++) {
                    var ry1 = baseY + pts[r].v * (height * 0.24)
                    var ry2 = baseY + pts[r + 1].v * (height * 0.24)
                    ctx.quadraticCurveTo(pts[r].x, ry1, (pts[r].x + pts[r + 1].x) * 0.5, (ry1 + ry2) * 0.5)
                }
                ctx.strokeStyle = Qt.alpha(cinemaRoot.accentCol, 0.28)
                ctx.lineWidth = 1.5
                ctx.stroke()
            }
        }
    }

    // Bottom Visualizer Stage B: Analog Phosphor CRT Vector Oscilloscope (Mode 1, GPU-scaled 640x200 Canvas)
    Item {
        id: crtStageBox
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.min(200, parent.height * 0.27)
        visible: cinemaRoot.visible && cinemaRoot.cinemaArtMode === 1

        Canvas {
            id: crtScopeCanvas
            width: 640
            height: 200
            renderStrategy: Canvas.Cooperative
            transform: Scale {
                xScale: Math.max(0.1, crtStageBox.width / 640.0)
                yScale: Math.max(0.1, crtStageBox.height / 200.0)
            }

            property real _lastPaintT: -1
            Connections {
                target: cinemaRoot
                function onShaderTimeChanged() {
                    if (crtStageBox.visible && (cinemaRoot.shaderTime < _lastPaintT || cinemaRoot.shaderTime - _lastPaintT >= 0.032)) {
                        _lastPaintT = cinemaRoot.shaderTime
                        crtScopeCanvas.requestPaint()
                    }
                }
                function onIsOpenChanged() { if (cinemaRoot.isOpen && crtStageBox.visible) { _lastPaintT = -1; crtScopeCanvas.requestPaint() } }
                function onCinemaArtModeChanged() { if (crtStageBox.visible) { _lastPaintT = -1; crtScopeCanvas.requestPaint() } }
            }
            Component.onCompleted: if (crtStageBox.visible) requestPaint()

            onPaint: {
                if (!crtStageBox.visible) return
                var ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)

                var midY = height * 0.50
                // Subtle CRT graticule grid
                ctx.strokeStyle = Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.14)
                ctx.lineWidth = 1.0
                for (var g = 1; g < 12; g++) {
                    var gx = (g / 12) * width
                    ctx.beginPath()
                    ctx.moveTo(gx, 16)
                    ctx.lineTo(gx, height - 12)
                    ctx.stroke()
                }
                ctx.beginPath()
                ctx.moveTo(0, midY)
                ctx.lineTo(width, midY)
                ctx.stroke()

                var raw = (cinemaRoot.musicLoader && cinemaRoot.musicLoader.dspEngine)
                          ? cinemaRoot.musicLoader.dspEngine.readRecentWaveformSamples(160, 2)
                          : []
                var n = (raw && raw.length > 8) ? raw.length : 160
                var maxAmp = 0.0
                if (raw && raw.length === n) {
                    for (var m = 0; m < n; m++) {
                        maxAmp = Math.max(maxAmp, Math.abs(raw[m]))
                    }
                }
                var useSynth = (maxAmp < 0.015)

                function buildWavePath() {
                    ctx.beginPath()
                    for (var i = 0; i < n; i++) {
                        var t = i / (n - 1)
                        var x = t * width
                        var env = Math.sin(t * Math.PI)
                        var s = useSynth
                                ? (0.48 * Math.sin(t * 18.0 + cinemaRoot.shaderTime * 4.2)
                                   + 0.26 * Math.sin(t * 38.0 - cinemaRoot.shaderTime * 6.5)
                                   + 0.14 * Math.cos(t * 62.0 + cinemaRoot.shaderTime * 9.0)) * env
                                : Math.max(-0.98, Math.min(0.98, raw[i]))
                        var y = midY - s * (height * 0.38)
                        if (i === 0) ctx.moveTo(x, y)
                        else ctx.lineTo(x, y)
                    }
                }

                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                buildWavePath()
                ctx.strokeStyle = Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.30)
                ctx.lineWidth = 8.0
                ctx.stroke()

                buildWavePath()
                ctx.strokeStyle = Qt.alpha(cinemaRoot.brightAccent, 0.96)
                ctx.lineWidth = 2.2
                ctx.stroke()
            }
        }
    }

    // Mouse wake sensor across full Cinema canvas
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: cinemaRoot.wakeControls()
        onClicked: cinemaRoot.wakeControls()
    }

    // Main Cinema Stage Content (Left Hero Disc / Editorial Sleeve + Right Stadium Lyrics)
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Math.round(parent.width * 0.06)
        anchors.rightMargin: Math.round(parent.width * 0.06)
        anchors.topMargin: 42
        anchors.bottomMargin: 96
        spacing: Math.round(parent.width * 0.05)

        // Left: Giant Vinyl (+ 360° Radial Halo) OR Editorial Square Sleeve
        ColumnLayout {
            Layout.preferredWidth: Math.round(cinemaRoot.width * 0.34)
            Layout.alignment: Qt.AlignVCenter
            spacing: 22

            Item {
                id: giantDiscBox
                readonly property real discSize: Math.min(340, Math.min(cinemaRoot.width * 0.30, cinemaRoot.height * 0.48))
                Layout.preferredWidth: discSize
                Layout.preferredHeight: discSize
                Layout.alignment: Qt.AlignHCenter

                // MODE 0 ARTWORK: 360° Radial Spectrum Halo Ring surrounding spinning vinyl
                Canvas {
                    id: radialHaloCanvas
                    visible: cinemaRoot.visible && cinemaRoot.cinemaArtMode === 0
                    anchors.centerIn: parent
                    width: 460
                    height: 460
                    scale: Math.max(0.2, (giantDiscBox.discSize * 1.44) / 460.0)
                    transformOrigin: Item.Center
                    renderStrategy: Canvas.Cooperative

                    property real _lastPaintT: -1
                    Connections {
                        target: cinemaRoot
                        function onShaderTimeChanged() {
                            if (radialHaloCanvas.visible && (cinemaRoot.shaderTime < _lastPaintT || cinemaRoot.shaderTime - _lastPaintT >= 0.032)) {
                                _lastPaintT = cinemaRoot.shaderTime
                                radialHaloCanvas.requestPaint()
                            }
                        }
                        function onCinemaArtModeChanged() { if (radialHaloCanvas.visible) { _lastPaintT = -1; radialHaloCanvas.requestPaint() } }
                        function onIsOpenChanged() { if (cinemaRoot.isOpen && radialHaloCanvas.visible) { _lastPaintT = -1; radialHaloCanvas.requestPaint() } }
                    }
                    Component.onCompleted: if (radialHaloCanvas.visible) requestPaint()

                    onPaint: {
                        if (!radialHaloCanvas.visible) return
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        var cx = 230
                        var cy = 230
                        var rInner = 164
                        var N = 64
                        var bands = (cinemaRoot.musicLoader && cinemaRoot.musicLoader.dspEngine && cinemaRoot.musicLoader.dspEngine.bands)
                                    ? cinemaRoot.musicLoader.dspEngine.bands : []

                        // Subtle bass aura ring
                        ctx.beginPath()
                        ctx.arc(cx, cy, rInner + 2 + cinemaRoot.bassEnergy * 6, 0, Math.PI * 2)
                        ctx.strokeStyle = Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.36)
                        ctx.lineWidth = 2.0
                        ctx.stroke()

                        ctx.lineCap = "round"
                        for (var i = 0; i < N; i++) {
                            var bandIdx = (i < 32) ? i : (63 - i)
                            var bVal = (bands.length > bandIdx) ? bands[bandIdx] : 0.0
                            var amp = (bVal > 0.02)
                                      ? Math.min(1.0, bVal)
                                      : (0.18 + 0.42 * Math.abs(Math.sin(cinemaRoot.shaderTime * 2.4 + i * 0.25))
                                              + 0.18 * Math.cos(cinemaRoot.shaderTime * 1.3 - i * 0.14))
                            var rayLen = 8.0 + amp * 48.0
                            var angle = (i / N) * Math.PI * 2.0 - Math.PI * 0.5 + (cinemaRoot.shaderTime * 0.12)
                            var cosA = Math.cos(angle)
                            var sinA = Math.sin(angle)
                            var alpha = 0.48 + 0.50 * amp
                            ctx.strokeStyle = (i % 4 === 0)
                                              ? Qt.alpha(cinemaRoot.brightAccent, alpha)
                                              : Qt.alpha(cinemaRoot.accentCol, alpha * 0.85)
                            ctx.lineWidth = 3.2
                            ctx.beginPath()
                            ctx.moveTo(cx + cosA * rInner, cy + sinA * rInner)
                            ctx.lineTo(cx + cosA * (rInner + rayLen), cy + sinA * (rInner + rayLen))
                            ctx.stroke()
                        }
                    }
                }

                // Glow halo pulsing softly with bass (Modes 0, 1, 3)
                Rectangle {
                    visible: cinemaRoot.cinemaArtMode !== 2 && cinemaRoot.cinemaArtMode !== 4
                    anchors.centerIn: parent
                    width: parent.width + 26 + cinemaRoot.bassEnergy * 16
                    height: width
                    radius: width / 2
                    color: Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.18)
                }

                // MODE 1 CRT Vector Crosshair Halo Ring
                Rectangle {
                    visible: cinemaRoot.cinemaArtMode === 1
                    anchors.centerIn: parent
                    width: parent.width + 38
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.color: Qt.alpha(cinemaRoot.brightAccent, 0.45)
                    border.width: 1
                }

                // Round Spinning Vinyl Disc (Modes 0, 1, 3)
                Rectangle {
                    visible: cinemaRoot.cinemaArtMode !== 2 && cinemaRoot.cinemaArtMode !== 4
                    anchors.fill: parent
                    radius: width / 2
                    color: "#090B10"
                    border.color: "#38FFFFFF"
                    border.width: 2
                    rotation: cinemaRoot.vinylRotation

                    Repeater {
                        model: 5
                        Rectangle {
                            required property int index
                            anchors.centerIn: parent
                            width: giantDiscBox.discSize * (0.90 - index * 0.10)
                            height: width
                            radius: width / 2
                            color: "transparent"
                            border.color: "#14FFFFFF"
                            border.width: 1
                        }
                    }

                    CustomImage {
                        anchors.centerIn: parent
                        width: parent.width * 0.52
                        height: width
                        pixmap: cinemaRoot.musicLoader ? cinemaRoot.musicLoader.albumArt : emptyCinemaArt.pixmap
                        circular: true
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        width: 18; height: 18; radius: 9
                        color: "#E2E8F0"
                        border.color: "#0F172A"
                        border.width: 2
                    }
                }

                // MODE 4 BADGE: Clean framing beneath the 3D GLSL Ferrofluid orb
                Rectangle {
                    visible: cinemaRoot.cinemaArtMode === 4
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 24
                    width: ferroBadgeRow.implicitWidth + 18
                    radius: 12
                    color: "#B00B1120"
                    border.color: Qt.alpha(cinemaRoot.brightAccent, 0.55)
                    border.width: 1
                    RowLayout {
                        id: ferroBadgeRow
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: cinemaRoot.brightAccent
                        }
                        Text {
                            text: "FERROFLUID · 3D GLSL"
                            color: "#E2E8F0"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                // MODE 2 ARTWORK: Editorial Magazine Square Jacket + Japanese Obi Strip + Peeking Vinyl Rim
                Item {
                    visible: cinemaRoot.cinemaArtMode === 2
                    anchors.centerIn: parent
                    width: giantDiscBox.discSize * 1.06
                    height: giantDiscBox.discSize * 0.96

                    // Peeking Spinning Vinyl Disc to right of magazine jacket
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: parent.width - width * 0.68
                        width: giantDiscBox.discSize * 0.84
                        height: width
                        radius: width / 2
                        color: "#090B10"
                        border.color: "#45FFFFFF"
                        border.width: 2
                        rotation: cinemaRoot.vinylRotation
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * 0.34
                            height: width
                            radius: width / 2
                            color: cinemaRoot.accentCol
                            opacity: 0.85
                        }
                    }

                    // Sharp Editorial Album Sleeve
                    Rectangle {
                        id: edSleeve
                        width: giantDiscBox.discSize * 0.88
                        height: width
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 8
                        color: "#0B0F1A"
                        border.color: "#44FFFFFF"
                        border.width: 1

                        CustomImage {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: 6
                            pixmap: cinemaRoot.musicLoader ? cinemaRoot.musicLoader.albumArt : emptyCinemaArt.pixmap
                        }

                        // Vertical Japanese / Audiophile Obi Spine Banner on Left Edge
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.margins: 2
                            width: 28
                            radius: 4
                            color: cinemaRoot.accentCol

                            Text {
                                anchors.centerIn: parent
                                rotation: -90
                                text: "AURALIS • HI-FI ARCHIVE"
                                color: "#060911"
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.currentTitle)
                          ? cinemaRoot.musicLoader.currentTitle : "AURALIS"
                    color: "#F8FAFC"
                    font.family: "Segoe UI"
                    font.pixelSize: 24
                    font.bold: true
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.currentArtist)
                          ? cinemaRoot.musicLoader.currentArtist : ""
                    color: cinemaRoot.brightAccent
                    font.family: "Segoe UI"
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }
        }

        // Right: Stadium Word-Synced Karaoke Lyrics
        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 22

            // Mode 2 Editorial Magazine Metadata Header Bar
            ColumnLayout {
                visible: cinemaRoot.cinemaArtMode === 2
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    readonly property string bpmStr: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.currentBpm > 1)
                                                     ? (Math.round(cinemaRoot.musicLoader.currentBpm) + " BPM") : "STUDIO MASTER"
                    readonly property string keyStr: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.currentCamelotKey)
                                                     ? cinemaRoot.musicLoader.currentCamelotKey : ""
                    text: "AURALIS ISSUE Nº " + cinemaRoot.trackIssueStr
                          + "  •  " + bpmStr
                          + (keyStr.length > 0 ? ("  •  " + keyStr) : "")
                          + "  •  -14 LUFS"
                    color: cinemaRoot.brightAccent
                    font.family: "Cascadia Mono"
                    font.pixelSize: 11
                    font.bold: true
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 2
                    color: Qt.alpha(cinemaRoot.brightAccent, 0.55)
                }
            }

            Text {
                Layout.fillWidth: true
                text: (cinemaRoot.prevLine && cinemaRoot.prevLine.text) ? cinemaRoot.prevLine.text : ""
                color: "#CBD5E1"
                font.family: "Segoe UI"
                font.pixelSize: 20
                wrapMode: Text.WordWrap
                opacity: 0.62
            }

            // Active Line with Word-Level Highlight
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(54, cinWordFlow.visible ? cinWordFlow.implicitHeight : cinPlainActive.implicitHeight)

                Flow {
                    id: cinWordFlow
                    width: parent.width
                    spacing: 10
                    visible: Boolean(cinemaRoot.activeLine && cinemaRoot.activeLine.hasWordSync === true
                                     && cinemaRoot.activeLine.words !== undefined && cinemaRoot.activeLine.words.length > 0)

                    Repeater {
                        model: cinWordFlow.visible ? cinemaRoot.activeLine.words : []
                        delegate: Item {
                            id: cinWordSlot
                            required property var modelData
                            readonly property bool isSinging: cinemaRoot.curPosMs >= modelData.startMs && cinemaRoot.curPosMs <= modelData.endMs
                            readonly property bool isSung: cinemaRoot.curPosMs > modelData.endMs
                            readonly property real wordSpan: Math.max(40, modelData.endMs - modelData.startMs)
                            readonly property real wordProg: isSung ? 1.0 : (isSinging ? Math.max(0.0, Math.min(1.0, (cinemaRoot.curPosMs - modelData.startMs) / wordSpan)) : 0.0)
                            width: cinBaseWord.implicitWidth
                            height: cinBaseWord.implicitHeight + 3

                            Text {
                                id: cinBaseWord
                                text: cinWordSlot.modelData.text
                                font.family: "Segoe UI"
                                font.pixelSize: cinemaRoot.width >= 1680 ? 44 : (cinemaRoot.width > 1200 ? 36 : 28)
                                font.bold: true
                                color: cinWordSlot.isSung ? "#FFFFFF" : "#CBD5E1"
                                opacity: cinWordSlot.isSung ? 0.98 : 0.52
                                transform: Translate { y: cinWordSlot.isSinging ? (-2.2 * Math.sin(cinWordSlot.wordProg * Math.PI)) : 0.0 }
                            }

                            Item {
                                visible: cinWordSlot.isSinging
                                anchors.left: parent.left
                                anchors.top: parent.top
                                width: Math.max(0, Math.round(cinBaseWord.implicitWidth * cinWordSlot.wordProg))
                                height: cinBaseWord.implicitHeight
                                clip: true
                                transform: Translate { y: cinWordSlot.isSinging ? (-2.2 * Math.sin(cinWordSlot.wordProg * Math.PI)) : 0.0 }

                                Text {
                                    text: cinBaseWord.text
                                    font.family: cinBaseWord.font.family
                                    font.pixelSize: cinBaseWord.font.pixelSize
                                    font.bold: cinBaseWord.font.bold
                                    color: cinemaRoot.brightAccent
                                }
                            }
                        }
                    }
                }

                // 3 Breathing Beat Countdown Orbs during intro / instrumental breaks
                Row {
                    id: cinCountdownOrbs
                    anchors.bottom: cinPlainActive.top
                    anchors.bottomMargin: 10
                    spacing: 10
                    visible: !cinWordFlow.visible && cinemaRoot.lyricLines.length > 0 && (cinemaRoot.curIdx < 0 || (cinemaRoot.activeLine && cinemaRoot.activeLine.isInstrumental))
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            readonly property real pulse: cinCountdownOrbs.visible
                                                        ? (0.35 + 0.65 * Math.abs(Math.sin(cinemaRoot.shaderTime * 3.1 + index * 0.9)))
                                                        : 0.0
                            width: 10 + 4 * pulse
                            height: width
                            radius: width / 2
                            color: cinemaRoot.brightAccent
                            opacity: pulse
                        }
                    }
                }

                Text {
                    id: cinPlainActive
                    width: parent.width
                    visible: !cinWordFlow.visible
                    text: (cinemaRoot.activeLine && cinemaRoot.activeLine.text && cinemaRoot.activeLine.text.trim().length > 0)
                          ? cinemaRoot.activeLine.text
                          : (cinemaRoot.lyricLines.length > 0
                              ? (cinemaRoot.curIdx < 0 ? "♫ Nhạc dạo mở đầu — sắp vào lời..." : "♫ Đoạn nhạc dạo...")
                              : ((cinemaRoot.musicLoader && cinemaRoot.musicLoader.currentTitle)
                                  ? (cinemaRoot.musicLoader.currentTitle + " — Âm nhạc thuần khiết") : ""))
                    color: "#FFFFFF"
                    font.family: "Segoe UI"
                    font.pixelSize: cinemaRoot.width >= 1680 ? 44 : (cinemaRoot.width > 1200 ? 34 : 26)
                    font.bold: true
                    wrapMode: Text.WordWrap
                }
            }

            Text {
                Layout.fillWidth: true
                text: (cinemaRoot.nextLine1 && cinemaRoot.nextLine1.text) ? cinemaRoot.nextLine1.text : ""
                color: "#E2E8F0"
                font.family: "Segoe UI"
                font.pixelSize: 22
                wrapMode: Text.WordWrap
                opacity: 0.86
            }

            Text {
                Layout.fillWidth: true
                text: (cinemaRoot.nextLine2 && cinemaRoot.nextLine2.text) ? cinemaRoot.nextLine2.text : ""
                color: "#CBD5E1"
                font.family: "Segoe UI"
                font.pixelSize: 18
                wrapMode: Text.WordWrap
                opacity: 0.58
            }
        }
    }

    function formatTime(ms) {
        var sTot = Math.max(0, Math.floor((ms || 0) / 1000))
        var m = Math.floor(sTot / 60)
        var s = sTot % 60
        return m + ":" + (s < 10 ? "0" : "") + s
    }

    // Bottom Auto-Hiding Floating Stage Control Dock + Slim Scrubber
    Rectangle {
        id: cinemaDock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        height: 78
        width: Math.min(parent.width - 32, Math.max(520, dockRow.implicitWidth + 32))
        radius: 22
        color: "#DF0A0F1E"
        border.color: Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.55)
        border.width: 1
        opacity: cinemaRoot.controlsAwake ? 1.0 : 0.0
        visible: opacity > 0.02
        Behavior on opacity { NumberAnimation { duration: 220 } }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 8
            anchors.bottomMargin: 8
            spacing: 6

            // Slim Interactive Timeline Scrubber + Timestamps
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                spacing: 8

                Text {
                    Layout.preferredWidth: 36
                    text: cinemaRoot.formatTime(cinemaRoot.curPosMs)
                    color: "#CBD5E1"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 10
                }

                Item {
                    id: cinScrubTrack
                    Layout.fillWidth: true
                    Layout.preferredHeight: 16
                    readonly property real durMs: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.duration > 0) ? cinemaRoot.musicLoader.duration : 1
                    readonly property real frac: Math.max(0.0, Math.min(1.0, cinemaRoot.curPosMs / durMs))

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: cinScrubMa.containsMouse || cinScrubMa.pressed ? 6 : 4
                        radius: 3
                        color: "#26FFFFFF"
                        Behavior on height { NumberAnimation { duration: 100 } }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: Math.round(parent.width * cinScrubTrack.frac)
                            radius: 3
                            color: cinemaRoot.brightAccent
                        }
                    }

                    MouseArea {
                        id: cinScrubMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        function seekAt(mx) {
                            cinemaRoot.wakeControls()
                            if (!cinemaRoot.musicLoader || cinScrubTrack.width <= 0) return
                            var f = Math.max(0.0, Math.min(1.0, mx / cinScrubTrack.width))
                            cinemaRoot.musicLoader.setPosition(Math.round(f * cinScrubTrack.durMs))
                        }
                        onPressed: (m) => seekAt(m.x)
                        onPositionChanged: (m) => { if (pressed) seekAt(m.x) }
                    }
                }

                Text {
                    Layout.preferredWidth: 36
                    horizontalAlignment: Text.AlignRight
                    text: cinemaRoot.formatTime(cinemaRoot.musicLoader ? cinemaRoot.musicLoader.duration : 0)
                    color: "#64748B"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 10
                }
            }

            RowLayout {
                id: dockRow
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 40
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: cPrevMa.containsMouse ? "#28FFFFFF" : "#14FFFFFF"
                    AppIcon { anchors.centerIn: parent; name: "prev"; size: 15; color: "#F8FAFC" }
                    MouseArea { id: cPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { cinemaRoot.wakeControls(); if (cinemaRoot.musicLoader) cinemaRoot.musicLoader.previousMusic() } }
                }
                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: 20
                    color: cinemaRoot.accentCol
                    AppIcon { anchors.centerIn: parent; name: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.deckActive) ? "pause" : "play"; size: 17; color: "#060911" }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cinemaRoot.wakeControls(); if (cinemaRoot.musicLoader) cinemaRoot.musicLoader.playPauseToggle() } }
                }
                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 17
                    color: cNextMa.containsMouse ? "#28FFFFFF" : "#14FFFFFF"
                    AppIcon { anchors.centerIn: parent; name: "next"; size: 15; color: "#F8FAFC" }
                    MouseArea { id: cNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { cinemaRoot.wakeControls(); if (cinemaRoot.musicLoader) cinemaRoot.musicLoader.nextMusic() } }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 22; color: "#28FFFFFF" }

                // Karaoke Sing Toggle
                Rectangle {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: cKaraRow.implicitWidth + 14
                    radius: 16
                    readonly property bool isOn: Boolean(cinemaRoot.musicLoader && cinemaRoot.musicLoader.karaokeSingActive)
                    color: isOn ? Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.28) : (cKaraMa.containsMouse ? "#24FFFFFF" : "#14FFFFFF")
                    border.color: isOn ? cinemaRoot.accentCol : "#24FFFFFF"
                    border.width: 1
                    RowLayout {
                        id: cKaraRow; anchors.centerIn: parent; spacing: 5
                        AppIcon { name: "mic"; size: 13; color: parent.parent.isOn ? cinemaRoot.brightAccent : "#F8FAFC" }
                        Text {
                            text: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.karaokeAiStemActive)
                                  ? "AI Beat 100%"
                                  : (parent.parent.isOn ? "Karaoke ON" : "Karaoke")
                            color: "#F8FAFC"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                        }
                    }
                    MouseArea { id: cKaraMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { cinemaRoot.wakeControls(); if (cinemaRoot.musicLoader) cinemaRoot.musicLoader.toggleKaraokeSingMode() } }
                }

                // Rain shortcut
                Rectangle {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: cRainRow.implicitWidth + 14
                    radius: 16
                    color: (cinemaRoot.musicLoader && cinemaRoot.musicLoader.activeSceneIndex === 0) ? Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.25) : "#14FFFFFF"
                    border.color: "#24FFFFFF"; border.width: 1
                    RowLayout {
                        id: cRainRow; anchors.centerIn: parent; spacing: 4
                        AppIcon { name: "rain"; size: 12; color: "#7DD3FC" }
                        Text { text: "Mưa"; color: "#F8FAFC"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cinemaRoot.wakeControls(); if (cinemaRoot.musicLoader) cinemaRoot.musicLoader.applyVibeScene(0) } }
                }

                // 1-Click Art Visualizer Style Switcher Pill (Halo 360° -> CRT Wave -> Tạp Chí -> Lụa -> Ferrofluid)
                Rectangle {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: cVizRow.implicitWidth + 14
                    radius: 16
                    color: cVizMa.containsMouse ? Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.30) : Qt.rgba(cinemaRoot.accentCol.r, cinemaRoot.accentCol.g, cinemaRoot.accentCol.b, 0.16)
                    border.color: cinemaRoot.accentCol
                    border.width: 1
                    RowLayout {
                        id: cVizRow; anchors.centerIn: parent; spacing: 4
                        AppIcon { name: "sparkles"; size: 12; color: cinemaRoot.brightAccent }
                        Text {
                            text: cinemaRoot.cinemaArtModeNames[cinemaRoot.cinemaArtMode]
                            color: "#F8FAFC"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                        }
                    }
                    MouseArea {
                        id: cVizMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            cinemaRoot.wakeControls()
                            cinemaRoot.cinemaArtMode = (cinemaRoot.cinemaArtMode + 1) % 5
                        }
                    }
                }

                // Share Poster from Cinema
                Rectangle {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: cCamRow.implicitWidth + 14
                    radius: 16
                    color: cCamMa.containsMouse ? "#28FFFFFF" : "#14FFFFFF"
                    border.color: "#24FFFFFF"; border.width: 1
                    RowLayout {
                        id: cCamRow; anchors.centerIn: parent; spacing: 4
                        AppIcon { name: "camera"; size: 12; color: "#F8FAFC" }
                        Text { text: "Tạo Thẻ"; color: "#F8FAFC"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                    }
                    MouseArea {
                        id: cCamMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            cinemaRoot.wakeControls()
                            var q1 = (cinemaRoot.activeLine && cinemaRoot.activeLine.text) ? cinemaRoot.activeLine.text : ""
                            var q2 = (cinemaRoot.nextLine1 && cinemaRoot.nextLine1.text) ? cinemaRoot.nextLine1.text : ""
                            cinemaRoot.requestShareLyricPoster(q1, q2)
                        }
                    }
                }

                // Exit Cinema Mode
                Rectangle {
                    Layout.preferredHeight: 32
                    Layout.preferredWidth: cExitRow.implicitWidth + 14
                    radius: 16
                    color: cExitMa.containsMouse ? "#45EF4444" : "#22EF4444"
                    border.color: "#60F87171"; border.width: 1
                    RowLayout {
                        id: cExitRow; anchors.centerIn: parent; spacing: 5
                        AppIcon { name: "close"; size: 12; color: "#FCA5A5" }
                        Text { text: "Thoát (Esc)"; color: "#FECACA"; font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true }
                    }
                    MouseArea { id: cExitMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cinemaRoot.requestClose() }
                }
            }
        }
    }
}
