import QtQuick
import QtQuick.Layouts

Item {
    id: rootProgress
    implicitHeight: 32

    property var musicLoader
    property real progress: 0.0
    property int position: 0
    property int duration: 1
    property bool dragging: false
    property real hoverX: 0
    property bool isHovered: false
    property color accentColor: "#38bdf8"
    property bool isLight: false

    // Smooth fallback envelope when waveform data is still extracting
    readonly property var fallbackWave: [
        0.28, 0.42, 0.36, 0.58, 0.72, 0.52, 0.84, 0.66, 0.46, 0.78, 0.90, 0.62,
        0.48, 0.72, 0.85, 0.54, 0.38, 0.68, 0.92, 0.76, 0.58, 0.44, 0.80, 0.70,
        0.52, 0.86, 0.64, 0.40, 0.74, 0.88, 0.60, 0.46, 0.76, 0.94, 0.68, 0.50,
        0.72, 0.84, 0.56, 0.42, 0.66, 0.80, 0.58, 0.44, 0.74, 0.82, 0.52, 0.36
    ]
    readonly property var waveBars: (musicLoader && musicLoader.currentWaveform && musicLoader.currentWaveform.length > 0)
                                    ? musicLoader.currentWaveform
                                    : fallbackWave

    readonly property bool hasLoopA: musicLoader && musicLoader.loopStartMs !== undefined && musicLoader.loopStartMs >= 0 && duration > 0
    readonly property bool hasLoopAB: musicLoader && musicLoader.abLoopActive && duration > 0
    readonly property real fracA: hasLoopA ? Math.max(0.0, Math.min(1.0, musicLoader.loopStartMs / duration)) : -1.0
    readonly property real fracB: hasLoopAB ? Math.max(fracA, Math.min(1.0, musicLoader.loopEndMs / duration)) : -1.0
    readonly property real hoverFrac: Math.max(0.0, Math.min(1.0, width > 0 ? (hoverX / width) : 0.0))
    readonly property var cueColors: ["#38BDF8", "#F43F5E", "#A855F7", "#22C55E"]
    readonly property var hotCueList: (musicLoader && musicLoader.hotCues) ? musicLoader.hotCues : [-1, -1, -1, -1]
    readonly property var songSections: (musicLoader && musicLoader.songSections) ? musicLoader.songSections : []
    readonly property string hoverSection: (isHovered && musicLoader && duration > 0) ? musicLoader.getSectionLabelAtFrac(hoverFrac) : ""
    readonly property string hoverLyric: (isHovered && musicLoader && duration > 0) ? musicLoader.getLyricPreviewAtMs(Math.round(hoverFrac * duration)) : ""

    signal seekPositionChanged(real posMs)
    signal seekCommitted(real posMs)

    function formatClock(ms) {
        var total = Math.max(0, Math.floor((ms || 0) / 1000))
        var m = Math.floor(total / 60)
        var s = total % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    Connections {
        target: musicLoader
        function onPositionChanged() {
            if (!dragging && musicLoader.duration > 0) {
                position = musicLoader.position
                duration = musicLoader.duration
                progress = Math.max(0.0, Math.min(1.0, position / duration))
            }
        }
        function onPrecisePositionMsChanged() {
            if (!dragging && musicLoader.duration > 0) {
                position = musicLoader.precisePositionMs
                duration = musicLoader.duration
                progress = Math.max(0.0, Math.min(1.0, position / duration))
            }
        }
        function onDurationChanged() {
            if (musicLoader.duration > 0) {
                duration = musicLoader.duration
            }
        }
    }

    Component.onCompleted: {
        if (musicLoader && musicLoader.duration > 0) {
            duration = musicLoader.duration
            position = musicLoader.precisePositionMs > 0 ? musicLoader.precisePositionMs : musicLoader.position
            progress = Math.max(0.0, Math.min(1.0, position / duration))
        }
    }

    // Hover Timestamp + Section + Live Lyric Preview Tooltip Capsule
    Rectangle {
        visible: rootProgress.isHovered && rootProgress.duration > 0
        opacity: visible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 110 } }
        x: Math.max(4, Math.min(parent.width - width - 4, rootProgress.hoverX - width / 2))
        y: -26
        width: Math.min(Math.max(120, parent.width - 8), hoverTipRow.implicitWidth + 14)
        height: 22
        radius: 6
        color: "#EC0B111E"
        border.color: rootProgress.accentColor
        border.width: 1
        z: 18

        Row {
            id: hoverTipRow
            anchors.centerIn: parent
            spacing: 5
            Text {
                visible: rootProgress.hoverSection.length > 0
                text: rootProgress.hoverSection.toUpperCase()
                color: (rootProgress.hoverSection === "Điệp khúc" || rootProgress.hoverSection === "Cao trào")
                       ? "#FBBF24" : rootProgress.accentColor
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                id: hoverTimeText
                text: rootProgress.formatClock(rootProgress.hoverFrac * rootProgress.duration)
                color: "#F8FAFC"
                font.family: "Cascadia Mono"
                font.pixelSize: 10
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                visible: rootProgress.hoverLyric.length > 0
                width: Math.min(implicitWidth, Math.max(40, rootProgress.width - 140))
                text: "· " + rootProgress.hoverLyric
                color: "#CBD5E1"
                font.family: "Segoe UI"
                font.pixelSize: 10
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    function paintWaveBars(ctx, w, h, fillCol) {
        ctx.clearRect(0, 0, w, h)
        if (w < 8 || h < 6) return
        var bars = rootProgress.waveBars
        var n = Math.max(1, bars.length)
        var slotW = w / n
        var barW = Math.max(1.8, slotW * 0.64)
        var rad = barW * 0.5
        ctx.fillStyle = fillCol
        ctx.beginPath()
        for (var i = 0; i < n; ++i) {
            var val = Math.max(0.14, Math.min(1.0, Number(bars[i])))
            var bh = Math.max(3.0, h * val)
            var bx = i * slotW + (slotW - barW) * 0.5
            var by = (h - bh) * 0.5
            ctx.roundedRect(bx, by, barW, bh, rad, rad)
        }
        ctx.fill()
    }

    Item {
        id: waveField
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4

        property bool _paintedOnce: false
        property int _canvasW: 400
        property int _canvasH: 22

        Timer {
            id: waveResizeTimer
            interval: 65
            repeat: false
            onTriggered: waveField.commitSizeAndRepaint()
        }
        function commitSizeAndRepaint() {
            var tw = Math.max(8, Math.round(waveField.width))
            var th = Math.max(6, Math.round(waveField.height))
            if (waveField.width < 8 || waveField.height < 6) return
            _canvasW = tw
            _canvasH = th
            _paintedOnce = true
            unplayedWaveCanvas.requestPaint()
            hoverWaveCanvas.requestPaint()
            playedWaveCanvas.requestPaint()
        }
        function scheduleWaveResizeRepaint() {
            if (waveField.width < 8 || waveField.height < 6) return
            if (!_paintedOnce) commitSizeAndRepaint()
            else waveResizeTimer.restart()
        }
        onWidthChanged: scheduleWaveResizeRepaint()
        onHeightChanged: scheduleWaveResizeRepaint()

        Connections {
            target: rootProgress
            function onWaveBarsChanged() { waveField.commitSizeAndRepaint() }
            function onAccentColorChanged() { playedWaveCanvas.requestPaint() }
            function onIsLightChanged() { waveField.commitSizeAndRepaint() }
        }

        // A-B Loop Highlight Span Tint
        Rectangle {
            visible: rootProgress.hasLoopAB
            x: rootProgress.fracA * waveField.width
            width: Math.max(2, (rootProgress.fracB - rootProgress.fracA) * waveField.width)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            radius: 4
            color: Qt.rgba(rootProgress.accentColor.r, rootProgress.accentColor.g, rootProgress.accentColor.b, 0.14)
            z: 0
        }

        // Pure GPU-scaled container: keeps all 3 Canvas backing textures constant during 1px drag-resize
        Item {
            id: waveScaleBox
            x: 0
            y: 0
            width: waveField._canvasW
            height: waveField._canvasH
            transform: Scale {
                xScale: waveField.width / Math.max(1, waveField._canvasW)
                yScale: waveField.height / Math.max(1, waveField._canvasH)
            }

            // LAYER 1: Cached Unplayed Waveform Canvas
            Canvas {
                id: unplayedWaveCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative
                Component.onCompleted: waveField.scheduleWaveResizeRepaint()
                onPaint: rootProgress.paintWaveBars(getContext("2d"), width, height, rootProgress.isLight ? "#360F172A" : "#2AFFFFFF")
            }

            // LAYER 1B: Clipped Hover Scrub Preview Highlight
            Item {
                id: hoverWaveClip
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: (rootProgress.isHovered && !rootProgress.dragging)
                       ? Math.max(0, Math.min(waveScaleBox.width, rootProgress.hoverFrac * waveScaleBox.width))
                       : 0
                visible: width > 0
                clip: true
                z: 1

                Canvas {
                    id: hoverWaveCanvas
                    width: waveScaleBox.width
                    height: waveScaleBox.height
                    renderStrategy: Canvas.Cooperative
                    onVisibleChanged: if (visible) requestPaint()
                    onPaint: rootProgress.paintWaveBars(getContext("2d"), width, height, rootProgress.isLight ? "#540F172A" : "#34FFFFFF")
                }
            }

            // LAYER 2: Sub-Pixel GPU-Clipped Played Accent Waveform
            Item {
                id: playedClipContainer
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(0, Math.min(waveScaleBox.width, rootProgress.progress * waveScaleBox.width))
                clip: true
                z: 2

                Canvas {
                    id: playedWaveCanvas
                    width: waveScaleBox.width
                    height: waveScaleBox.height
                    renderStrategy: Canvas.Cooperative
                    onPaint: rootProgress.paintWaveBars(getContext("2d"), width, height, rootProgress.accentColor.toString())
                }
            }
        }

        // A-B Loop Pin A & B Markers
        Rectangle {
            visible: rootProgress.hasLoopA
            x: Math.max(0, Math.min(waveField.width - 2, rootProgress.fracA * waveField.width - 1))
            width: 2
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: "#FBBF24"
            z: 4
            Rectangle {
                width: 12; height: 11; radius: 3
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                anchors.bottomMargin: -2
                color: "#FBBF24"
                Text {
                    anchors.centerIn: parent
                    text: "A"
                    color: "#090D16"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 8
                    font.bold: true
                }
            }
        }

        Rectangle {
            visible: rootProgress.hasLoopAB
            x: Math.max(0, Math.min(waveField.width - 2, rootProgress.fracB * waveField.width - 1))
            width: 2
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: "#F59E0B"
            z: 4
            Rectangle {
                width: 12; height: 11; radius: 3
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                anchors.bottomMargin: -2
                color: "#F59E0B"
                Text {
                    anchors.centerIn: parent
                    text: "B"
                    color: "#090D16"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 8
                    font.bold: true
                }
            }
        }

        // Smart Song Map Energy & Section Strip (Intro / Verse / Chorus Highlight)
        Item {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 3
            z: 3
            visible: rootProgress.songSections.length > 0

            Repeater {
                model: rootProgress.songSections
                delegate: Rectangle {
                    required property var modelData
                    readonly property real f0: Math.max(0.0, Math.min(1.0, Number(modelData.startFrac || 0)))
                    readonly property real f1: Math.max(f0, Math.min(1.0, Number(modelData.endFrac || 1)))
                    readonly property bool isChorus: (modelData.kind === "chorus")
                    x: f0 * parent.width
                    width: Math.max(2, (f1 - f0) * parent.width - 1.5)
                    height: isChorus ? 3.5 : 2.0
                    anchors.bottom: parent.bottom
                    radius: 1.5
                    color: isChorus
                           ? "#FBBF24"
                           : (modelData.kind === "verse"
                              ? Qt.rgba(rootProgress.accentColor.r, rootProgress.accentColor.g, rootProgress.accentColor.b, 0.42)
                              : (rootProgress.isLight ? "#400F172A" : "#3594A3B8"))
                }
            }
        }

        // 4 Persistent Colored DJ Hot Cue Pins (1..4)
        Repeater {
            model: 4
            delegate: Item {
                required property int index
                readonly property real cueMs: (rootProgress.hotCueList && index < rootProgress.hotCueList.length)
                                              ? Number(rootProgress.hotCueList[index]) : -1
                readonly property bool isSet: cueMs >= 0 && rootProgress.duration > 0
                readonly property color cueCol: rootProgress.cueColors[index]
                visible: isSet
                x: Math.max(0, Math.min(waveField.width - 2, (cueMs / Math.max(1, rootProgress.duration)) * waveField.width - 1))
                width: 2
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                z: 4

                Rectangle {
                    anchors.fill: parent
                    color: cueCol
                }
                Rectangle {
                    width: 11; height: 11; radius: 3
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: -4
                    color: cueCol
                    Text {
                        anchors.centerIn: parent
                        text: String(index + 1)
                        color: "#060911"
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                }
            }
        }

        // Hover Ghost Scrub Hairline
        Rectangle {
            visible: rootProgress.isHovered && !rootProgress.dragging
            x: Math.max(0, Math.min(waveField.width - 1, rootProgress.hoverX))
            width: 1
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: rootProgress.isLight ? "#700F172A" : "#85FFFFFF"
            z: 5
        }

        // Crisp Glowing Playhead Needle
        Rectangle {
            id: playheadNeedle
            width: (rootProgress.isHovered || rootProgress.dragging) ? 3.5 : 2.5
            height: parent.height + (rootProgress.isHovered || rootProgress.dragging ? 4 : 1)
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(waveField.width - width, rootProgress.progress * waveField.width - width / 2))
            color: rootProgress.isLight ? "#0F172A" : "#FFFFFF"
            z: 6
            Behavior on width { NumberAnimation { duration: 100 } }
            Behavior on height { NumberAnimation { duration: 100 } }
        }
    }

    MouseArea {
        anchors.fill: parent
        anchors.topMargin: -6
        anchors.bottomMargin: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        onEntered: rootProgress.isHovered = true
        onExited: rootProgress.isHovered = false

        onPressed: (mouse) => {
            rootProgress.dragging = true
            rootProgress.hoverX = mouse.x
            var ratio = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, width)))
            rootProgress.progress = ratio
            if (rootProgress.duration > 0) {
                var targetMs = ratio * rootProgress.duration
                rootProgress.position = targetMs
                rootProgress.seekPositionChanged(targetMs)
            }
        }

        onPositionChanged: (mouse) => {
            rootProgress.hoverX = mouse.x
            if (rootProgress.dragging) {
                var ratio = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, width)))
                rootProgress.progress = ratio
                if (rootProgress.duration > 0) {
                    var targetMs = ratio * rootProgress.duration
                    rootProgress.position = targetMs
                    rootProgress.seekPositionChanged(targetMs)
                }
            }
        }

        onReleased: (mouse) => {
            var ratio = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, width)))
            rootProgress.progress = ratio
            if (musicLoader && musicLoader.duration > 0) {
                var targetPos = Math.floor(ratio * musicLoader.duration)
                musicLoader.setPosition(targetPos)
                rootProgress.seekCommitted(targetPos)
            }
            rootProgress.dragging = false
        }

        onCanceled: rootProgress.dragging = false
    }
}
