import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import CustomImage 1.0

Item {
    id: galaxyRoot

    property var musicLoader: null
    property var currentTheme: null
    property Item backdropSource: null
    property bool activeStage: false

    signal requestClose()
    signal journeyStarted(int count)

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color accentSec: currentTheme ? currentTheme.accentSecondary : "#a855f7"
    readonly property color fgPrimary: isLight ? "#0F172A" : "#F8FAFC"
    readonly property color fgSecondary: isLight ? "#334155" : "#CBD5E1"
    readonly property color fgMuted: isLight ? "#64748B" : "#94A3B8"
    readonly property color pillFill: isLight ? "#D8EFEAE0" : "#AA0B101D"
    readonly property color pillBorder: isLight ? "#300F172A" : "#2EFFFFFF"

    property var starNodes: []
    property var _nodeByTrackIndex: ({})
    property int layoutMode: 0 // 0: ENERGY x MOOD, 1: CAMELOT WHEEL
    property int hoveredStarIndex: -1
    property int selectedStarIndex: -1
    property bool drawMode: false
    property bool isStroking: false
    property var journeyIndices: []
    property var strokePoints: []
    property string searchQuery: ""

    CustomImage {
        id: emptyGalaxyArtHolder
        visible: false
        width: 1
        height: 1
    }

    readonly property int currentTrackIndex: musicLoader ? musicLoader.currentIndex : -1
    readonly property real bassEnergy: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.bassEnergy : 0.0
    readonly property bool isPlaying: Boolean(musicLoader && musicLoader.playing)
    readonly property int focusTrackIndex: hoveredStarIndex >= 0
                                           ? hoveredStarIndex
                                           : (selectedStarIndex >= 0 ? selectedStarIndex : currentTrackIndex)
    readonly property var focusNode: (_nodeByTrackIndex && focusTrackIndex >= 0 && _nodeByTrackIndex[focusTrackIndex] !== undefined)
                                     ? _nodeByTrackIndex[focusTrackIndex] : null

    function refreshNodes() {
        if (!musicLoader) return
        var list = musicLoader.getSonicGalaxyNodes() || []
        starNodes = list
        var map = {}
        for (var i = 0; i < list.length; ++i) {
            map[list[i].index] = list[i]
        }
        _nodeByTrackIndex = map
        galaxyCanvas.requestPaint()
    }

    function nodeNormX(node) {
        if (!node) return 0.5
        return galaxyRoot.layoutMode === 1 ? node.wheelX : node.x
    }

    function nodeNormY(node) {
        if (!node) return 0.5
        return galaxyRoot.layoutMode === 1 ? node.wheelY : node.y
    }

    function nodeMatchesQuery(node) {
        var q = galaxyRoot.searchQuery.trim().toLowerCase()
        if (q === "") return true
        return (node.title || "").toLowerCase().indexOf(q) >= 0
               || (node.artist || "").toLowerCase().indexOf(q) >= 0
               || (node.genre || "").toLowerCase().indexOf(q) >= 0
               || (node.camelotKey || "").toLowerCase().indexOf(q) >= 0
    }

    function journeyPosOf(trackIdx) {
        for (var i = 0; i < journeyIndices.length; ++i) {
            if (journeyIndices[i] === trackIdx) return i
        }
        return -1
    }

    function isTwinOfFocus(trackIdx) {
        if (!focusNode || !focusNode.twins) return -1
        for (var i = 0; i < focusNode.twins.length; ++i) {
            if (focusNode.twins[i].index === trackIdx) return focusNode.twins[i].matchPct
        }
        return -1
    }

    function appendToJourneyNear(px, py) {
        var w = Math.max(1, starField.width)
        var h = Math.max(1, starField.height)
        var bestIdx = -1
        var bestDist = 38.0
        for (var i = 0; i < starNodes.length; ++i) {
            var nd = starNodes[i]
            var sx = nodeNormX(nd) * w
            var sy = nodeNormY(nd) * h
            var d = Math.hypot(px - sx, py - sy)
            if (d < bestDist) {
                bestDist = d
                bestIdx = nd.index
            }
        }
        if (bestIdx >= 0 && journeyIndices.indexOf(bestIdx) < 0) {
            var copy = journeyIndices.slice()
            copy.push(bestIdx)
            journeyIndices = copy
            selectedStarIndex = bestIdx
            galaxyCanvas.requestPaint()
        }
    }

    function clearJourney() {
        journeyIndices = []
        strokePoints = []
        galaxyCanvas.requestPaint()
    }

    function launchJourney() {
        if (!musicLoader || journeyIndices.length === 0) return
        var count = musicLoader.playSonicJourney(journeyIndices)
        if (count > 0) {
            galaxyRoot.journeyStarted(count)
        }
    }

    onActiveStageChanged: if (activeStage) refreshNodes()
    onMusicLoaderChanged: if (musicLoader) refreshNodes()
    onLayoutModeChanged: galaxyCanvas.requestPaint()
    onFocusTrackIndexChanged: galaxyCanvas.requestPaint()
    onJourneyIndicesChanged: galaxyCanvas.requestPaint()
    onSearchQueryChanged: galaxyCanvas.requestPaint()

    Connections {
        target: musicLoader
        function onPlaylistChanged() { if (galaxyRoot.activeStage) galaxyRoot.refreshNodes() }
        function onAlbumArtChanged() { if (galaxyRoot.activeStage) galaxyRoot.refreshNodes() }
    }

    Component.onCompleted: refreshNodes()

    // Frosted Deep Space / Braun Blueprint Surface
    FrostedSurface {
        anchors.fill: parent
        radius: 22
        tintColor: galaxyRoot.isLight ? "#E8EFE9DC" : "#070B14"
        tintOpacity: galaxyRoot.isLight ? 0.88 : 0.80
        borderColor: galaxyRoot.isLight ? "#2A0F172A" : "#22FFFFFF"
        backdropSource: galaxyRoot.backdropSource
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        anchors.bottomMargin: 88 // Keep clear of Apple Liquid Glass Floating Pill
        spacing: 10

        // ================= 1. TOP GALAXY CONTROL HEADER =================
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                radius: 12
                color: Qt.rgba(galaxyRoot.accentCol.r, galaxyRoot.accentCol.g, galaxyRoot.accentCol.b, 0.20)
                border.color: galaxyRoot.accentCol
                border.width: 1
                AppIcon { anchors.centerIn: parent; name: "galaxy"; size: 17; color: galaxyRoot.accentCol }
            }

            Column {
                spacing: 0
                Text {
                    text: "SONIC GALAXY"
                    color: galaxyRoot.fgPrimary
                    font.family: "Segoe UI"
                    font.pixelSize: 15
                    font.bold: true
                    font.letterSpacing: 1.2
                }
                Text {
                    text: galaxyRoot.starNodes.length + " STARS · "
                          + (galaxyRoot.layoutMode === 0 ? "ENERGY × MOOD" : "CAMELOT HARMONIC WHEEL")
                          + " · DRAG ACROSS STARS TO DRAW VIBE JOURNEY"
                    color: galaxyRoot.fgMuted
                    font.family: "Cascadia Mono"
                    font.pixelSize: 9
                }
            }

            Item { Layout.fillWidth: true }

            // Layout Mode Segmented Pill
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: layoutModeRow.implicitWidth + 6
                radius: 16
                color: galaxyRoot.pillFill
                border.color: galaxyRoot.pillBorder
                border.width: 1

                Row {
                    id: layoutModeRow
                    anchors.centerIn: parent
                    spacing: 3
                    Repeater {
                        model: [
                            { idx: 0, label: "ENERGY × MOOD" },
                            { idx: 1, label: "CAMELOT WHEEL" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool sel: galaxyRoot.layoutMode === modelData.idx
                            height: 26
                            width: lmTxt.implicitWidth + 18
                            radius: 13
                            color: sel ? galaxyRoot.accentCol : "transparent"
                            Text {
                                id: lmTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                color: sel ? (galaxyRoot.isLight ? "#FFFFFF" : "#060911") : galaxyRoot.fgSecondary
                                font.family: "Cascadia Mono"
                                font.pixelSize: 10
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: galaxyRoot.layoutMode = modelData.idx
                            }
                        }
                    }
                }
            }

            // Star Spotlight Search Input
            Rectangle {
                visible: galaxyRoot.width >= 820
                Layout.preferredWidth: 184
                Layout.preferredHeight: 32
                radius: 16
                color: galaxyRoot.pillFill
                border.color: searchField.activeFocus ? galaxyRoot.accentCol : galaxyRoot.pillBorder
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    spacing: 5
                    AppIcon { name: "search"; size: 12; color: galaxyRoot.fgMuted }
                    TextInput {
                        id: searchField
                        Layout.fillWidth: true
                        color: galaxyRoot.fgPrimary
                        font.family: "Segoe UI"
                        font.pixelSize: 11
                        clip: true
                        selectByMouse: true
                        onTextChanged: galaxyRoot.searchQuery = text
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Filter stars..."
                            color: galaxyRoot.fgMuted
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            visible: searchField.text.length === 0
                        }
                    }
                    Rectangle {
                        visible: searchField.text.length > 0
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: 9
                        color: galaxyRoot.isLight ? "#200F172A" : "#26FFFFFF"
                        Text { anchors.centerIn: parent; text: "×"; color: galaxyRoot.fgPrimary; font.pixelSize: 12; font.bold: true }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { searchField.text = ""; galaxyRoot.searchQuery = "" }
                        }
                    }
                }
            }

            // Draw Vibe Journey Mode Toggle
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: drawPillRow.implicitWidth + 18
                radius: 16
                color: galaxyRoot.drawMode ? galaxyRoot.accentSec : galaxyRoot.pillFill
                border.color: galaxyRoot.drawMode ? galaxyRoot.accentSec : galaxyRoot.pillBorder
                border.width: 1
                Row {
                    id: drawPillRow
                    anchors.centerIn: parent
                    spacing: 5
                    AppIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "sparkles"
                        size: 12
                        color: galaxyRoot.drawMode ? "#FFFFFF" : galaxyRoot.fgSecondary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: galaxyRoot.drawMode ? "DRAWING..." : "DRAW JOURNEY"
                        color: galaxyRoot.drawMode ? "#FFFFFF" : galaxyRoot.fgSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: galaxyRoot.drawMode = !galaxyRoot.drawMode
                }
            }

            // Close Stage
            Rectangle {
                Layout.preferredWidth: 32
                Layout.preferredHeight: 32
                radius: 16
                color: closeGalaxyMa.containsMouse ? "#F43F5E" : galaxyRoot.pillFill
                border.color: closeGalaxyMa.containsMouse ? "#F43F5E" : galaxyRoot.pillBorder
                border.width: 1
                AppIcon { anchors.centerIn: parent; name: "close"; size: 13; color: closeGalaxyMa.containsMouse ? "#FFFFFF" : galaxyRoot.fgPrimary }
                MouseArea {
                    id: closeGalaxyMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: galaxyRoot.requestClose()
                }
            }
        }

        // ================= 2. CONSTELLATION STARFIELD WORKSPACE =================
        Item {
            id: starField
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            // Nebula, Coordinate Grid, Sonic Twins Beams & Vibe Journey Comet Canvas
            Canvas {
                id: galaxyCanvas
                anchors.fill: parent
                Timer {
                    id: galaxyResizeDebounce
                    interval: 40
                    repeat: false
                    onTriggered: galaxyCanvas.requestPaint()
                }
                onWidthChanged: galaxyResizeDebounce.restart()
                onHeightChanged: galaxyResizeDebounce.restart()

                onPaint: {
                    var ctx = getContext("2d")
                    var w = width
                    var h = height
                    ctx.clearRect(0, 0, w, h)
                    if (w < 60 || h < 60) return

                    var isLight = galaxyRoot.isLight
                    var nodes = galaxyRoot.starNodes || []

                    function rgbaCss(colStr, a) {
                        var c = Qt.color(String(colStr))
                        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")"
                    }

                    // 1. Subtle Cluster Nebula Glows behind first few representative stars
                    var stepNeb = Math.max(1, Math.floor(nodes.length / 8))
                    for (var ni = 0; ni < nodes.length; ni += stepNeb) {
                        var nd = nodes[ni]
                        var nx = galaxyRoot.nodeNormX(nd) * w
                        var ny = galaxyRoot.nodeNormY(nd) * h
                        var radN = Math.min(w, h) * 0.24
                        var g = ctx.createRadialGradient(nx, ny, 4, nx, ny, radN)
                        g.addColorStop(0.0, rgbaCss(nd.color || "#38bdf8", isLight ? 0.11 : 0.14))
                        g.addColorStop(1.0, rgbaCss(nd.color || "#38bdf8", 0.0))
                        ctx.fillStyle = g
                        ctx.beginPath()
                        ctx.arc(nx, ny, radN, 0, Math.PI * 2)
                        ctx.fill()
                    }

                    // 2. Coordinate Axes (Energy x Mood vs Camelot Harmonic Wheel)
                    var gridStroke = isLight ? "rgba(15, 23, 42, 0.12)" : "rgba(148, 163, 184, 0.14)"
                    var labelFill = isLight ? "rgba(15, 23, 42, 0.42)" : "rgba(203, 213, 225, 0.36)"
                    ctx.strokeStyle = gridStroke
                    ctx.lineWidth = 1.0

                    if (galaxyRoot.layoutMode === 0) {
                        ctx.beginPath()
                        ctx.moveTo(w * 0.5, 16); ctx.lineTo(w * 0.5, h - 16)
                        ctx.moveTo(16, h * 0.5); ctx.lineTo(w - 16, h * 0.5)
                        ctx.stroke()

                        ctx.fillStyle = labelFill
                        ctx.font = "bold 10px 'Cascadia Mono'"
                        ctx.fillText("DEEP · INTENSE", 18, 22)
                        ctx.fillText("PEAK · EUPHORIC", w - 120, 22)
                        ctx.fillText("CHILL · WARM", 18, h - 12)
                        ctx.fillText("GROOVE · BRIGHT", w - 116, h - 12)
                    } else {
                        var cx = w * 0.5
                        var cy = h * 0.5
                        var rOuter = Math.min(w, h) * 0.355
                        var rInner = Math.min(w, h) * 0.225
                        ctx.beginPath()
                        ctx.arc(cx, cy, rOuter, 0, Math.PI * 2)
                        ctx.arc(cx, cy, rInner, 0, Math.PI * 2)
                        ctx.stroke()

                        ctx.fillStyle = labelFill
                        ctx.font = "bold 9px 'Cascadia Mono'"
                        for (var hr = 1; hr <= 12; ++hr) {
                            var ang = (hr - 1) * (Math.PI / 6.0) - Math.PI * 0.5
                            ctx.beginPath()
                            ctx.moveTo(cx + Math.cos(ang) * (rInner * 0.55), cy + Math.sin(ang) * (rInner * 0.55))
                            ctx.lineTo(cx + Math.cos(ang) * (rOuter + 14), cy + Math.sin(ang) * (rOuter + 14))
                            ctx.strokeStyle = gridStroke
                            ctx.stroke()

                            var lx = cx + Math.cos(ang) * (rOuter + 24) - 10
                            var ly = cy + Math.sin(ang) * (rOuter + 24) + 3
                            ctx.fillText(hr + "B", lx, ly)
                        }
                    }

                    // 3. Sonic Twins Beams for Focus Star
                    var fn = galaxyRoot.focusNode
                    if (fn && fn.twins) {
                        var fx = galaxyRoot.nodeNormX(fn) * w
                        var fy = galaxyRoot.nodeNormY(fn) * h
                        for (var ti = 0; ti < fn.twins.length; ++ti) {
                            var twinInfo = fn.twins[ti]
                            var tNode = galaxyRoot._nodeByTrackIndex[twinInfo.index]
                            if (!tNode) continue
                            var tx = galaxyRoot.nodeNormX(tNode) * w
                            var ty = galaxyRoot.nodeNormY(tNode) * h

                            var beamGrad = ctx.createLinearGradient(fx, fy, tx, ty)
                            beamGrad.addColorStop(0.0, rgbaCss(galaxyRoot.accentCol, 0.85))
                            beamGrad.addColorStop(1.0, rgbaCss(tNode.color || galaxyRoot.accentSec, 0.55))
                            ctx.strokeStyle = beamGrad
                            ctx.lineWidth = 1.6
                            ctx.setLineDash([5, 4])
                            ctx.beginPath()
                            ctx.moveTo(fx, fy)
                            ctx.lineTo(tx, ty)
                            ctx.stroke()
                            ctx.setLineDash([])

                            // Compatibility percentage pill midway on constellation line
                            var mx = (fx + tx) * 0.5
                            var my = (fy + ty) * 0.5
                            ctx.fillStyle = isLight ? "rgba(15, 23, 42, 0.78)" : "rgba(6, 11, 20, 0.82)"
                            ctx.fillRect(mx - 15, my - 8, 30, 15)
                            ctx.fillStyle = "#F8FAFC"
                            ctx.font = "bold 9px 'Cascadia Mono'"
                            ctx.fillText(twinInfo.matchPct + "%", mx - 11, my + 2.5)
                        }
                    }

                    // 4. Vibe Journey Comet Constellation Path
                    var jIdx = galaxyRoot.journeyIndices
                    if (jIdx && jIdx.length >= 2) {
                        ctx.beginPath()
                        for (var ji = 0; ji < jIdx.length; ++ji) {
                            var jNode = galaxyRoot._nodeByTrackIndex[jIdx[ji]]
                            if (!jNode) continue
                            var jx = galaxyRoot.nodeNormX(jNode) * w
                            var jy = galaxyRoot.nodeNormY(jNode) * h
                            if (ji === 0) ctx.moveTo(jx, jy)
                            else ctx.lineTo(jx, jy)
                        }
                        ctx.strokeStyle = rgbaCss(galaxyRoot.accentSec, 0.34)
                        ctx.lineWidth = 7.0
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.stroke()

                        ctx.strokeStyle = isLight ? "#0F172A" : "#F8FAFC"
                        ctx.lineWidth = 2.2
                        ctx.stroke()
                    }

                    // 5. Live Stroke Ribbon While Drawing
                    if (galaxyRoot.isStroking && galaxyRoot.strokePoints.length >= 2) {
                        ctx.beginPath()
                        ctx.moveTo(galaxyRoot.strokePoints[0].x, galaxyRoot.strokePoints[0].y)
                        for (var si = 1; si < galaxyRoot.strokePoints.length; ++si) {
                            ctx.lineTo(galaxyRoot.strokePoints[si].x, galaxyRoot.strokePoints[si].y)
                        }
                        ctx.strokeStyle = rgbaCss(galaxyRoot.accentCol, 0.75)
                        ctx.lineWidth = 2.5
                        ctx.stroke()
                    }
                }
            }

            // Freehand Stroke Gesture Layer (drag anywhere across starfield to lasso a Vibe Journey)
            MouseArea {
                anchors.fill: parent
                hoverEnabled: false
                preventStealing: true
                cursorShape: galaxyRoot.drawMode ? Qt.CrossCursor : Qt.ArrowCursor
                property real startX: 0
                property real startY: 0
                property bool dragActivated: false

                onPressed: (mouse) => {
                    startX = mouse.x
                    startY = mouse.y
                    dragActivated = galaxyRoot.drawMode
                    if (galaxyRoot.drawMode) {
                        galaxyRoot.isStroking = true
                        galaxyRoot.strokePoints = [{ x: mouse.x, y: mouse.y }]
                        galaxyRoot.appendToJourneyNear(mouse.x, mouse.y)
                    }
                }
                onPositionChanged: (mouse) => {
                    if (!pressed) return
                    if (!dragActivated && Math.hypot(mouse.x - startX, mouse.y - startY) > 10) {
                        dragActivated = true
                        galaxyRoot.isStroking = true
                        galaxyRoot.strokePoints = [{ x: startX, y: startY }]
                        galaxyRoot.appendToJourneyNear(startX, startY)
                    }
                    if (dragActivated) {
                        var pts = galaxyRoot.strokePoints.slice()
                        pts.push({ x: mouse.x, y: mouse.y })
                        if (pts.length > 90) pts.shift()
                        galaxyRoot.strokePoints = pts
                        galaxyRoot.appendToJourneyNear(mouse.x, mouse.y)
                        galaxyCanvas.requestPaint()
                    }
                }
                onReleased: {
                    galaxyRoot.isStroking = false
                    galaxyRoot.strokePoints = []
                    galaxyCanvas.requestPaint()
                }
                onClicked: (mouse) => {
                    if (!dragActivated) {
                        // Click near closest star within 34px to play/focus
                        var w = Math.max(1, starField.width)
                        var h = Math.max(1, starField.height)
                        var best = -1
                        var bestD = 34.0
                        for (var i = 0; i < galaxyRoot.starNodes.length; ++i) {
                            var nd = galaxyRoot.starNodes[i]
                            var d = Math.hypot(mouse.x - galaxyRoot.nodeNormX(nd) * w, mouse.y - galaxyRoot.nodeNormY(nd) * h)
                            if (d < bestD) { bestD = d; best = nd.index }
                        }
                        if (best >= 0) {
                            galaxyRoot.selectedStarIndex = best
                            if (galaxyRoot.musicLoader) galaxyRoot.musicLoader.playAt(best)
                        }
                    }
                }
            }

            // Interactive Star Nodes
            Repeater {
                model: galaxyRoot.starNodes
                delegate: Item {
                    id: starSlot
                    required property var modelData
                    readonly property bool isCur: modelData.index === galaxyRoot.currentTrackIndex
                    readonly property bool isHot: modelData.index === galaxyRoot.hoveredStarIndex || modelData.index === galaxyRoot.selectedStarIndex
                    readonly property int journeyPos: galaxyRoot.journeyPosOf(modelData.index)
                    readonly property int twinPct: galaxyRoot.isTwinOfFocus(modelData.index)
                    readonly property bool matchesFilter: galaxyRoot.nodeMatchesQuery(modelData)
                    readonly property color starColor: Qt.color(modelData.color || "#38bdf8")

                    x: galaxyRoot.nodeNormX(modelData) * starField.width - width * 0.5
                    y: galaxyRoot.nodeNormY(modelData) * starField.height - height * 0.5
                    width: isCur ? 42 : (isHot || twinPct > 0 || journeyPos >= 0 ? 28 : 20)
                    height: width
                    z: isCur ? 40 : (isHot ? 35 : (journeyPos >= 0 ? 25 : 10))
                    opacity: matchesFilter ? 1.0 : 0.16

                    Behavior on x { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 600; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }

                    // Bass-reactive outer radar ring on playing track
                    Rectangle {
                        anchors.centerIn: parent
                        visible: starSlot.isCur
                        width: 44 + (galaxyRoot.isPlaying ? galaxyRoot.bassEnergy * 24 : 4)
                        height: width
                        radius: width * 0.5
                        color: "transparent"
                        border.color: galaxyRoot.accentCol
                        border.width: 1.5
                        opacity: galaxyRoot.isPlaying ? (0.35 + 0.45 * galaxyRoot.bassEnergy) : 0.35
                    }

                    // Ambient Starlight Halo
                    Rectangle {
                        anchors.centerIn: parent
                        width: starSlot.isCur ? 38 : (starSlot.isHot || starSlot.journeyPos >= 0 ? 28 : (14 + modelData.energy * 10))
                        height: width
                        radius: width * 0.5
                        color: Qt.rgba(starSlot.starColor.r, starSlot.starColor.g, starSlot.starColor.b,
                                       starSlot.isHot || starSlot.twinPct > 0 ? 0.38 : 0.22)
                        border.color: starSlot.journeyPos >= 0 ? galaxyRoot.accentSec : (starSlot.twinPct > 0 ? galaxyRoot.accentCol : "transparent")
                        border.width: (starSlot.journeyPos >= 0 || starSlot.twinPct > 0) ? 1.5 : 0
                    }

                    // Active Track Album Orb OR Glowing Star Core
                    Rectangle {
                        anchors.centerIn: parent
                        width: starSlot.isCur ? 32 : (starSlot.isHot ? 14 : (9 + modelData.energy * 5))
                        height: width
                        radius: width * 0.5
                        color: starSlot.isCur ? "#0B101D" : starSlot.starColor
                        border.color: starSlot.isCur ? galaxyRoot.accentCol : "#CCFFFFFF"
                        border.width: starSlot.isCur ? 2.0 : 1.0
                        clip: true

                        CustomImage {
                            anchors.fill: parent
                            visible: starSlot.isCur
                            pixmap: (starSlot.isCur && galaxyRoot.musicLoader) ? galaxyRoot.musicLoader.albumArt : emptyGalaxyArtHolder.pixmap
                            radius: parent.radius
                        }

                        // Bright star core glint
                        Rectangle {
                            anchors.centerIn: parent
                            visible: !starSlot.isCur
                            width: Math.max(3, parent.width * 0.36)
                            height: width
                            radius: width * 0.5
                            color: "#FFFFFF"
                            opacity: 0.88
                        }
                    }

                    // Journey Sequence Badge (#1, #2, #3...)
                    Rectangle {
                        visible: starSlot.journeyPos >= 0
                        anchors.top: parent.top
                        anchors.right: parent.right
                        width: 16; height: 16; radius: 8
                        color: galaxyRoot.accentSec
                        border.color: "#FFFFFF"
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: starSlot.journeyPos + 1
                            color: "#FFFFFF"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    // Floating Track Label when Hovered / Playing / Search-Focused
                    Rectangle {
                        visible: starSlot.isCur || starSlot.isHot || (galaxyRoot.searchQuery.trim() !== "" && starSlot.matchesFilter)
                        anchors.top: parent.bottom
                        anchors.topMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(168, starNameTxt.implicitWidth + 12)
                        height: 18
                        radius: 6
                        color: galaxyRoot.isLight ? "#EEFFFFFF" : "#DD060912"
                        border.color: starSlot.isCur ? galaxyRoot.accentCol : galaxyRoot.pillBorder
                        border.width: 1
                        Text {
                            id: starNameTxt
                            anchors.centerIn: parent
                            width: parent.width - 8
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.title || ""
                            color: galaxyRoot.fgPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: starSlot.isCur || starSlot.isHot
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler {
                        onHoveredChanged: {
                            if (hovered) galaxyRoot.hoveredStarIndex = starSlot.modelData.index
                            else if (galaxyRoot.hoveredStarIndex === starSlot.modelData.index) galaxyRoot.hoveredStarIndex = -1
                        }
                    }
                }
            }

            // ================= 3. FLOATING STAR INSPECTOR & SONIC TWINS CARD =================
            Rectangle {
                visible: galaxyRoot.focusNode !== null && galaxyRoot.width >= 680
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 8
                width: 318
                height: inspectorCol.implicitHeight + 18
                radius: 14
                color: galaxyRoot.isLight ? "#EEFAF7F0" : "#CC070C17"
                border.color: galaxyRoot.pillBorder
                border.width: 1
                z: 60

                ColumnLayout {
                    id: inspectorCol
                    anchors.fill: parent
                    anchors.margins: 9
                    spacing: 7

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 9
                        CustomImage {
                            Layout.preferredWidth: 42
                            Layout.preferredHeight: 42
                            radius: 8
                            pixmap: (galaxyRoot.musicLoader && galaxyRoot.focusNode)
                                    ? galaxyRoot.musicLoader.getAlbumArt(galaxyRoot.focusNode.file) : emptyGalaxyArtHolder.pixmap
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                Layout.fillWidth: true
                                text: galaxyRoot.focusNode ? (galaxyRoot.focusNode.title || "") : ""
                                color: galaxyRoot.fgPrimary
                                font.family: "Segoe UI"
                                font.pixelSize: 12
                                font.bold: true
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: galaxyRoot.focusNode ? (galaxyRoot.focusNode.artist || "") : ""
                                color: galaxyRoot.fgSecondary
                                font.family: "Segoe UI"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: galaxyRoot.focusNode
                                      ? (galaxyRoot.focusNode.bpm + " BPM · " + galaxyRoot.focusNode.camelotKey
                                         + " · ENERGY " + Math.round(galaxyRoot.focusNode.energy * 100) + "%")
                                      : ""
                                color: galaxyRoot.accentCol
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Clickable 3 Sonic Twins Chips
                    Flow {
                        Layout.fillWidth: true
                        spacing: 4
                        visible: Boolean(galaxyRoot.focusNode && galaxyRoot.focusNode.twins && galaxyRoot.focusNode.twins.length > 0)
                        Repeater {
                            model: (galaxyRoot.focusNode && galaxyRoot.focusNode.twins) ? galaxyRoot.focusNode.twins : []
                            delegate: Rectangle {
                                required property var modelData
                                readonly property var twinObj: galaxyRoot._nodeByTrackIndex[modelData.index]
                                visible: twinObj !== undefined
                                height: 22
                                width: Math.min(148, twinTxt.implicitWidth + 14)
                                radius: 11
                                color: twinChipMa.containsMouse
                                       ? Qt.rgba(galaxyRoot.accentCol.r, galaxyRoot.accentCol.g, galaxyRoot.accentCol.b, 0.28)
                                       : (galaxyRoot.isLight ? "#140F172A" : "#18FFFFFF")
                                border.color: Qt.rgba(galaxyRoot.accentCol.r, galaxyRoot.accentCol.g, galaxyRoot.accentCol.b, 0.45)
                                border.width: 1
                                Text {
                                    id: twinTxt
                                    anchors.centerIn: parent
                                    width: parent.width - 10
                                    horizontalAlignment: Text.AlignHCenter
                                    text: twinObj ? (modelData.matchPct + "% " + twinObj.title) : ""
                                    color: galaxyRoot.fgPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                                MouseArea {
                                    id: twinChipMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var loader = galaxyRoot.musicLoader
                                        var targetIdx = modelData.index
                                        galaxyRoot.selectedStarIndex = targetIdx
                                        if (loader) loader.playAt(targetIdx)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ================= 4. FLOATING VIBE JOURNEY LAUNCH CAPSULE =================
            Rectangle {
                visible: galaxyRoot.journeyIndices.length >= 2
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 8
                height: 40
                width: journeyBarRow.implicitWidth + 16
                radius: 20
                color: galaxyRoot.isLight ? "#EEFAF7F0" : "#CC070C17"
                border.color: galaxyRoot.accentSec
                border.width: 1.2
                z: 60

                RowLayout {
                    id: journeyBarRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        text: "JOURNEY · " + galaxyRoot.journeyIndices.length + " TRACKS"
                        color: galaxyRoot.fgPrimary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                        font.bold: true
                    }

                    Rectangle {
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: playJTxt.implicitWidth + 20
                        radius: 14
                        color: galaxyRoot.accentSec
                        Text {
                            id: playJTxt
                            anchors.centerIn: parent
                            text: "PLAY JOURNEY"
                            color: "#FFFFFF"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: galaxyRoot.launchJourney()
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: clrJTxt.implicitWidth + 14
                        radius: 14
                        color: galaxyRoot.isLight ? "#180F172A" : "#18FFFFFF"
                        Text {
                            id: clrJTxt
                            anchors.centerIn: parent
                            text: "CLEAR"
                            color: galaxyRoot.fgSecondary
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: galaxyRoot.clearJourney()
                        }
                    }
                }
            }
        }
    }
}
