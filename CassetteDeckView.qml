import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import CustomImage 1.0

Item {
    id: cassRoot

    property var musicLoader
    property var currentTheme
    property color albumColor: "#38bdf8"
    property real vinylRotation: 0.0
    property bool playing: false
    property real positionMs: 0
    property real durationMs: 1
    property bool openReelMode: false // false = C-90 Smoked Window Cassette | true = 10.5" Open-Reel Studio Deck
    readonly property bool _windowActive: !Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized)
    signal requestOpenReelMode(bool openReel)

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color brightAccent: Qt.lighter(accentCol, 1.38)
    readonly property var dsp: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine : null
    readonly property int tapeMode: dsp ? dsp.tapeMode : 0
    readonly property bool dolbyB: dsp ? dsp.tapeDolbyB : false
    readonly property bool foleyEnabled: dsp ? dsp.tapeFoleyEnabled : true
    readonly property real tapeWear: dsp ? dsp.tapeWear : 0.50
    readonly property string wearLabel: tapeWear < 0.32 ? "MINT" : (tapeWear > 0.72 ? "WORN" : "WARM")
    readonly property real bassEnergy: dsp ? dsp.bassEnergy : 0.0
    readonly property real vuLeft: dsp ? dsp.vuLeft : 0.0
    readonly property real vuRight: dsp ? dsp.vuRight : 0.0
    readonly property bool isPeakHot: dsp ? (dsp.isClipping || Math.max(dsp.vuLeft, dsp.vuRight) >= 0.90) : false
    readonly property real progressFrac: durationMs > 1000 ? Math.max(0.0, Math.min(1.0, positionMs / durationMs)) : 0.24
    readonly property string trackTitle: (musicLoader && musicLoader.currentTitle) ? musicLoader.currentTitle : "AURALIS TAPE"
    readonly property string trackArtist: (musicLoader && musicLoader.currentArtist) ? musicLoader.currentArtist : "TYPE IV METAL"

    // Interactive Cassette / Studio Tape Machine State
    property bool sideB: false
    property bool ips15Mode: true
    property int shuttleDir: 0 // -1 = << REW | 0 = Normal | +1 = FF >>
    property real memoryMarkMs: -1
    property real leftReelAngle: 0.0
    property real rightReelAngle: 0.0
    property real flipAngleY: 0.0
    property real loadSlideY: 0.0

    readonly property color shellAccentCol: (cassRoot.tapeMode === 1) ? "#EA580C"
                                          : (cassRoot.tapeMode === 3 ? "#F59E0B" : cassRoot.accentCol)
    readonly property color accentOnText: ((0.299 * accentCol.r + 0.587 * accentCol.g + 0.114 * accentCol.b) > 0.54) ? "#060911" : "#FFFFFF"
    readonly property color shellAccentOnText: ((0.299 * shellAccentCol.r + 0.587 * shellAccentCol.g + 0.114 * shellAccentCol.b) > 0.54) ? "#060911" : "#FFFFFF"
    readonly property color tapeOxideCol: (cassRoot.tapeMode === 1) ? "#4C2415"
                                        : (cassRoot.tapeMode === 3 ? "#1B1E28" : "#28170F")
    readonly property string tapeSpecText: {
        if (cassRoot.openReelMode) return cassRoot.ips15Mode ? "STUDER • 15 IPS NAB" : "STUDER • 7.5 IPS IEC"
        if (cassRoot.tapeMode === 1) return "TYPE I • FERRIC 120µs"
        if (cassRoot.tapeMode === 2) return "TYPE II • CrO₂ 70µs"
        if (cassRoot.tapeMode === 3) return "TYPE IV • METAL MA-R"
        return "DIRECT TAPE MONITOR"
    }
    readonly property string tapeCounterStr: {
        var c = Math.floor((positionMs || 0) / 360)
        var s = ("0000" + (c % 10000))
        return s.slice(s.length - 4)
    }

    function syncTapeIpsToDsp() {
        if (!cassRoot.dsp) return
        cassRoot.dsp.tapeIpsMode = cassRoot.openReelMode ? (cassRoot.ips15Mode ? 2 : 1) : 0
    }

    onOpenReelModeChanged: syncTapeIpsToDsp()
    onIps15ModeChanged: syncTapeIpsToDsp()
    onShuttleDirChanged: {
        if (cassRoot.dsp) cassRoot.dsp.setTapeShuttleDir(cassRoot.shuttleDir)
    }
    Component.onCompleted: syncTapeIpsToDsp()
    Component.onDestruction: {
        if (cassRoot.dsp) cassRoot.dsp.setTapeShuttleDir(0)
    }

    function playFoley(kind) {
        if (cassRoot.dsp) cassRoot.dsp.playTapeMechanicalSound(kind)
    }

    function triggerTransportToggle() {
        if (!cassRoot.musicLoader) return
        var willPlay = !cassRoot.playing
        cassRoot.playFoley(willPlay ? 0 : 1)
        cassRoot.musicLoader.playPauseToggle()
    }

    function jumpRelativeMs(deltaMs) {
        if (!cassRoot.musicLoader || cassRoot.durationMs <= 100) return
        var basePos = (cassRoot.musicLoader.position !== undefined) ? cassRoot.musicLoader.position : cassRoot.positionMs
        var nextPos = Math.max(0, Math.min(cassRoot.durationMs - 250, basePos + deltaMs))
        cassRoot.musicLoader.setPosition(nextPos)
    }

    function performSideFlip(changeTrack) {
        cassRoot.playFoley(2)
        if (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) {
            cassRoot.sideB = !cassRoot.sideB
            return
        }
        flipAnim.changeTrackOnFlip = Boolean(changeTrack)
        flipAnim.restart()
    }

    SequentialAnimation {
        id: flipAnim
        property bool changeTrackOnFlip: true
        NumberAnimation {
            target: cassRoot
            property: "flipAngleY"
            from: 0; to: 90
            duration: 125
            easing.type: Easing.InQuad
        }
        ScriptAction {
            script: {
                cassRoot.sideB = !cassRoot.sideB
                if (flipAnim.changeTrackOnFlip && cassRoot.musicLoader) {
                    if (cassRoot.sideB) cassRoot.musicLoader.nextMusic()
                    else cassRoot.musicLoader.previousMusic()
                }
            }
        }
        NumberAnimation {
            target: cassRoot
            property: "flipAngleY"
            from: 90; to: 0
            duration: 135
            easing.type: Easing.OutCubic
        }
    }

    SequentialAnimation {
        id: loadSlideAnim
        NumberAnimation { target: cassRoot; property: "loadSlideY"; from: -14; to: 0; duration: 200; easing.type: Easing.OutBack }
    }

    // True omega ~ 1/r Dual-Spool Rotational Integrator + High-Speed Shuttle Drive
    FrameAnimation {
        running: cassRoot.visible && (cassRoot.playing || cassRoot.shuttleDir !== 0)
                 && cassRoot._windowActive
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0.001, frameTime))
            var speedMult = (cassRoot.shuttleDir !== 0)
                ? (cassRoot.shuttleDir * 6.5)
                : (cassRoot.openReelMode ? (cassRoot.ips15Mode ? 1.25 : 0.72) : 1.0)
            var leftRadius = 0.98 - 0.38 * cassRoot.progressFrac
            var rightRadius = 0.60 + 0.38 * cassRoot.progressFrac
            var baseDegPerSec = 42.0 * speedMult
            cassRoot.leftReelAngle = (cassRoot.leftReelAngle - (baseDegPerSec / Math.max(0.45, leftRadius)) * dt) % 360.0
            cassRoot.rightReelAngle = (cassRoot.rightReelAngle - (baseDegPerSec / Math.max(0.45, rightRadius)) * dt) % 360.0
        }
    }

    // Continuous Shuttle Seek Timer when holding << REW or FF >>
    Timer {
        id: shuttleSeekTimer
        interval: 60
        repeat: true
        running: cassRoot.visible && cassRoot.shuttleDir !== 0
        onTriggered: {
            cassRoot.jumpRelativeMs(cassRoot.shuttleDir * 950)
        }
    }

    Connections {
        target: cassRoot.musicLoader ? cassRoot.musicLoader : null
        function onCurrentSongChanged() {
            cassRoot.memoryMarkMs = -1
            if (cassRoot.visible && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && !flipAnim.running) {
                loadSlideAnim.restart()
            }
        }
    }

    CustomImage {
        id: emptyCassetteArt
        visible: false
        width: 0
        height: 0
    }

    // Fixed 468x332 Chassis scaled purely on GPU so horizontal/vertical window resize triggers 0 CPU layout work
    Item {
        id: deckChassis
        anchors.centerIn: parent
        width: 468
        height: 332
        scale: (cassRoot.visible && cassRoot.width > 10)
               ? Math.max(0.25, Math.min((cassRoot.width * 0.94) / 468.0, (cassRoot.height * 0.92) / 332.0, 1.18))
               : 1.0
        transformOrigin: Item.Center

        // Soft cast drop shadow
        Rectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 10
            width: 454
            height: 320
            radius: 22
            color: cassRoot.isLight ? "#2A0F172A" : "#78020409"
        }

        // Outer Machined Anodized Deck / Cassette Chassis
        Rectangle {
            id: shellRect
            anchors.fill: parent
            radius: 20
            color: cassRoot.isLight ? "#EFECE4" : "#101624"
            border.color: cassRoot.isLight ? "#380F172A" : "#34FFFFFF"
            border.width: 1

            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: cassRoot.isLight ? "#F6F3EC" : "#1A2236" }
                GradientStop { position: 1.0; color: cassRoot.isLight ? "#DDD7C9" : "#090E19" }
            }

            // Corner Precision Machine Screws
            Repeater {
                model: [
                    { sx: 11, sy: 11 },
                    { sx: 447, sy: 11 },
                    { sx: 11, sy: 311 },
                    { sx: 447, sy: 311 }
                ]
                Rectangle {
                    required property var modelData
                    x: modelData.sx
                    y: modelData.sy
                    width: 10; height: 10; radius: 5
                    z: 2
                    color: cassRoot.isLight ? "#CBD5E1" : "#1E293B"
                    border.color: cassRoot.isLight ? "#64748B" : "#475569"
                    border.width: 1
                    Rectangle {
                        anchors.centerIn: parent
                        width: 6; height: 1; rotation: 35
                        color: cassRoot.isLight ? "#475569" : "#94A3B8"
                    }
                }
            }

            // 1. TOP PRECISION HEADER STRIP (y: 10, h: 24)
            Item {
                id: deckHeaderBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 26
                anchors.rightMargin: 26
                anchors.topMargin: 10
                height: 24
                z: 10

                // Left: Spec / IPS Badge (Clickable in Open-Reel to swap 15 <-> 7.5 IPS)
                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    height: 18
                    width: specTxt.implicitWidth + 10
                    radius: 5
                    color: specMa.containsMouse ? (cassRoot.isLight ? "#200F172A" : "#22FFFFFF") : "transparent"
                    Text {
                        id: specTxt
                        anchors.centerIn: parent
                        text: cassRoot.tapeSpecText
                        color: cassRoot.openReelMode ? cassRoot.accentCol : (cassRoot.isLight ? "#334155" : "#94A3B8")
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                    MouseArea {
                        id: specMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: cassRoot.openReelMode ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (cassRoot.openReelMode) {
                                cassRoot.ips15Mode = !cassRoot.ips15Mode
                                cassRoot.playFoley(0)
                            }
                        }
                    }
                }

                // Centered 1-Click Tape Machine Switcher Pill (C-90 <-> 10.5" Open-Reel)
                Rectangle {
                    anchors.centerIn: parent
                    width: reelSwitchRow.implicitWidth + 8
                    height: 22
                    radius: 11
                    color: cassRoot.isLight ? "#DCD6C8" : "#070B14"
                    border.color: cassRoot.isLight ? "#360F172A" : "#2EFFFFFF"
                    border.width: 1

                    Row {
                        id: reelSwitchRow
                        anchors.centerIn: parent
                        spacing: 3

                        Rectangle {
                            width: c90Txt.implicitWidth + 12
                            height: 16
                            radius: 8
                            color: !cassRoot.openReelMode ? cassRoot.accentCol : "transparent"
                            Text {
                                id: c90Txt
                                anchors.centerIn: parent
                                text: "C-90"
                                color: !cassRoot.openReelMode ? cassRoot.accentOnText : (cassRoot.isLight ? "#334155" : "#94A3B8")
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { cassRoot.requestOpenReelMode(false); cassRoot.playFoley(0) }
                            }
                        }

                        Rectangle {
                            width: reelTxt.implicitWidth + 12
                            height: 16
                            radius: 8
                            color: cassRoot.openReelMode ? cassRoot.accentCol : "transparent"
                            Text {
                                id: reelTxt
                                anchors.centerIn: parent
                                text: "10.5\" REEL"
                                color: cassRoot.openReelMode ? cassRoot.accentOnText : (cassRoot.isLight ? "#334155" : "#94A3B8")
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { cassRoot.requestOpenReelMode(true); cassRoot.playFoley(0) }
                            }
                        }
                    }
                }

                // Right Interactive Memory Counter (0000) + RTZ Return-To-Zero Pill
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4

                    Rectangle {
                        height: 18
                        width: rtzTxt.implicitWidth + 8
                        radius: 4
                        color: rtzMa.containsMouse ? cassRoot.accentCol : (cassRoot.isLight ? "#CBD5E1" : "#182235")
                        border.color: cassRoot.memoryMarkMs >= 0 ? cassRoot.accentCol : (cassRoot.isLight ? "#94A3B8" : "#334155")
                        border.width: 1
                        Text {
                            id: rtzTxt
                            anchors.centerIn: parent
                            text: "RTZ"
                            color: rtzMa.containsMouse ? cassRoot.accentOnText : (cassRoot.isLight ? "#0F172A" : "#CBD5E1")
                            font.family: "Cascadia Mono"
                            font.pixelSize: 8
                            font.bold: true
                        }
                        MouseArea {
                            id: rtzMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!cassRoot.musicLoader) return
                                var targetMs = (cassRoot.memoryMarkMs >= 0) ? cassRoot.memoryMarkMs : 0
                                cassRoot.musicLoader.setPosition(targetMs)
                                cassRoot.playFoley(0)
                            }
                        }
                    }

                    Rectangle {
                        height: 18
                        width: cntRow.implicitWidth + 10
                        radius: 5
                        color: cassRoot.isLight ? "#1E293B" : "#05080F"
                        border.color: cassRoot.memoryMarkMs >= 0 ? "#F59E0B" : cassRoot.accentCol
                        border.width: 1
                        Row {
                            id: cntRow
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                visible: cassRoot.memoryMarkMs >= 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: 4; height: 4; radius: 2
                                color: "#F59E0B"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: cassRoot.tapeCounterStr
                                color: cassRoot.memoryMarkMs >= 0 ? "#FCD34D" : cassRoot.accentCol
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                cassRoot.memoryMarkMs = (cassRoot.memoryMarkMs >= 0) ? -1 : cassRoot.positionMs
                                cassRoot.playFoley(1)
                            }
                        }
                    }
                }
            }

            // 2. ANALOG TAPE FORMULATION + DOLBY B + FOLEY STRIP (y: 38, h: 22)
            RowLayout {
                id: tapeFormulationBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: deckHeaderBar.bottom
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.topMargin: 4
                height: 22
                spacing: 4
                z: 10

                Repeater {
                    model: [
                        { id: 0, label: "DIRECT", dot: "#94A3B8" },
                        { id: 1, label: "TYPE I", dot: "#EA580C" },
                        { id: 2, label: "CrO₂ II", dot: "#38BDF8" },
                        { id: 3, label: "METAL IV", dot: "#F59E0B" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: cassRoot.tapeMode === modelData.id
                        Layout.fillWidth: true
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 20
                        radius: 6
                        color: active
                               ? Qt.rgba(cassRoot.shellAccentCol.r, cassRoot.shellAccentCol.g, cassRoot.shellAccentCol.b, cassRoot.isLight ? 0.22 : 0.28)
                               : (formMa.containsMouse ? (cassRoot.isLight ? "#200F172A" : "#1CFFFFFF") : (cassRoot.isLight ? "#100F172A" : "#0EFFFFFF"))
                        border.color: active ? modelData.dot : (cassRoot.isLight ? "#280F172A" : "#22FFFFFF")
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 3
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 5; height: 5; radius: 2.5
                                color: modelData.dot
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                color: active ? (cassRoot.isLight ? "#0F172A" : "#FFFFFF") : (cassRoot.isLight ? "#475569" : "#CBD5E1")
                                font.family: "Cascadia Mono"
                                font.pixelSize: 8
                                font.bold: active
                            }
                        }

                        MouseArea {
                            id: formMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (cassRoot.dsp) {
                                    cassRoot.dsp.tapeMode = modelData.id
                                    cassRoot.syncTapeIpsToDsp()
                                    cassRoot.playFoley(0)
                                }
                            }
                        }
                    }
                }

                // Dolby B NR Toggle Pill
                Rectangle {
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 20
                    radius: 6
                    color: cassRoot.dolbyB
                           ? Qt.rgba(cassRoot.accentCol.r, cassRoot.accentCol.g, cassRoot.accentCol.b, 0.26)
                           : (dolbyMa.containsMouse ? (cassRoot.isLight ? "#200F172A" : "#1CFFFFFF") : (cassRoot.isLight ? "#100F172A" : "#0EFFFFFF"))
                    border.color: cassRoot.dolbyB ? cassRoot.accentCol : (cassRoot.isLight ? "#280F172A" : "#22FFFFFF")
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: cassRoot.dolbyB ? "DOLBY B" : "NR OFF"
                        color: cassRoot.dolbyB ? (cassRoot.isLight ? "#0F172A" : "#FFFFFF") : (cassRoot.isLight ? "#475569" : "#94A3B8")
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                    MouseArea {
                        id: dolbyMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (cassRoot.dsp) {
                                cassRoot.dsp.tapeDolbyB = !cassRoot.dsp.tapeDolbyB
                                cassRoot.playFoley(1)
                            }
                        }
                    }
                }

                // Tape Calibration Pill: MINT (0.15) -> WARM (0.50) -> WORN (0.90)
                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 20
                    radius: 6
                    color: (cassRoot.tapeWear > 0.72)
                           ? Qt.rgba(0.92, 0.35, 0.05, cassRoot.isLight ? 0.22 : 0.28)
                           : (wearMa.containsMouse ? (cassRoot.isLight ? "#200F172A" : "#1CFFFFFF") : (cassRoot.isLight ? "#100F172A" : "#0EFFFFFF"))
                    border.color: (cassRoot.tapeWear > 0.72) ? "#EA580C"
                                : ((cassRoot.tapeWear >= 0.32) ? cassRoot.accentCol : (cassRoot.isLight ? "#280F172A" : "#22FFFFFF"))
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: cassRoot.wearLabel
                        color: (cassRoot.tapeWear > 0.72) ? (cassRoot.isLight ? "#9A3412" : "#FDBA74")
                             : (cassRoot.isLight ? "#0F172A" : "#E2E8F0")
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: true
                    }
                    MouseArea {
                        id: wearMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (cassRoot.dsp) {
                                var nextWear = (cassRoot.tapeWear < 0.32) ? 0.50 : ((cassRoot.tapeWear > 0.72) ? 0.15 : 0.90)
                                cassRoot.dsp.tapeWear = nextWear
                                cassRoot.playFoley(0)
                            }
                        }
                    }
                }

                // Mechanical Foley Audio Mute Pill
                Rectangle {
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 20
                    radius: 6
                    color: cassRoot.foleyEnabled
                           ? (cassRoot.isLight ? "#140F172A" : "#14FFFFFF")
                           : "transparent"
                    border.color: cassRoot.foleyEnabled ? (cassRoot.isLight ? "#320F172A" : "#2CFFFFFF") : (cassRoot.isLight ? "#180F172A" : "#18FFFFFF")
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: "SFX"
                        color: cassRoot.foleyEnabled ? (cassRoot.isLight ? "#0F172A" : "#E2E8F0") : "#64748B"
                        font.family: "Cascadia Mono"
                        font.pixelSize: 8
                        font.bold: cassRoot.foleyEnabled
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (cassRoot.dsp) cassRoot.dsp.tapeFoleyEnabled = !cassRoot.dsp.tapeFoleyEnabled
                        }
                    }
                }
            }

            // =========================================================================
            // MODE A & B: LAZY STAGE LOADER (Only active machine mounted in scene)
            // =========================================================================
            Loader {
                id: compactCassetteStageLoader
                active: !cassRoot.openReelMode
                visible: active
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: tapeFormulationBar.bottom
                anchors.bottom: parent.bottom
                anchors.margins: 14
                anchors.topMargin: 6
                z: 2
                sourceComponent: compactCassetteStageComponent
            }

            Loader {
                id: openReelStageLoader
                active: cassRoot.openReelMode
                visible: active
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: tapeFormulationBar.bottom
                anchors.bottom: parent.bottom
                anchors.margins: 12
                anchors.topMargin: 6
                z: 2
                sourceComponent: openReelStageComponent
            }

            Component {
                id: compactCassetteStageComponent
                Item {
                    id: compactCassetteStage
                    anchors.fill: parent

                // Inner Articulated Cassette Shell (3D Flip Y + Slide Load Animation)
                Rotation {
                    id: cassFlipRot
                    origin.x: cassShellBody.width * 0.5
                    origin.y: cassShellBody.height * 0.5
                    axis { x: 0; y: 1; z: 0 }
                    angle: cassRoot.flipAngleY
                }
                Translate {
                    id: cassSlideTr
                    y: cassRoot.loadSlideY
                }
                Rectangle {
                    id: cassShellBody
                    anchors.fill: parent
                    radius: 14
                    color: (cassRoot.tapeMode === 3)
                           ? (cassRoot.isLight ? "#D8DEE6" : "#141923")
                           : ((cassRoot.tapeMode === 1)
                              ? (cassRoot.isLight ? "#EDE1CF" : "#140E0C")
                              : (cassRoot.isLight ? "#E2DDD1" : "#080C16"))
                    border.color: (cassRoot.tapeMode === 3)
                                  ? "#94A3B8"
                                  : (cassRoot.isLight ? "#280F172A" : "#22FFFFFF")
                    border.width: (cassRoot.tapeMode === 3) ? 2 : 1
                    transform: (cassRoot.flipAngleY !== 0 || cassRoot.loadSlideY !== 0) ? [cassFlipRot, cassSlideTr] : []

                    // Metal Chassis Side Skeleton Rails (Visible on Type IV Metal MA-R)
                    Rectangle {
                        visible: cassRoot.tapeMode === 3
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 4
                        width: 6
                        radius: 3
                        color: "#CBD5E1"
                        opacity: 0.72
                    }
                    Rectangle {
                        visible: cassRoot.tapeMode === 3
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 4
                        width: 6
                        radius: 3
                        color: "#CBD5E1"
                        opacity: 0.72
                    }

                    // Printed Upper Label Strip (Accent Bar + Album Art + Title/Artist + SIDE A/B)
                    Rectangle {
                        id: cassLabelStrip
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        height: 54
                        radius: 9
                        color: (cassRoot.tapeMode === 1)
                               ? "#FAF3E6"
                               : ((cassRoot.tapeMode === 3) ? "#101622" : (cassRoot.isLight ? "#FAF8F3" : "#151D31"))
                        border.color: (cassRoot.tapeMode === 3) ? "#64748B" : (cassRoot.isLight ? "#2A0F172A" : "#28FFFFFF")
                        border.width: 1

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            height: 4
                            radius: 2
                            color: cassRoot.shellAccentCol
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.topMargin: 7
                            anchors.bottomMargin: 5
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                radius: 7
                                color: "#0B0F19"
                                border.color: "#30FFFFFF"
                                border.width: 1
                                CustomImage {
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    radius: 6
                                    pixmap: cassRoot.musicLoader ? cassRoot.musicLoader.albumArt : emptyCassetteArt.pixmap
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1
                                Text {
                                    Layout.fillWidth: true
                                    text: cassRoot.trackTitle
                                    color: (cassRoot.tapeMode === 1 || cassRoot.isLight && cassRoot.tapeMode !== 3) ? "#0F172A" : "#F8FAFC"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.bold: true
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: cassRoot.trackArtist
                                    color: (cassRoot.tapeMode === 1 || cassRoot.isLight && cassRoot.tapeMode !== 3) ? "#475569" : "#94A3B8"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }

                            // Clickable SIDE A <-> SIDE B Badge
                            Rectangle {
                                Layout.preferredWidth: 52
                                Layout.preferredHeight: 22
                                radius: 6
                                color: sideMa.containsMouse ? cassRoot.shellAccentCol : ((cassRoot.tapeMode === 1 || cassRoot.isLight && cassRoot.tapeMode !== 3) ? "#E2D7C5" : "#0A101D")
                                border.color: cassRoot.sideB ? cassRoot.shellAccentCol : "#475569"
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: cassRoot.sideB ? "SIDE B" : "SIDE A"
                                    color: sideMa.containsMouse ? cassRoot.shellAccentOnText : ((cassRoot.tapeMode === 1 || cassRoot.isLight && cassRoot.tapeMode !== 3) ? "#0F172A" : cassRoot.shellAccentCol)
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 9
                                    font.bold: true
                                }
                                MouseArea {
                                    id: sideMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: cassRoot.performSideFlip(true)
                                }
                            }
                        }
                    }

                    // Smoked-Acrylic Center Window Showing Physically Accurate Dual Spools
                    Rectangle {
                        id: smokedWindow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: cassLabelStrip.bottom
                        anchors.bottom: headBridge.top
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.topMargin: 8
                        anchors.bottomMargin: 8
                        radius: 12
                        color: cassRoot.isLight ? "#CC1B2434" : "#E6060A13"
                        border.color: cassRoot.isLight ? "#440F172A" : "#38FFFFFF"
                        border.width: 1
                        clip: true

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: cassRoot.triggerTransportToggle()
                        }

                        // Oxide tape track silhouette across window floor
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 10
                            height: 3
                            color: cassRoot.tapeOxideCol
                            opacity: 0.78
                        }

                        // Left Supply Tape Pack (Shrinks & accelerates omega ~ 1/r as track progresses)
                        Item {
                            id: cLeftSpool
                            x: 36
                            anchors.verticalCenter: parent.verticalCenter
                            width: 96
                            height: 96

                            Rectangle {
                                anchors.centerIn: parent
                                width: 92 * (0.98 - 0.38 * cassRoot.progressFrac)
                                height: width
                                radius: width / 2
                                color: cassRoot.tapeOxideCol
                                border.color: "#4478513A"
                                border.width: 1
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width * 0.72
                                    height: width
                                    radius: width / 2
                                    color: "transparent"
                                    border.color: cassRoot.tapeMode === 3 ? "#2294A3B8" : "#28A16207"
                                    border.width: 1
                                }
                            }

                            Item {
                                anchors.centerIn: parent
                                width: 42; height: 42
                                rotation: cassRoot.leftReelAngle
                                Rectangle {
                                    anchors.fill: parent; radius: 21
                                    color: "#E2E8F0"; border.color: "#334155"; border.width: 1
                                }
                                Repeater {
                                    model: 3
                                    Rectangle {
                                        required property int index
                                        anchors.centerIn: parent
                                        width: 3.5; height: 30; radius: 1
                                        color: "#0F172A"; rotation: index * 60
                                    }
                                }
                                Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: "#090D16" }
                            }
                        }

                        // Center Ruler (100 | 50 | 0)
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            z: 4
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 16
                                Text { text: "100"; color: "#CBD5E1"; font.family: "Cascadia Mono"; font.pixelSize: 8; opacity: 0.72 }
                                Text { text: "50"; color: "#CBD5E1"; font.family: "Cascadia Mono"; font.pixelSize: 8; opacity: 0.72 }
                                Text { text: "0"; color: "#CBD5E1"; font.family: "Cascadia Mono"; font.pixelSize: 8; opacity: 0.72 }
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: 14
                                Repeater {
                                    model: 5
                                    Rectangle {
                                        required property int index
                                        width: 1
                                        height: (index % 2 === 0) ? 9 : 5
                                        color: (index === 2) ? cassRoot.shellAccentCol : "#94A3B8"
                                        opacity: 0.70
                                    }
                                }
                            }
                        }

                        // Right Take-Up Tape Pack (Grows & decelerates omega ~ 1/r as track progresses)
                        Item {
                            id: cRightSpool
                            anchors.right: parent.right
                            anchors.rightMargin: 36
                            anchors.verticalCenter: parent.verticalCenter
                            width: 96
                            height: 96

                            Rectangle {
                                anchors.centerIn: parent
                                width: 92 * (0.60 + 0.38 * cassRoot.progressFrac)
                                height: width
                                radius: width / 2
                                color: cassRoot.tapeOxideCol
                                border.color: "#4478513A"
                                border.width: 1
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width * 0.72
                                    height: width
                                    radius: width / 2
                                    color: "transparent"
                                    border.color: cassRoot.tapeMode === 3 ? "#2294A3B8" : "#28A16207"
                                    border.width: 1
                                }
                            }

                            Item {
                                anchors.centerIn: parent
                                width: 42; height: 42
                                rotation: cassRoot.rightReelAngle
                                Rectangle {
                                    anchors.fill: parent; radius: 21
                                    color: "#E2E8F0"; border.color: "#334155"; border.width: 1
                                }
                                Repeater {
                                    model: 3
                                    Rectangle {
                                        required property int index
                                        anchors.centerIn: parent
                                        width: 3.5; height: 30; radius: 1
                                        color: "#0F172A"; rotation: index * 60
                                    }
                                }
                                Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: "#090D16" }
                            }
                        }

                        // Axis-Aligned Smoked-Acrylic Glass Highlight Strip (Zero CPU rotation overhead)
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 3
                            height: 16
                            radius: 7
                            color: "#12FFFFFF"
                            z: 5
                        }
                    }

                    // Bottom Magnetic Head Bridge + Tactile Piano-Key Transport Deck (height: 54)
                    Rectangle {
                        id: headBridge
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.bottomMargin: 8
                        height: 54
                        radius: 10
                        color: cassRoot.isLight ? "#CFC9BA" : "#111829"
                        border.color: cassRoot.isLight ? "#360F172A" : "#26FFFFFF"
                        border.width: 1

                        // Top Magnetic Tape Ribbon & Stainless Guide Rollers
                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 28
                            anchors.rightMargin: 28
                            anchors.topMargin: 4
                            height: 14

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: leftGuideRoller.horizontalCenter
                                anchors.right: rightGuideRoller.horizontalCenter
                                height: 3
                                color: cassRoot.tapeOxideCol
                                border.color: "#7C4A2D"
                                border.width: 1
                            }
                            Rectangle {
                                id: leftGuideRoller
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12; height: 12; radius: 6
                                rotation: cassRoot.leftReelAngle * 1.4
                                color: "#CBD5E1"; border.color: "#334155"; border.width: 1
                                Rectangle { anchors.centerIn: parent; width: 3; height: 7; color: "#475569" }
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 132; height: 13; radius: 4
                                color: "#070B14"
                                border.color: cassRoot.playing ? cassRoot.shellAccentCol : "#334155"
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: (cassRoot.shuttleDir < 0) ? "<< REWIND 6.5x"
                                        : ((cassRoot.shuttleDir > 0) ? "FAST FWD 6.5x >>"
                                           : (cassRoot.playing ? "CAPSTAN LOCK • 4.76cm/s" : "STANDBY • READY"))
                                    color: (cassRoot.shuttleDir !== 0 || cassRoot.playing) ? cassRoot.shellAccentCol : "#94A3B8"
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: 7
                                    font.bold: true
                                }
                            }
                            Rectangle {
                                id: rightGuideRoller
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 12; height: 12; radius: 6
                                rotation: cassRoot.rightReelAngle * 1.4
                                color: "#CBD5E1"; border.color: "#334155"; border.width: 1
                                Rectangle { anchors.centerIn: parent; width: 3; height: 7; color: "#475569" }
                            }
                        }

                        // Machined Tactile Piano-Key Row: << REW | PLAY/PAUSE | FF >> | EJECT / FLIP
                        RowLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            anchors.bottomMargin: 5
                            height: 28
                            spacing: 6

                            // Key 1: << REW (Hold to Shuttle / Tap -5s)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 74
                                Layout.preferredHeight: 26
                                radius: 5
                                color: (cassRoot.shuttleDir < 0 || rewMa.pressed) ? cassRoot.shellAccentCol
                                     : (rewMa.containsMouse ? (cassRoot.isLight ? "#E2E8F0" : "#222E46") : (cassRoot.isLight ? "#DFD9CA" : "#161F33"))
                                border.color: (cassRoot.shuttleDir < 0) ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#64748B" : "#334155")
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: "<< REW"
                                    color: (cassRoot.shuttleDir < 0 || rewMa.pressed) ? cassRoot.shellAccentOnText : (cassRoot.isLight ? "#0F172A" : "#E2E8F0")
                                    font.family: "Cascadia Mono"; font.pixelSize: 8; font.bold: true
                                }
                                Timer {
                                    id: rewHoldDelay
                                    interval: 170; repeat: false
                                    onTriggered: { cassRoot.shuttleDir = -1; cassRoot.playFoley(3) }
                                }
                                MouseArea {
                                    id: rewMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onPressed: rewHoldDelay.restart()
                                    onReleased: {
                                        var wasHold = (cassRoot.shuttleDir === -1)
                                        rewHoldDelay.stop()
                                        cassRoot.shuttleDir = 0
                                        if (!wasHold) {
                                            cassRoot.jumpRelativeMs(-5000)
                                            cassRoot.playFoley(1)
                                        }
                                    }
                                    onCanceled: { rewHoldDelay.stop(); cassRoot.shuttleDir = 0 }
                                }
                            }

                            // Key 2: PLAY / PAUSE (Main Locked Key)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 132
                                Layout.preferredHeight: 26
                                radius: 5
                                color: cassRoot.playing ? cassRoot.shellAccentCol
                                     : (playKeyMa.containsMouse ? (cassRoot.isLight ? "#E2E8F0" : "#25334E") : (cassRoot.isLight ? "#EAE5D8" : "#1B263B"))
                                border.color: cassRoot.playing ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#475569" : "#475569")
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: cassRoot.playing ? "❚❚ PAUSE" : "▶ PLAY"
                                    color: cassRoot.playing ? cassRoot.shellAccentOnText : (cassRoot.isLight ? "#0F172A" : "#FFFFFF")
                                    font.family: "Cascadia Mono"; font.pixelSize: 9; font.bold: true
                                }
                                MouseArea {
                                    id: playKeyMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: cassRoot.triggerTransportToggle()
                                }
                            }

                            // Key 3: FF >> (Hold to Shuttle / Tap +5s)
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 74
                                Layout.preferredHeight: 26
                                radius: 5
                                color: (cassRoot.shuttleDir > 0 || ffMa.pressed) ? cassRoot.shellAccentCol
                                     : (ffMa.containsMouse ? (cassRoot.isLight ? "#E2E8F0" : "#222E46") : (cassRoot.isLight ? "#DFD9CA" : "#161F33"))
                                border.color: (cassRoot.shuttleDir > 0) ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#64748B" : "#334155")
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: "FF >>"
                                    color: (cassRoot.shuttleDir > 0 || ffMa.pressed) ? cassRoot.shellAccentOnText : (cassRoot.isLight ? "#0F172A" : "#E2E8F0")
                                    font.family: "Cascadia Mono"; font.pixelSize: 8; font.bold: true
                                }
                                Timer {
                                    id: ffHoldDelay
                                    interval: 170; repeat: false
                                    onTriggered: { cassRoot.shuttleDir = 1; cassRoot.playFoley(3) }
                                }
                                MouseArea {
                                    id: ffMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onPressed: ffHoldDelay.restart()
                                    onReleased: {
                                        var wasHold = (cassRoot.shuttleDir === 1)
                                        ffHoldDelay.stop()
                                        cassRoot.shuttleDir = 0
                                        if (!wasHold) {
                                            cassRoot.jumpRelativeMs(5000)
                                            cassRoot.playFoley(1)
                                        }
                                    }
                                    onCanceled: { ffHoldDelay.stop(); cassRoot.shuttleDir = 0 }
                                }
                            }

                            // Key 4: EJECT / FLIP
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 74
                                Layout.preferredHeight: 26
                                radius: 5
                                color: ejMa.containsMouse ? (cassRoot.isLight ? "#E2E8F0" : "#243049") : (cassRoot.isLight ? "#DFD9CA" : "#161F33")
                                border.color: cassRoot.isLight ? "#64748B" : "#334155"
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: "▲ FLIP"
                                    color: cassRoot.isLight ? "#0F172A" : "#E2E8F0"
                                    font.family: "Cascadia Mono"; font.pixelSize: 8; font.bold: true
                                }
                                MouseArea {
                                    id: ejMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: cassRoot.performSideFlip(true)
                                }
                            }
                        }
                    }
                }
                }
            }

            // =========================================================================
            // MODE B: 10.5" STUDER / REVOX OPEN-REEL + STEREO DUAL L/R VU METERS
            // =========================================================================
            Component {
                id: openReelStageComponent
                Item {
                    id: openReelStage
                    anchors.fill: parent

                // Brushed Studio Transport Deck Faceplate
                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: cassRoot.isLight ? "#E0DBD0" : "#090E18"
                    border.color: cassRoot.isLight ? "#2E0F172A" : "#24FFFFFF"
                    border.width: 1

                    // Physical 1/4" Oxide Tape Threading Path (Reels -> Rollers -> 3-Head Block)
                    Rectangle {
                        x: 56; y: 128
                        width: 68; height: 2
                        rotation: 26
                        transformOrigin: Item.Left
                        color: cassRoot.tapeOxideCol
                        opacity: 0.92
                    }
                    Rectangle {
                        x: 386; y: 128
                        width: 68; height: 2
                        rotation: 154
                        transformOrigin: Item.Left
                        color: cassRoot.tapeOxideCol
                        opacity: 0.92
                    }
                    Rectangle {
                        x: 112; y: 156
                        width: 218; height: 3
                        color: cassRoot.tapeOxideCol
                        border.color: "#7C4A2D"
                        border.width: 1
                    }

                    // LEFT 10.5" 3-SLOT BRUSHED ALUMINUM NAB REEL
                    Item {
                        id: leftNabReel
                        x: 30
                        y: 4
                        width: 138
                        height: 138

                        Rectangle {
                            anchors.centerIn: parent
                            width: 130 * (0.96 - 0.34 * cassRoot.progressFrac)
                            height: width
                            radius: width / 2
                            color: cassRoot.tapeOxideCol
                            border.color: "#4492400E"
                            border.width: 1
                        }

                        Item {
                            anchors.fill: parent
                            rotation: cassRoot.leftReelAngle * 0.52

                            Rectangle {
                                anchors.fill: parent
                                radius: 69
                                opacity: 0.92
                                color: cassRoot.isLight ? "#DCE3EC" : "#B8C4D4"
                                border.color: "#334155"
                                border.width: 1
                            }

                            Repeater {
                                model: 3
                                Item {
                                    required property int index
                                    anchors.centerIn: parent
                                    width: 138; height: 138
                                    rotation: index * 120
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 13
                                        width: 34; height: 28; radius: 10
                                        color: "#1B100A"
                                        border.color: "#475569"; border.width: 1
                                    }
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 50
                                        width: 5; height: 5; radius: 2.5
                                        color: "#0F172A"
                                    }
                                }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 40; height: 40; radius: 20
                                color: "#1E293B"
                                border.color: cassRoot.shellAccentCol
                                border.width: 2
                                Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: "#E2E8F0" }
                            }
                        }
                    }

                    // RIGHT 10.5" 3-SLOT BRUSHED ALUMINUM NAB REEL
                    Item {
                        id: rightNabReel
                        anchors.right: parent.right
                        anchors.rightMargin: 30
                        y: 4
                        width: 138
                        height: 138

                        Rectangle {
                            anchors.centerIn: parent
                            width: 130 * (0.62 + 0.34 * cassRoot.progressFrac)
                            height: width
                            radius: width / 2
                            color: cassRoot.tapeOxideCol
                            border.color: "#4492400E"
                            border.width: 1
                        }

                        Item {
                            anchors.fill: parent
                            rotation: cassRoot.rightReelAngle * 0.52

                            Rectangle {
                                anchors.fill: parent
                                radius: 69
                                opacity: 0.92
                                color: cassRoot.isLight ? "#DCE3EC" : "#B8C4D4"
                                border.color: "#334155"
                                border.width: 1
                            }

                            Repeater {
                                model: 3
                                Item {
                                    required property int index
                                    anchors.centerIn: parent
                                    width: 138; height: 138
                                    rotation: index * 120
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 13
                                        width: 34; height: 28; radius: 10
                                        color: "#1B100A"
                                        border.color: "#475569"; border.width: 1
                                    }
                                    Rectangle {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: 50
                                        width: 5; height: 5; radius: 2.5
                                        color: "#0F172A"
                                    }
                                }
                            }

                            Rectangle {
                                anchors.centerIn: parent
                                width: 40; height: 40; radius: 20
                                color: "#1E293B"
                                border.color: cassRoot.shellAccentCol
                                border.width: 2
                                Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: "#E2E8F0" }
                            }
                        }
                    }

                    // Left & Right Spring Compliance Rollers
                    Rectangle {
                        x: 106
                        y: 144 + (cassRoot.playing ? cassRoot.bassEnergy * 2.5 : 0)
                        width: 16; height: 16; radius: 8
                        rotation: cassRoot.leftReelAngle * 1.1
                        color: "#CBD5E1"; border.color: "#334155"; border.width: 2
                        Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: "#0F172A" }
                    }
                    Rectangle {
                        x: 322
                        y: 144 + (cassRoot.playing ? cassRoot.bassEnergy * 2.5 : 0)
                        width: 16; height: 16; radius: 8
                        rotation: cassRoot.rightReelAngle * 1.1
                        color: "#CBD5E1"; border.color: "#334155"; border.width: 2
                        Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: "#0F172A" }
                    }

                    // Center Studio 3-Head Magnetic Assembly (ERASE • SYNC • REPRO)
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 138
                        width: 136
                        height: 26
                        radius: 6
                        color: "#111827"
                        border.color: (cassRoot.playing || cassRoot.shuttleDir !== 0) ? cassRoot.shellAccentCol : "#475569"
                        border.width: 1

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6
                            Repeater {
                                model: ["ERASE", "SYNC", "REPRO"]
                                Rectangle {
                                    required property string modelData
                                    Layout.preferredWidth: 36
                                    Layout.preferredHeight: 17
                                    radius: 3
                                    color: modelData === "REPRO" && cassRoot.playing
                                           ? Qt.rgba(cassRoot.shellAccentCol.r, cassRoot.shellAccentCol.g, cassRoot.shellAccentCol.b, 0.25)
                                           : "#0B0F19"
                                    border.color: modelData === "REPRO" && cassRoot.playing ? cassRoot.shellAccentCol : "#334155"
                                    border.width: 1
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: modelData === "REPRO" && cassRoot.playing ? cassRoot.brightAccent : "#94A3B8"
                                        font.family: "Cascadia Mono"; font.pixelSize: 7; font.bold: true
                                    }
                                }
                            }
                        }
                    }

                    // Bottom Studio Console Strip: Title + Transport Keys + Stereo Dual L/R VU Meters
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        height: 70
                        radius: 10
                        color: cassRoot.isLight ? "#FAF8F3" : "#111827"
                        border.color: cassRoot.isLight ? "#2A0F172A" : "#24FFFFFF"
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            // Left: Track Info + Tactile Studio Keys
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 5

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Rectangle {
                                        Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 6; color: "#0B0F19"
                                        CustomImage {
                                            anchors.fill: parent; radius: 6
                                            pixmap: cassRoot.musicLoader ? cassRoot.musicLoader.albumArt : emptyCassetteArt.pixmap
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        Text {
                                            Layout.fillWidth: true
                                            text: cassRoot.trackTitle
                                            color: cassRoot.isLight ? "#0F172A" : "#F8FAFC"
                                            font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true; elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: cassRoot.trackArtist
                                            color: cassRoot.isLight ? "#475569" : "#94A3B8"
                                            font.family: "Segoe UI"; font.pixelSize: 9; elide: Text.ElideRight
                                        }
                                    }
                                }

                                // Compact Studer Transport Keys (<< | PLAY | >> | 15 IPS)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 20; radius: 4
                                        color: (cassRoot.shuttleDir < 0 || orRewMa.pressed) ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#E2E8F0" : "#1E293B")
                                        border.color: cassRoot.isLight ? "#94A3B8" : "#334155"; border.width: 1
                                        Text { anchors.centerIn: parent; text: "<< REW"; color: (cassRoot.shuttleDir < 0 || orRewMa.pressed) ? cassRoot.shellAccentOnText : (cassRoot.isLight ? "#0F172A" : "#E2E8F0"); font.family: "Cascadia Mono"; font.pixelSize: 7; font.bold: true }
                                        Timer { id: orRewHold; interval: 170; repeat: false; onTriggered: { cassRoot.shuttleDir = -1; cassRoot.playFoley(3) } }
                                        MouseArea {
                                            id: orRewMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onPressed: orRewHold.restart()
                                            onReleased: { var w = (cassRoot.shuttleDir === -1); orRewHold.stop(); cassRoot.shuttleDir = 0; if (!w) { cassRoot.jumpRelativeMs(-5000); cassRoot.playFoley(1) } }
                                            onCanceled: { orRewHold.stop(); cassRoot.shuttleDir = 0 }
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 20; radius: 4
                                        color: cassRoot.playing ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#E2E8F0" : "#1E293B")
                                        border.color: cassRoot.playing ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#94A3B8" : "#475569"); border.width: 1
                                        Text { anchors.centerIn: parent; text: cassRoot.playing ? "❚❚ STOP" : "▶ ROLL"; color: cassRoot.playing ? cassRoot.shellAccentOnText : (cassRoot.isLight ? "#0F172A" : "#FFFFFF"); font.family: "Cascadia Mono"; font.pixelSize: 7; font.bold: true }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cassRoot.triggerTransportToggle() }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 20; radius: 4
                                        color: (cassRoot.shuttleDir > 0 || orFfMa.pressed) ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#E2E8F0" : "#1E293B")
                                        border.color: cassRoot.isLight ? "#94A3B8" : "#334155"; border.width: 1
                                        Text { anchors.centerIn: parent; text: "FF >>"; color: (cassRoot.shuttleDir > 0 || orFfMa.pressed) ? cassRoot.shellAccentOnText : (cassRoot.isLight ? "#0F172A" : "#E2E8F0"); font.family: "Cascadia Mono"; font.pixelSize: 7; font.bold: true }
                                        Timer { id: orFfHold; interval: 170; repeat: false; onTriggered: { cassRoot.shuttleDir = 1; cassRoot.playFoley(3) } }
                                        MouseArea {
                                            id: orFfMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                            onPressed: orFfHold.restart()
                                            onReleased: { var w = (cassRoot.shuttleDir === 1); orFfHold.stop(); cassRoot.shuttleDir = 0; if (!w) { cassRoot.jumpRelativeMs(5000); cassRoot.playFoley(1) } }
                                            onCanceled: { orFfHold.stop(); cassRoot.shuttleDir = 0 }
                                        }
                                    }

                                    Rectangle {
                                        Layout.preferredWidth: 44; Layout.preferredHeight: 20; radius: 4
                                        color: cassRoot.ips15Mode ? Qt.rgba(cassRoot.shellAccentCol.r, cassRoot.shellAccentCol.g, cassRoot.shellAccentCol.b, 0.25) : (cassRoot.isLight ? "#E2E8F0" : "#1E293B")
                                        border.color: cassRoot.ips15Mode ? cassRoot.shellAccentCol : (cassRoot.isLight ? "#94A3B8" : "#334155"); border.width: 1
                                        Text { anchors.centerIn: parent; text: cassRoot.ips15Mode ? "15 IPS" : "7.5 IPS"; color: cassRoot.isLight ? "#0F172A" : "#F8FAFC"; font.family: "Cascadia Mono"; font.pixelSize: 7; font.bold: true }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { cassRoot.ips15Mode = !cassRoot.ips15Mode; cassRoot.playFoley(0) } }
                                    }
                                }
                            }

                            // Right: STEREO DUAL-CHANNEL ANALOG VU METERS (L / R + PEAK +3dB LED)
                            Rectangle {
                                Layout.preferredWidth: 162
                                Layout.fillHeight: true
                                radius: 7
                                color: "#140E06"
                                border.color: "#55F59E0B"
                                border.width: 1

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    spacing: 2

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text { text: "STEREO VU"; color: "#FBBF24"; font.family: "Cascadia Mono"; font.pixelSize: 7; font.bold: true; Layout.fillWidth: true }
                                        Rectangle {
                                            Layout.preferredWidth: 6; Layout.preferredHeight: 6; radius: 3
                                            color: (cassRoot.playing && cassRoot.isPeakHot) ? "#EF4444" : "#450A0A"
                                            border.color: "#7F1D1D"; border.width: 1
                                        }
                                        Text { text: "PEAK"; color: (cassRoot.playing && cassRoot.isPeakHot) ? "#FCA5A5" : "#78716C"; font.family: "Cascadia Mono"; font.pixelSize: 6; font.bold: true }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 4

                                        Repeater {
                                            model: ["L", "R"]
                                            delegate: Rectangle {
                                                required property string modelData
                                                readonly property real chVal: (modelData === "L") ? cassRoot.vuLeft : cassRoot.vuRight
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                radius: 4
                                                color: "#2D1C08"
                                                border.color: "#55D97706"
                                                border.width: 1

                                                Text {
                                                    anchors.top: parent.top
                                                    anchors.left: parent.left
                                                    anchors.margins: 3
                                                    text: modelData
                                                    color: "#FCD34D"
                                                    font.family: "Cascadia Mono"
                                                    font.pixelSize: 7
                                                    font.bold: true
                                                }

                                                Text {
                                                    anchors.top: parent.top
                                                    anchors.right: parent.right
                                                    anchors.margins: 3
                                                    text: "+3"
                                                    color: "#F87171"
                                                    font.family: "Cascadia Mono"
                                                    font.pixelSize: 6
                                                }

                                                Rectangle {
                                                    width: 2
                                                    height: 23
                                                    radius: 1
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    anchors.bottom: parent.bottom
                                                    anchors.bottomMargin: 2
                                                    color: "#FEF3C7"
                                                    transformOrigin: Item.Bottom
                                                    readonly property real needleVal: cassRoot.playing
                                                        ? Math.max(0.05, Math.min(1.0, parent.chVal * 0.88))
                                                        : 0.0
                                                    rotation: -34 + needleVal * 64
                                                    Behavior on rotation { NumberAnimation { duration: 70; easing.type: Easing.OutQuad } }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
