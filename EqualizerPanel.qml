import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: eqPanel

    property var musicLoader
    property var currentTheme
    property bool isPoppedOut: false
    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#334155" : "#CBD5E1"
    readonly property color fgMuted: isLight ? "#64748B" : "#94A3B8"
    readonly property color pillFill: isLight ? "#120F172A" : "#14FFFFFF"
    readonly property color pillHover: isLight ? "#200F172A" : "#28FFFFFF"
    readonly property color pillBorder: isLight ? "#240F172A" : "#25FFFFFF"
    readonly property color cardSurface: isLight ? "#B8EBE5D9" : Qt.rgba(0.04, 0.06, 0.11, 0.72)
    readonly property color activeTextCol: isLight ? "#FFFFFF" : "#060911"
    readonly property bool activeVisual: visible && (!Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized))
    readonly property bool _windowFocused: !Window.window || Window.window.active

    signal requestPopout()
    signal requestClose()

    // 5-Band EQ Values (-12 dB to +12 dB)
    property var bandValues: [0, 0, 0, 0, 0]
    property int currentPresetIndex: 0
    property int currentTab: 0 // 0: 5-Band EQ, 1: FFT Spectrum, 2: Analog VU, 3: Ambient & Signal Path
    property alias spectrumVizMode: spectrumWidget.vizMode

    readonly property var bands: [
        { freq: "60Hz", label: "60 Hz", desc: "Sub-Bass" },
        { freq: "230Hz", label: "230 Hz", desc: "Warmth" },
        { freq: "910Hz", label: "910 Hz", desc: "Midrange" },
        { freq: "3.6kHz", label: "3.6 kHz", desc: "Presence" },
        { freq: "14kHz", label: "14 kHz", desc: "Brilliance" }
    ]

    readonly property var presets: [
        { name: "Flat", values: [0, 0, 0, 0, 0] },
        { name: "Bass Boost", values: [8, 6, 2, 0, -1] },
        { name: "Rock", values: [5, 3, -1, 4, 6] },
        { name: "Pop", values: [-1, 2, 5, 3, -2] },
        { name: "Vocal", values: [-2, 1, 6, 4, 1] },
        { name: "Electronic", values: [6, 4, 0, 3, 7] },
        { name: "Jazz", values: [3, 2, -2, 3, 4] },
        { name: "Night", values: [2, 1, 0, -2, -3] }
    ]

    function applyPreset(index) {
        if (index < 0 || index >= presets.length) return
        currentPresetIndex = index
        bandValues = presets[index].values.slice()
        if (musicLoader && musicLoader.dspEngine) {
            musicLoader.dspEngine.applyEqPreset(index)
        }
    }

    function syncFromEngine() {
        if (musicLoader && musicLoader.dspEngine) {
            var engineGains = musicLoader.dspEngine.eqGains
            if (engineGains && engineGains.length === 5) {
                eqPanel.bandValues = engineGains.slice()
            }
            eqPanel.currentPresetIndex = musicLoader.dspEngine.eqPresetIndex
        }
    }

    Connections {
        target: musicLoader ? musicLoader.dspEngine : null
        function onEqGainsChanged() { syncFromEngine() }
        function onEqPresetIndexChanged() {
            if (musicLoader && musicLoader.dspEngine) {
                eqPanel.currentPresetIndex = musicLoader.dspEngine.eqPresetIndex
            }
        }
    }

    Component.onCompleted: syncFromEngine()

    Rectangle {
        anchors.fill: parent
        radius: eqPanel.isPoppedOut ? 14 : 20
        color: eqPanel.isPoppedOut ? (eqPanel.isLight ? "#F5F2EB" : "#F20B0F1A") : "transparent"
        border.color: eqPanel.isPoppedOut ? eqPanel.pillBorder : "transparent"
        border.width: eqPanel.isPoppedOut ? 1 : 0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // ================= 1. STUDIO HEADER BAR =================
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                // Accent pill bar
                Rectangle {
                    Layout.preferredWidth: 4
                    Layout.preferredHeight: 18
                    radius: 2
                    color: eqPanel.accentCol
                }

                // Master DSP Engine Power Switch
                Rectangle {
                    id: masterSwitch
                    readonly property bool dspOn: Boolean(musicLoader && musicLoader.dspEngine && musicLoader.dspEngine.enabled)
                    Layout.preferredWidth: 58
                    Layout.preferredHeight: 26
                    radius: 13
                    color: dspOn ? Qt.rgba(eqPanel.accentCol.r, eqPanel.accentCol.g, eqPanel.accentCol.b, 0.22) : eqPanel.pillFill
                    border.color: dspOn ? eqPanel.accentCol : eqPanel.pillBorder
                    border.width: 1

                    Row {
                        anchors.centerIn: parent
                        spacing: 4
                        AppIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "bolt"
                            size: 11
                            color: masterSwitch.dspOn ? eqPanel.accentCol : eqPanel.fgMuted
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: masterSwitch.dspOn ? "ON" : "OFF"
                            color: masterSwitch.dspOn ? eqPanel.fgPrimary : eqPanel.fgMuted
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (musicLoader && musicLoader.dspEngine) {
                                musicLoader.dspEngine.enabled = !musicLoader.dspEngine.enabled
                            }
                        }
                    }
                }

                Text {
                    text: "COCKPIT STUDIO DSP SUITE"
                    color: eqPanel.fgPrimary
                    font.family: "Segoe UI"
                    font.pixelSize: 13
                    font.bold: true
                    font.letterSpacing: 0.9
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                // True Signal-Routing Status Pill
                Rectangle {
                    id: dspStatusBadge
                    readonly property bool masterEnabled: Boolean(musicLoader && musicLoader.dspEngine && musicLoader.dspEngine.enabled)
                    readonly property bool realDspActive: Boolean(masterEnabled && musicLoader.dspEngine.masterRoutingActive)
                    visible: musicLoader !== null
                    Layout.preferredHeight: 22
                    Layout.preferredWidth: dspBadgeRow.implicitWidth + 14
                    radius: 11
                    color: !masterEnabled ? eqPanel.pillFill : (realDspActive ? "#2216A34A" : eqPanel.pillFill)
                    border.color: !masterEnabled ? eqPanel.pillBorder : (realDspActive ? (eqPanel.isLight ? "#15803D" : "#4ADE80") : eqPanel.pillBorder)
                    border.width: 1

                    Row {
                        id: dspBadgeRow
                        anchors.centerIn: parent
                        spacing: 5
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: !dspStatusBadge.masterEnabled ? eqPanel.fgMuted : (dspStatusBadge.realDspActive ? (eqPanel.isLight ? "#15803D" : "#4ADE80") : eqPanel.fgMuted)
                        }
                        Text {
                            text: !dspStatusBadge.masterEnabled ? "DSP BYPASSED" : (dspStatusBadge.realDspActive ? "32-BIT MASTER DSP" : "BIT-EXACT DIRECT")
                            color: !dspStatusBadge.masterEnabled ? eqPanel.fgMuted : (dspStatusBadge.realDspActive ? (eqPanel.isLight ? "#15803D" : "#86EFAC") : eqPanel.fgSecondary)
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }

                // Pop-out to Separate Native Window
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    visible: !eqPanel.isPoppedOut
                    color: popoutArea.containsMouse ? eqPanel.pillHover : eqPanel.pillFill
                    border.color: eqPanel.pillBorder
                    border.width: 1
                    AppIcon { anchors.centerIn: parent; name: "popout"; size: 13; color: eqPanel.fgSecondary }
                    MouseArea {
                        id: popoutArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: eqPanel.requestPopout()
                    }
                }

                // Close Button
                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: 14
                    color: closeArea.containsMouse ? "#F43F5E" : eqPanel.pillFill
                    Behavior on color { ColorAnimation { duration: 150 } }
                    AppIcon { anchors.centerIn: parent; name: "close"; size: 13; color: closeArea.containsMouse ? "#FFFFFF" : eqPanel.fgPrimary }
                    MouseArea {
                        id: closeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: eqPanel.requestClose()
                    }
                }
            }

            // ================= 2. STUDIO SUITE TAB BAR =================
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                radius: 10
                color: eqPanel.isLight ? "#E2DCD0" : "#120F172A"
                border.color: eqPanel.pillBorder
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 4

                    Repeater {
                        model: [
                            { idx: 0, icon: "eq", label: "TOUCH EQ" },
                            { idx: 1, icon: "spectrum", label: "SPECTRUM" },
                            { idx: 2, icon: "gauge", label: "ANALOG VU" },
                            { idx: 3, icon: "sparkles", label: "AMBIENT" },
                            { idx: 4, icon: "scope", label: "SCOPE" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isTabActive: eqPanel.currentTab === modelData.idx
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 7
                            color: isTabActive ? eqPanel.accentCol : (tabMa.containsMouse ? eqPanel.pillHover : "transparent")
                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                AppIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: modelData.icon
                                    size: 12
                                    color: isTabActive ? eqPanel.activeTextCol : eqPanel.fgMuted
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: isTabActive ? eqPanel.activeTextCol : eqPanel.fgSecondary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 0.3
                                }
                            }
                            MouseArea {
                                id: tabMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: eqPanel.currentTab = modelData.idx
                            }
                        }
                    }
                }
            }

            // ================= 3. DYNAMIC WORKSPACE VIEWS =================
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                // VIEW 0: 5-BAND PARAMETRIC EQ CONSOLE
                Item {
                    anchors.fill: parent
                    visible: eqPanel.currentTab === 0

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 12

                        // Presets Strip
                        ScrollView {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            ScrollBar.vertical.policy: ScrollBar.AlwaysOff

                            RowLayout {
                                spacing: 8
                                Repeater {
                                    model: eqPanel.presets
                                    Rectangle {
                                        required property var modelData
                                        required property int index
                                        readonly property bool isSel: eqPanel.currentPresetIndex === index
                                        width: presetText.implicitWidth + 24
                                        height: 28
                                        radius: 14
                                        color: isSel ? eqPanel.accentCol : (presetMouse.containsMouse ? eqPanel.pillHover : eqPanel.pillFill)
                                        border.color: isSel ? eqPanel.accentCol : eqPanel.pillBorder
                                        border.width: 1

                                        Text {
                                            id: presetText
                                            anchors.centerIn: parent
                                            text: modelData.name
                                            color: isSel ? eqPanel.activeTextCol : eqPanel.fgPrimary
                                            font.family: "Segoe UI"
                                            font.pixelSize: 11
                                            font.bold: isSel
                                        }

                                        MouseArea {
                                            id: presetMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: eqPanel.applyPreset(index)
                                        }
                                    }
                                }
                            }
                        }

                        // FabFilter Pro-Q Style Interactive Curve + Live 32-Band FFT Backdrop
                        Rectangle {
                            id: touchEqFrame
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 14
                            color: eqPanel.isLight ? "#100F172A" : "#80050912"
                            border.color: eqPanel.pillBorder
                            border.width: 1
                            clip: true

                            property int activeBandIndex: -1
                            property int hoveredBandIndex: -1
                            property bool freehandSculpt: false
                            property real lastFftPaintMs: 0

                            readonly property real padL: 34
                            readonly property real padR: 16
                            readonly property real padT: 24
                            readonly property real padB: 28
                            readonly property real plotW: Math.max(40, width - padL - padR)
                            readonly property real plotH: Math.max(40, height - padT - padB)

                            function bandX(idx) {
                                return padL + ((idx + 0.5) / 5.0) * plotW
                            }

                            function dbToY(db) {
                                var clamped = Math.max(-12.0, Math.min(12.0, db))
                                var norm = 1.0 - ((clamped + 12.0) / 24.0)
                                return padT + norm * plotH
                            }

                            function yToDb(py) {
                                var clampedY = Math.max(padT, Math.min(padT + plotH, py))
                                var norm = 1.0 - ((clampedY - padT) / Math.max(1, plotH))
                                var db = Math.round((norm * 24.0 - 12.0) * 2.0) / 2.0
                                return Math.max(-12.0, Math.min(12.0, db))
                            }

                            function nearestBand(px) {
                                var rel = (px - padL) / Math.max(1, plotW)
                                var idx = Math.floor(rel * 5.0)
                                return Math.max(0, Math.min(4, idx))
                            }

                            function setBandDb(idx, db) {
                                var clamped = Math.max(-12.0, Math.min(12.0, Math.round(db * 2.0) / 2.0))
                                if (Math.abs((eqPanel.bandValues[idx] || 0) - clamped) < 0.01) return
                                var newVals = eqPanel.bandValues.slice()
                                newVals[idx] = clamped
                                eqPanel.bandValues = newVals
                                eqPanel.currentPresetIndex = -1
                                if (musicLoader && musicLoader.dspEngine) {
                                    musicLoader.dspEngine.setEqBandGain(idx, clamped)
                                }
                            }

                            Connections {
                                target: (musicLoader && musicLoader.dspEngine && eqPanel.activeVisual && eqPanel.currentTab === 0) ? musicLoader.dspEngine : null
                                function onSpectrumUpdated() {
                                    if (!eqPanel._windowFocused) return
                                    var now = Date.now()
                                    if (now - touchEqFrame.lastFftPaintMs >= 33) {
                                        touchEqFrame.lastFftPaintMs = now
                                        eqCurveCanvas.requestPaint()
                                    }
                                }
                            }

                            // Left dB Graticule Labels (+12 / +6 / 0 / -6 / -12)
                            Repeater {
                                model: [12, 6, 0, -6, -12]
                                delegate: Text {
                                    required property int modelData
                                    x: 6
                                    y: touchEqFrame.dbToY(modelData) - height * 0.5
                                    width: 24
                                    horizontalAlignment: Text.AlignRight
                                    text: (modelData > 0 ? "+" : "") + modelData
                                    color: modelData === 0 ? eqPanel.fgSecondary : eqPanel.fgMuted
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: modelData === 0
                                }
                            }

                            Canvas {
                                id: eqCurveCanvas
                                anchors.fill: parent
                                readonly property var curveGains: eqPanel.bandValues
                                readonly property color lineAccent: eqPanel.accentCol

                                property bool _paintedOnce: false
                                Timer {
                                    id: eqResizeTimer
                                    interval: 70
                                    repeat: false
                                    onTriggered: if (eqCurveCanvas.width >= 60 && eqCurveCanvas.height >= 60) { eqCurveCanvas._paintedOnce = true; eqCurveCanvas.requestPaint() }
                                }
                                function _scheduleResizePaint() {
                                    if (width < 60 || height < 60) return
                                    if (!_paintedOnce) { _paintedOnce = true; requestPaint() }
                                    else eqResizeTimer.restart()
                                }
                                onCurveGainsChanged: requestPaint()
                                onLineAccentChanged: requestPaint()
                                onWidthChanged: _scheduleResizePaint()
                                onHeightChanged: _scheduleResizePaint()

                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var g = curveGains
                                    if (!g || g.length < 5 || width < 60 || height < 60) return

                                    var pL = touchEqFrame.padL
                                    var pR = width - touchEqFrame.padR
                                    var pW = Math.max(20, pR - pL)
                                    var pT = touchEqFrame.padT
                                    var pB = height - touchEqFrame.padB
                                    var pH = Math.max(20, pB - pT)
                                    var cy = touchEqFrame.dbToY(0)

                                    function rgbaCss(col, a) {
                                        return "rgba(" + Math.round(col.r * 255) + "," + Math.round(col.g * 255) + "," + Math.round(col.b * 255) + "," + a + ")"
                                    }

                                    // 1. Graticule Horizontal & Vertical Frequency Lines
                                    var gridDbs = [12, 6, 0, -6, -12]
                                    for (var gi = 0; gi < gridDbs.length; ++gi) {
                                        var gy = touchEqFrame.dbToY(gridDbs[gi])
                                        ctx.beginPath()
                                        ctx.lineWidth = (gridDbs[gi] === 0) ? 1.1 : 0.7
                                        ctx.strokeStyle = (gridDbs[gi] === 0)
                                                          ? (eqPanel.isLight ? "rgba(15,23,42,0.24)" : "rgba(148,163,184,0.28)")
                                                          : (eqPanel.isLight ? "rgba(15,23,42,0.08)" : "rgba(148,163,184,0.10)")
                                        ctx.moveTo(pL, gy)
                                        ctx.lineTo(pR, gy)
                                        ctx.stroke()
                                    }
                                    for (var bi = 0; bi < 5; ++bi) {
                                        var gx = touchEqFrame.bandX(bi)
                                        ctx.beginPath()
                                        ctx.lineWidth = 0.7
                                        ctx.strokeStyle = eqPanel.isLight ? "rgba(15,23,42,0.08)" : "rgba(148,163,184,0.09)"
                                        ctx.moveTo(gx, pT)
                                        ctx.lineTo(gx, pB)
                                        ctx.stroke()
                                    }

                                    // 2. Live 32-Band FFT Spectrum Analyzer Backdrop
                                    var dsp = (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine : null
                                    var fftBands = dsp ? dsp.bands : null
                                    if (fftBands && fftBands.length >= 16) {
                                        var nb = fftBands.length
                                        ctx.beginPath()
                                        ctx.moveTo(pL, pB)
                                        for (var fi = 0; fi < nb; ++fi) {
                                            var fx = pL + (fi / (nb - 1)) * pW
                                            var amp = Math.max(0.0, Math.min(1.0, fftBands[fi]))
                                            var fy = pB - Math.pow(amp, 0.78) * pH * 0.88
                                            ctx.lineTo(fx, fy)
                                        }
                                        ctx.lineTo(pR, pB)
                                        ctx.closePath()
                                        var fftGrad = ctx.createLinearGradient(0, pT, 0, pB)
                                        fftGrad.addColorStop(0.0, rgbaCss(lineAccent, eqPanel.isLight ? 0.22 : 0.28))
                                        fftGrad.addColorStop(1.0, rgbaCss(lineAccent, 0.02))
                                        ctx.fillStyle = fftGrad
                                        ctx.fill()

                                        ctx.beginPath()
                                        for (var fj = 0; fj < nb; ++fj) {
                                            var fx2 = pL + (fj / (nb - 1)) * pW
                                            var amp2 = Math.max(0.0, Math.min(1.0, fftBands[fj]))
                                            var fy2 = pB - Math.pow(amp2, 0.78) * pH * 0.88
                                            if (fj === 0) ctx.moveTo(fx2, fy2)
                                            else ctx.lineTo(fx2, fy2)
                                        }
                                        ctx.lineWidth = 1.1
                                        ctx.strokeStyle = rgbaCss(lineAccent, eqPanel.isLight ? 0.42 : 0.45)
                                        ctx.stroke()
                                    }

                                    // 3. Catmull-Rom Parametric EQ Response Curve
                                    var pts = []
                                    for (var i = 0; i < 5; ++i) {
                                        pts.push({ x: touchEqFrame.bandX(i), y: touchEqFrame.dbToY(g[i]) })
                                    }
                                    var ext = [{ x: pL, y: pts[0].y }].concat(pts).concat([{ x: pR, y: pts[4].y }])

                                    function traceSpline() {
                                        ctx.moveTo(ext[0].x, ext[0].y)
                                        var steps = 14
                                        for (var k = 0; k < ext.length - 1; ++k) {
                                            var p0 = ext[Math.max(0, k - 1)]
                                            var p1 = ext[k]
                                            var p2 = ext[k + 1]
                                            var p3 = ext[Math.min(ext.length - 1, k + 2)]
                                            for (var s = 1; s <= steps; ++s) {
                                                var t = s / steps
                                                var t2 = t * t
                                                var t3 = t2 * t
                                                var sx = 0.5 * ((2 * p1.x)
                                                                + (-p0.x + p2.x) * t
                                                                + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2
                                                                + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
                                                var sy = 0.5 * ((2 * p1.y)
                                                                + (-p0.y + p2.y) * t
                                                                + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2
                                                                + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3)
                                                sy = Math.max(pT, Math.min(pB, sy))
                                                ctx.lineTo(sx, sy)
                                            }
                                        }
                                    }

                                    ctx.beginPath()
                                    traceSpline()
                                    ctx.lineTo(pR, cy)
                                    ctx.lineTo(pL, cy)
                                    ctx.closePath()
                                    var fillGrad = ctx.createLinearGradient(0, pT, 0, pB)
                                    fillGrad.addColorStop(0.0, rgbaCss(lineAccent, 0.30))
                                    fillGrad.addColorStop(0.5, rgbaCss(lineAccent, 0.06))
                                    fillGrad.addColorStop(1.0, rgbaCss(lineAccent, 0.24))
                                    ctx.fillStyle = fillGrad
                                    ctx.fill()

                                    // Outer glow + crisp curve
                                    ctx.beginPath()
                                    traceSpline()
                                    ctx.lineWidth = 5.0
                                    ctx.strokeStyle = rgbaCss(lineAccent, 0.24)
                                    ctx.stroke()

                                    ctx.beginPath()
                                    traceSpline()
                                    ctx.lineWidth = 2.2
                                    ctx.strokeStyle = rgbaCss(lineAccent, 0.95)
                                    ctx.stroke()
                                }
                            }

                            // Bottom Frequency Axis Labels
                            Repeater {
                                model: eqPanel.bands
                                delegate: Text {
                                    required property var modelData
                                    required property int index
                                    x: touchEqFrame.bandX(index) - width * 0.5
                                    y: touchEqFrame.height - 20
                                    text: modelData.label
                                    color: (touchEqFrame.activeBandIndex === index || touchEqFrame.hoveredBandIndex === index)
                                           ? eqPanel.accentCol : eqPanel.fgSecondary
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.bold: true
                                }
                            }

                            // Glowing Parametric Handle Nodes Directly on the Curve
                            Repeater {
                                model: 5
                                delegate: Item {
                                    required property int index
                                    readonly property real dbVal: eqPanel.bandValues[index] || 0
                                    readonly property bool isHot: touchEqFrame.activeBandIndex === index || touchEqFrame.hoveredBandIndex === index
                                    x: touchEqFrame.bandX(index) - width * 0.5
                                    y: touchEqFrame.dbToY(dbVal) - height * 0.5
                                    width: 26
                                    height: 26

                                    // Outer ambient halo
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: isHot ? 26 : 18
                                        height: width
                                        radius: width * 0.5
                                        color: Qt.rgba(eqPanel.accentCol.r, eqPanel.accentCol.g, eqPanel.accentCol.b, isHot ? 0.32 : (Math.abs(dbVal) > 0.1 ? 0.20 : 0.10))
                                        Behavior on width { NumberAnimation { duration: 120 } }
                                    }

                                    // Precision Control Node
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: isHot ? 15 : 12
                                        height: width
                                        radius: width * 0.5
                                        color: isHot ? eqPanel.accentCol : (eqPanel.isLight ? "#FFFFFF" : "#0B1220")
                                        border.color: eqPanel.accentCol
                                        border.width: 2.0
                                        Behavior on width { NumberAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: (index + 1)
                                            color: isHot ? eqPanel.activeTextCol : eqPanel.fgPrimary
                                            font.family: "Cascadia Mono"
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }
                                }
                            }

                            // Floating dB / Freq HUD Capsule Above Active / Hovered Node
                            Rectangle {
                                readonly property int targetIdx: touchEqFrame.activeBandIndex >= 0 ? touchEqFrame.activeBandIndex : touchEqFrame.hoveredBandIndex
                                visible: targetIdx >= 0
                                readonly property real valDb: targetIdx >= 0 ? (eqPanel.bandValues[targetIdx] || 0) : 0
                                x: targetIdx >= 0 ? Math.max(8, Math.min(touchEqFrame.width - width - 8, touchEqFrame.bandX(targetIdx) - width * 0.5)) : 0
                                y: targetIdx >= 0 ? Math.max(4, touchEqFrame.dbToY(valDb) - height - 14) : 0
                                width: hudNodeTxt.implicitWidth + 14
                                height: 20
                                radius: 10
                                color: eqPanel.isLight ? "#EE0F172A" : "#E8060B14"
                                border.color: eqPanel.accentCol
                                border.width: 1
                                Text {
                                    id: hudNodeTxt
                                    anchors.centerIn: parent
                                    readonly property string lbl: (parent.targetIdx >= 0 && parent.targetIdx < eqPanel.bands.length) ? eqPanel.bands[parent.targetIdx].label : ""
                                    text: (parent.valDb > 0 ? "+" : "") + parent.valDb.toFixed(1) + " dB · " + lbl
                                    color: "#F8FAFC"
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                            }

                            // Full-Canvas Interactive Drag & Freehand Curve Sculpting Area
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                cursorShape: Qt.PointingHandCursor
                                onPositionChanged: (mouse) => {
                                    var nearIdx = touchEqFrame.nearestBand(mouse.x)
                                    touchEqFrame.hoveredBandIndex = nearIdx
                                    if (pressed) {
                                        var idx = touchEqFrame.freehandSculpt ? nearIdx : (touchEqFrame.activeBandIndex >= 0 ? touchEqFrame.activeBandIndex : nearIdx)
                                        touchEqFrame.activeBandIndex = idx
                                        touchEqFrame.setBandDb(idx, touchEqFrame.yToDb(mouse.y))
                                    }
                                }
                                onPressed: (mouse) => {
                                    var nearIdx = touchEqFrame.nearestBand(mouse.x)
                                    var nx = touchEqFrame.bandX(nearIdx)
                                    var ny = touchEqFrame.dbToY(eqPanel.bandValues[nearIdx] || 0)
                                    var distToNode = Math.hypot(mouse.x - nx, mouse.y - ny)
                                    touchEqFrame.freehandSculpt = (distToNode > 26) || Boolean(mouse.modifiers & Qt.ShiftModifier)
                                    touchEqFrame.activeBandIndex = nearIdx
                                    touchEqFrame.setBandDb(nearIdx, touchEqFrame.yToDb(mouse.y))
                                }
                                onReleased: {
                                    touchEqFrame.activeBandIndex = -1
                                    touchEqFrame.freehandSculpt = false
                                }
                                onExited: touchEqFrame.hoveredBandIndex = -1
                                onDoubleClicked: (mouse) => {
                                    var idx = touchEqFrame.nearestBand(mouse.x)
                                    touchEqFrame.setBandDb(idx, 0.0)
                                }
                                onWheel: (wheel) => {
                                    var idx = touchEqFrame.nearestBand(wheel.x)
                                    touchEqFrame.hoveredBandIndex = idx
                                    var step = (wheel.angleDelta.y >= 0) ? 0.5 : -0.5
                                    touchEqFrame.setBandDb(idx, (eqPanel.bandValues[idx] || 0) + step)
                                    wheel.accepted = true
                                }
                            }
                        }

                        // Bottom Studio Actions & Reset
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Item { Layout.fillWidth: true }

                            Rectangle {
                                id: normEqPill
                                readonly property bool normOn: Boolean(musicLoader && musicLoader.dspEngine && musicLoader.dspEngine.loudnessNormalization)
                                readonly property real gainDb: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.normalizationGainDb : 0.0
                                Layout.preferredWidth: normEqTxt.implicitWidth + 18
                                Layout.preferredHeight: 26
                                radius: 13
                                color: normOn ? "#2522C55E" : (normPillArea.containsMouse ? eqPanel.pillHover : eqPanel.pillFill)
                                border.color: normOn ? (eqPanel.isLight ? "#15803D" : "#4ADE80") : eqPanel.pillBorder
                                border.width: 1
                                Text {
                                    id: normEqTxt
                                    anchors.centerIn: parent
                                    text: "-14 LUFS " + (normEqPill.normOn ? ((normEqPill.gainDb >= 0 ? "+" : "") + normEqPill.gainDb.toFixed(1) + "dB") : "OFF")
                                    color: normEqPill.normOn ? (eqPanel.isLight ? "#15803D" : "#4ADE80") : eqPanel.fgMuted
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                                MouseArea {
                                    id: normPillArea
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
                                id: cfEqPill
                                readonly property bool isSmart: Boolean(musicLoader && musicLoader.smartAutoMix)
                                readonly property int cfSec: musicLoader ? musicLoader.crossfadeSeconds : 0
                                readonly property bool isMixActive: Boolean(musicLoader && musicLoader.isAutoMixing)
                                Layout.preferredWidth: cfEqTxt.implicitWidth + 18
                                Layout.preferredHeight: 26
                                radius: 13
                                color: (isSmart || cfSec > 0) ? Qt.rgba(eqPanel.accentCol.r, eqPanel.accentCol.g, eqPanel.accentCol.b, isMixActive ? 0.34 : 0.22) : (cfPillArea.containsMouse ? eqPanel.pillHover : eqPanel.pillFill)
                                border.color: (isSmart || cfSec > 0) ? eqPanel.accentCol : eqPanel.pillBorder
                                border.width: 1
                                Text {
                                    id: cfEqTxt
                                    anchors.centerIn: parent
                                    text: {
                                        if (!musicLoader) return "Gapless"
                                        if (cfEqPill.isMixActive) return "AutoMix " + Math.round(musicLoader.autoMixProgress * 100) + "%"
                                        if (cfEqPill.isSmart) {
                                            var k = musicLoader.currentCamelotKey
                                            return k ? ("AutoMix AI · " + k) : "AutoMix AI"
                                        }
                                        return cfEqPill.cfSec > 0 ? ("Fade " + cfEqPill.cfSec + "s") : "Gapless"
                                    }
                                    color: (cfEqPill.isSmart || cfEqPill.cfSec > 0) ? eqPanel.accentCol : eqPanel.fgMuted
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                                MouseArea {
                                    id: cfPillArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (musicLoader) musicLoader.cycleAutoMixOrCrossfade()
                                    }
                                }
                            }

                            Rectangle {
                                id: vocalEqPill
                                readonly property bool isKaraOn: Boolean(musicLoader && musicLoader.karaokeSingActive)
                                readonly property bool isAiStem: Boolean(musicLoader && musicLoader.karaokeAiStemActive)
                                readonly property real vLvl: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.vocalRemovalLevel : 0.0
                                Layout.preferredWidth: vEqTxt.implicitWidth + 18
                                Layout.preferredHeight: 26
                                radius: 13
                                color: isKaraOn ? "#25F43F5E" : (vocalEqArea.containsMouse ? eqPanel.pillHover : eqPanel.pillFill)
                                border.color: isKaraOn ? "#FB7185" : eqPanel.pillBorder
                                border.width: 1
                                Text {
                                    id: vEqTxt
                                    anchors.centerIn: parent
                                    text: vocalEqPill.isAiStem
                                          ? "Karaoke AI"
                                          : (vocalEqPill.isKaraOn ? ("Sing -" + Math.round(vocalEqPill.vLvl * 100) + "%") : "Karaoke Off")
                                    color: vocalEqPill.isKaraOn ? (eqPanel.isLight ? "#BE123C" : "#FDA4AF") : eqPanel.fgMuted
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                }
                                MouseArea {
                                    id: vocalEqArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!musicLoader) return
                                        musicLoader.toggleKaraokeSingMode()
                                    }
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 92
                                Layout.preferredHeight: 26
                                radius: 13
                                color: resetArea.containsMouse ? eqPanel.accentCol : eqPanel.pillFill
                                border.color: resetArea.containsMouse ? eqPanel.accentCol : eqPanel.pillBorder
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: "Reset (0 dB)"
                                    color: resetArea.containsMouse ? eqPanel.activeTextCol : eqPanel.fgPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                MouseArea {
                                    id: resetArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: eqPanel.applyPreset(0)
                                }
                            }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }

                // VIEW 1: 32-Band Real-Time FFT Spectrum Visualizer
                SpectrumVisualizer {
                    id: spectrumWidget
                    anchors.fill: parent
                    visible: eqPanel.currentTab === 1
                    activeVisual: eqPanel.activeVisual
                    dspEngine: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine : null
                    currentTheme: eqPanel.currentTheme
                }

                // VIEW 2: Dual Vintage Analog VU Meters
                VuMeterVisualizer {
                    anchors.fill: parent
                    visible: eqPanel.currentTab === 2
                    activeVisual: eqPanel.activeVisual
                    dspEngine: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine : null
                    currentTheme: eqPanel.currentTheme
                }

                // VIEW 3: Real-Time Ambient Soundscape Mixer, Pomodoro & Audiophile Signal Path HUD
                Item {
                    anchors.fill: parent
                    visible: eqPanel.currentTab === 3

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 12

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 14
                            color: eqPanel.cardSurface
                            border.color: eqPanel.pillBorder
                            border.width: 1

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 10

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: "AMBIENT SOUNDSCAPE MIXER (STEREO SYNTHESIS)"
                                        color: eqPanel.accentCol
                                        font.family: "Segoe UI"
                                        font.pixelSize: 11
                                        font.bold: true
                                        font.letterSpacing: 0.7
                                        Layout.fillWidth: true
                                    }
                                    Rectangle {
                                        Layout.preferredHeight: 22
                                        Layout.preferredWidth: muteAmbTxt.implicitWidth + 14
                                        radius: 11
                                        color: muteAmbArea.containsMouse ? "#30EF4444" : eqPanel.pillFill
                                        border.color: eqPanel.pillBorder
                                        Text {
                                            id: muteAmbTxt
                                            anchors.centerIn: parent
                                            text: "Clear All"
                                            color: eqPanel.fgPrimary
                                            font.family: "Segoe UI"
                                            font.pixelSize: 10
                                            font.bold: true
                                        }
                                        MouseArea {
                                            id: muteAmbArea
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!musicLoader || !musicLoader.dspEngine) return
                                                musicLoader.dspEngine.setAmbientRainLevel(0.0)
                                                musicLoader.dspEngine.setAmbientCafeLevel(0.0)
                                                musicLoader.dspEngine.setAmbientFireplaceLevel(0.0)
                                                musicLoader.dspEngine.vinylCrackle = 0.0
                                                musicLoader.dspEngine.setReverbLevel(0.0)
                                                musicLoader.dspEngine.setSoundColorMode(0)
                                            }
                                        }
                                    }
                                }

                                Repeater {
                                    model: [
                                        { key: "rain", icon: "rain", label: "Soft Rain", accent: "#38BDF8" },
                                        { key: "cafe", icon: "coffee", label: "Warm Cafe", accent: "#C084FC" },
                                        { key: "fire", icon: "flame", label: "Fireplace", accent: "#F59E0B" },
                                        { key: "crackle", icon: "vinyl", label: "Vinyl Crackle", accent: "#94A3B8" },
                                        { key: "reverb", icon: "sparkles", label: "Stereo Reverb", accent: "#818CF8" },
                                        { key: "room", icon: "split", label: "Room Size", accent: "#34D399" }
                                    ]
                                    delegate: RowLayout {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        spacing: 10
                                        readonly property real val: {
                                            if (!musicLoader || !musicLoader.dspEngine) return 0.0
                                            if (modelData.key === "rain") return musicLoader.dspEngine.ambientRainLevel
                                            if (modelData.key === "cafe") return musicLoader.dspEngine.ambientCafeLevel
                                            if (modelData.key === "fire") return musicLoader.dspEngine.ambientFireplaceLevel
                                            if (modelData.key === "reverb") return musicLoader.dspEngine.reverbLevel
                                            if (modelData.key === "room") return (musicLoader.dspEngine.reverbRoomSize - 0.20) / 0.76
                                            return musicLoader.dspEngine.vinylCrackle
                                        }

                                        AppIcon {
                                            name: modelData.icon
                                            size: 16
                                            color: val > 0.02 ? modelData.accent : eqPanel.fgMuted
                                        }
                                        Text {
                                            text: modelData.label
                                            color: eqPanel.fgPrimary
                                            font.family: "Segoe UI"
                                            font.pixelSize: 12
                                            font.bold: val > 0.02
                                            Layout.preferredWidth: 124
                                        }

                                        Rectangle {
                                            id: ambTrack
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 10
                                            radius: 5
                                            color: eqPanel.isLight ? "#240F172A" : "#1A2334"
                                            border.color: eqPanel.pillBorder

                                            Rectangle {
                                                width: Math.max(0, Math.min(parent.width, val * parent.width))
                                                height: parent.height
                                                radius: 5
                                                color: modelData.accent
                                            }

                                            Rectangle {
                                                x: Math.max(0, Math.min(parent.width - width, val * parent.width - width / 2))
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 14; height: 14; radius: 7
                                                color: "#FFFFFF"
                                                border.color: modelData.accent
                                                border.width: 2
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                anchors.topMargin: -6
                                                anchors.bottomMargin: -6
                                                preventStealing: true
                                                cursorShape: Qt.PointingHandCursor
                                                function applyAt(mx) {
                                                    if (!musicLoader || !musicLoader.dspEngine) return
                                                    var nv = Math.max(0.0, Math.min(1.0, mx / width))
                                                    if (modelData.key === "rain") musicLoader.dspEngine.setAmbientRainLevel(nv)
                                                    else if (modelData.key === "cafe") musicLoader.dspEngine.setAmbientCafeLevel(nv)
                                                    else if (modelData.key === "fire") musicLoader.dspEngine.setAmbientFireplaceLevel(nv)
                                                    else if (modelData.key === "reverb") musicLoader.dspEngine.setReverbLevel(nv)
                                                    else if (modelData.key === "room") musicLoader.dspEngine.setReverbRoomSize(0.20 + nv * 0.76)
                                                    else musicLoader.dspEngine.vinylCrackle = nv
                                                }
                                                onPressed: (mouse) => applyAt(mouse.x)
                                                onPositionChanged: (mouse) => { if (pressed) applyAt(mouse.x) }
                                            }
                                        }

                                        Text {
                                            text: Math.round(val * 100) + "%"
                                            color: val > 0.02 ? modelData.accent : "#64748B"
                                            font.family: "Cascadia Mono"
                                            font.pixelSize: 11
                                            font.bold: true
                                            horizontalAlignment: Text.AlignRight
                                            Layout.preferredWidth: 38
                                        }
                                    }
                                }
                            }
                        }

                        // Quick 1-Tap Vibe Scenes Strip
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 34
                            spacing: 8

                            Text {
                                text: "SCENES"
                                color: eqPanel.fgMuted
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                                font.letterSpacing: 0.8
                            }

                            Repeater {
                                model: [
                                    { idx: 0, label: "Deep Focus", accent: "#38BDF8" },
                                    { idx: 1, label: "Late Night", accent: "#F59E0B" },
                                    { idx: 2, label: "Karaoke Party", accent: "#EC4899" },
                                    { idx: 3, label: "Audiophile Pure", accent: "#4ADE80" }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property color scCol: modelData.accent
                                    readonly property bool isActive: musicLoader && musicLoader.activeSceneIndex === modelData.idx
                                    Layout.fillWidth: true
                                    height: 30
                                    radius: 15
                                    color: isActive
                                           ? Qt.rgba(scCol.r, scCol.g, scCol.b, 0.22)
                                           : (sceneMa.containsMouse ? eqPanel.pillHover : eqPanel.pillFill)
                                    border.color: isActive ? scCol : eqPanel.pillBorder
                                    border.width: 1

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Rectangle {
                                            width: 6; height: 6; radius: 3
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: scCol
                                            opacity: isActive ? 1.0 : 0.55
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.label
                                            color: isActive ? eqPanel.fgPrimary : eqPanel.fgSecondary
                                            font.family: "Segoe UI"
                                            font.pixelSize: 11
                                            font.weight: isActive ? Font.DemiBold : Font.Normal
                                            elide: Text.ElideRight
                                        }
                                    }

                                    MouseArea {
                                        id: sceneMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (musicLoader) musicLoader.applyVibeScene(modelData.idx)
                                        }
                                    }
                                }
                            }
                        }

                        // Audiophile Signal Path HUD + Pomodoro Row
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(92, signalPathCol.implicitHeight + 22)
                            radius: 14
                            color: eqPanel.cardSurface
                            border.color: eqPanel.pillBorder
                            border.width: 1

                            ColumnLayout {
                                id: signalPathCol
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        text: "AUDIOPHILE SIGNAL PATH"
                                        color: eqPanel.fgMuted
                                        font.family: "Segoe UI"
                                        font.pixelSize: 10
                                        font.bold: true
                                        font.letterSpacing: 0.7
                                        Layout.fillWidth: true
                                    }

                                    Rectangle {
                                        visible: Boolean(musicLoader && (musicLoader.currentBpm > 0 || musicLoader.isAutoMixing))
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: mixBadgeRow.implicitWidth + 14
                                        radius: 12
                                        color: (musicLoader && musicLoader.isAutoMixing)
                                            ? Qt.rgba(eqPanel.accentCol.r, eqPanel.accentCol.g, eqPanel.accentCol.b, 0.28)
                                            : eqPanel.pillFill
                                        border.color: (musicLoader && musicLoader.smartAutoMix) ? eqPanel.accentCol : eqPanel.pillBorder
                                        border.width: 1
                                        Row {
                                            id: mixBadgeRow
                                            anchors.centerIn: parent
                                            spacing: 5
                                            AppIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                name: "sparkles"
                                                size: 11
                                                color: (musicLoader && musicLoader.smartAutoMix) ? eqPanel.accentCol : eqPanel.fgMuted
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: {
                                                    if (!musicLoader) return ""
                                                    if (musicLoader.isAutoMixing && musicLoader.autoMixTelemetryText) return musicLoader.autoMixTelemetryText
                                                    var bpmPart = musicLoader.currentBpm > 0 ? (Math.round(musicLoader.currentBpm) + " BPM") : ""
                                                    var nextPart = musicLoader.nextTrackMixPreview ? musicLoader.nextTrackMixPreview : ""
                                                    return bpmPart ? (bpmPart + (nextPart ? (" • " + nextPart) : "")) : nextPart
                                                }
                                                color: eqPanel.fgPrimary
                                                font.family: "Cascadia Mono"
                                                font.pixelSize: 9
                                                font.bold: true
                                            }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (musicLoader) musicLoader.cycleAutoMixOrCrossfade()
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: pomoStudioRow.implicitWidth + 16
                                        radius: 12
                                        readonly property int pMode: musicLoader ? musicLoader.pomodoroMode : 0
                                        readonly property int pSec: musicLoader ? musicLoader.pomodoroRemainingSec : 0
                                        color: pMode === 1 ? "#2838BDF8" : (pMode === 2 ? "#2822C55E" : eqPanel.pillFill)
                                        border.color: pMode === 1 ? "#38BDF8" : (pMode === 2 ? "#4ADE80" : eqPanel.pillBorder)
                                        Row {
                                            id: pomoStudioRow
                                            anchors.centerIn: parent
                                            spacing: 5
                                            AppIcon {
                                                anchors.verticalCenter: parent.verticalCenter
                                                name: "clock"
                                                size: 12
                                                color: (pomoStudioRow.parent.pMode > 0) ? eqPanel.accentCol : eqPanel.fgMuted
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                readonly property int pMode: musicLoader ? musicLoader.pomodoroMode : 0
                                                readonly property int pSec: musicLoader ? musicLoader.pomodoroRemainingSec : 0
                                                text: {
                                                    if (pMode === 0) return "Focus 25/5: Off"
                                                    var mm = Math.floor(pSec / 60)
                                                    var ss = pSec % 60
                                                    return (pMode === 1 ? "Focus " : "Break ") + mm + ":" + (ss < 10 ? "0" : "") + ss
                                                }
                                                color: eqPanel.fgPrimary
                                                font.family: "Cascadia Mono"
                                                font.pixelSize: 10
                                                font.bold: true
                                            }
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (!musicLoader) return
                                                if (musicLoader.pomodoroMode === 0) musicLoader.startPomodoro(25, 5)
                                                else musicLoader.stopPomodoro()
                                            }
                                        }
                                    }
                                }

                                Flow {
                                    id: signalFlow
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: (musicLoader && musicLoader.signalPathNodes) ? musicLoader.signalPathNodes : []
                                        delegate: Row {
                                            required property string modelData
                                            required property int index
                                            spacing: 5
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                visible: index > 0
                                                text: "->"
                                                color: eqPanel.fgMuted
                                                font.family: "Cascadia Mono"
                                                font.pixelSize: 10
                                            }
                                            Rectangle {
                                                id: nodeChip
                                                height: 22
                                                width: Math.min(nodeTxt.implicitWidth + 14, Math.max(80, signalFlow.width - 28))
                                                radius: 6
                                                readonly property bool isBypass: modelData.indexOf("Bypassed") >= 0
                                                readonly property bool isMaster: !isBypass && (index === 0 || modelData.indexOf("WASAPI") >= 0 || modelData.indexOf("Bit-Clean") >= 0)
                                                color: isBypass ? eqPanel.pillFill : (isMaster ? "#2216A34A" : Qt.rgba(eqPanel.accentCol.r, eqPanel.accentCol.g, eqPanel.accentCol.b, 0.14))
                                                border.color: isBypass ? eqPanel.pillBorder : (isMaster ? (eqPanel.isLight ? "#15803D" : "#4ADE80") : Qt.rgba(eqPanel.accentCol.r, eqPanel.accentCol.g, eqPanel.accentCol.b, 0.45))
                                                border.width: 1
                                                Text {
                                                    id: nodeTxt
                                                    anchors.centerIn: parent
                                                    width: parent.width - 12
                                                    horizontalAlignment: Text.AlignHCenter
                                                    text: modelData
                                                    elide: Text.ElideRight
                                                    color: nodeChip.isBypass ? eqPanel.fgMuted : (nodeChip.isMaster ? (eqPanel.isLight ? "#15803D" : "#86EFAC") : eqPanel.fgPrimary)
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
                    }
                }

                // VIEW 4: REAL-PCM PHOSPHOR GONIOMETER & OSCILLOSCOPE (Lazy Loaded)
                Loader {
                    id: scopeTabLoader
                    anchors.fill: parent
                    active: eqPanel.currentTab === 4 && eqPanel.activeVisual
                    visible: eqPanel.currentTab === 4
                    sourceComponent: Component {
                        PhosphorScopeVisualizer {
                            anchors.fill: parent
                            dspEngine: eqPanel.musicLoader ? eqPanel.musicLoader.dspEngine : null
                            currentTheme: eqPanel.currentTheme
                            playing: Boolean(eqPanel.musicLoader && eqPanel.musicLoader.playing)
                            activeVisual: eqPanel.activeVisual && eqPanel.currentTab === 4
                        }
                    }
                }
            }
        }
    }
}
