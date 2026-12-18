import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects
import QtQuick.Shapes
import CustomImage 1.0

Item {
    id: deckRoot

    property var musicLoader
    property var currentTheme
    property color albumColor: "#38bdf8"
    property string heroMode: "vinyl" // "vinyl" | "cover"
    property bool isCompact: false
    property real vinylRotation: 0.0
    readonly property bool _windowActive: !Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized)
    property real armElevation: 1.0
    property real armProgress: 0.0
    property real armParkBlend: 1.0
    property bool isDraggingVinyl: false
    property bool isDraggingTonearm: false
    property bool isManualCueUp: false

    signal requestToggleHeroMode()
    signal requestToggleCue()
    signal requestTogglePark()
    signal cueDragStarted()
    signal cueDragMoved(real progress)
    signal cueDragEnded(real progress)
    signal scratchStarted()
    signal scratchMoved(real deltaDeg, real dtSec, real nextRotation)
    signal scratchEnded(real totalDeltaDeg)

    readonly property bool isLight: Boolean(currentTheme && currentTheme.isLight)
    readonly property color accentCol: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color accentSecCol: currentTheme ? currentTheme.accentSecondary : "#a855f7"
    readonly property real bassEnergy: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.bassEnergy : 0.0
    readonly property real trebleEnergy: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.trebleEnergy : 0.0
    readonly property bool isPlaying: musicLoader ? musicLoader.playing : false
    readonly property bool isWaitingForNeedle: musicLoader ? musicLoader.waitingForNeedle : false
    readonly property bool isDeckActive: musicLoader ? musicLoader.deckActive : isPlaying
    readonly property bool stylusCamActive: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.stylusCamActive : false
    readonly property int cartridgeType: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.cartridgeType : 0
    readonly property bool rpm45Mode: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.rpm45Mode : false
    readonly property real currentRpm: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.currentRpm : (isPlaying ? (rpm45Mode ? 45.0 : 33.33) : 0.0)
    readonly property real pitchRate: musicLoader ? musicLoader.playbackRate : 1.0
    readonly property real pitchPercent: (pitchRate - 1.0) * 100.0
    readonly property real tubeWarmth: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.tubeWarmth : 0.0
    readonly property real rmsEnergy: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.rmsEnergy : 0.0
    readonly property real motorSpeedRatio: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.motorSpeedRatio : (isPlaying ? 1.0 : 0.0)
    readonly property int motorMode: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.motorMode : 0
    property int vinylVariant: 0 // 0=180G Black, 1=Album Tint, 2=Amber Smoke, 3=Frost Clear
    readonly property var vinylVariantNames: ["180G", "TINT", "AMBER", "FROST"]
    property int slipmatType: 0  // 0=Felt, 1=Cork, 2=Crimson Suede
    readonly property var slipmatNames: ["FELT", "CORK", "SUEDE"]
    property bool dustCoverClosed: false
    property bool coverFlipped: false
    property real flipAngle: coverFlipped ? 180.0 : 0.0
    Behavior on flipAngle { NumberAnimation { duration: 540; easing.type: Easing.InOutCubic } }
    property real sleeveSwapShift: 0.0
    property real opticalStrobePhase: 0.0
    property real touchdownBouncePx: 0.0
    property real touchdownRippleProgress: 0.0
    property bool touchdownRippleActive: false
    property real _prevArmElevForTouchdown: armElevation
    property real cartSwapLiftPx: 0.0
    property bool isHeadshellHovered: false

    readonly property var cartridgeShortNames: ["AUTO", "WARM", "WIDE", "CLUB"]
    readonly property var cartridgeAccents: ["#38BDF8", "#F87171", "#FBBF24", "#38BDF8"]
    readonly property var cartridgeLightAccents: ["#0369A1", "#DC2626", "#B45309", "#0284C7"]

    function cartridgeTintCol() {
        var idx = Math.max(0, Math.min(3, cartridgeType))
        if (idx === 0) {
            return Qt.lighter(deckRoot.albumColor, 1.18)
        }
        return cartridgeAccents[idx]
    }

    function cartridgeBadgeCol() {
        if (!deckRoot.isLight) return cartridgeTintCol()
        var idx = Math.max(0, Math.min(3, cartridgeType))
        if (idx === 0) return "#C2410C"
        return cartridgeLightAccents[idx]
    }

    onCartridgeTypeChanged: {
        cartSwapAnim.restart()
        if (armElevation < 0.12 && isDeckActive && armParkBlend < 0.25) {
            touchdownRippleAnim.restart()
        }
    }

    SequentialAnimation {
        id: cartSwapAnim
        NumberAnimation { target: deckRoot; property: "cartSwapLiftPx"; to: -4.5; duration: 75; easing.type: Easing.OutQuad }
        NumberAnimation { target: deckRoot; property: "cartSwapLiftPx"; to: 0.9; duration: 110; easing.type: Easing.InOutSine }
        NumberAnimation { target: deckRoot; property: "cartSwapLiftPx"; to: 0.0; duration: 150; easing.type: Easing.OutCubic }
    }

    onArmElevationChanged: {
        if (_prevArmElevForTouchdown >= 0.08 && armElevation < 0.08 && (isPlaying || isWaitingForNeedle) && armParkBlend < 0.15) {
            touchdownBounceAnim.restart()
            touchdownRippleAnim.restart()
        }
        _prevArmElevForTouchdown = armElevation
    }

    SequentialAnimation {
        id: touchdownBounceAnim
        NumberAnimation { target: deckRoot; property: "touchdownBouncePx"; to: 2.6; duration: 75; easing.type: Easing.OutQuad }
        NumberAnimation { target: deckRoot; property: "touchdownBouncePx"; to: -1.1; duration: 105; easing.type: Easing.InOutSine }
        NumberAnimation { target: deckRoot; property: "touchdownBouncePx"; to: 0.55; duration: 120; easing.type: Easing.InOutSine }
        NumberAnimation { target: deckRoot; property: "touchdownBouncePx"; to: 0.0; duration: 160; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: touchdownRippleAnim
        PropertyAction { target: deckRoot; property: "touchdownRippleActive"; value: true }
        PropertyAction { target: deckRoot; property: "touchdownRippleProgress"; value: 0.0 }
        NumberAnimation { target: deckRoot; property: "touchdownRippleProgress"; to: 1.0; duration: 720; easing.type: Easing.OutCubic }
        PropertyAction { target: deckRoot; property: "touchdownRippleActive"; value: false }
    }

    Connections {
        target: deckRoot.musicLoader
        function onCurrentSongChanged() {
            sleeveSwapAnim.restart()
        }
    }

    SequentialAnimation {
        id: sleeveSwapAnim
        NumberAnimation { target: deckRoot; property: "sleeveSwapShift"; from: 0; to: -18; duration: 150; easing.type: Easing.InQuad }
        NumberAnimation { target: deckRoot; property: "sleeveSwapShift"; from: -18; to: 0; duration: 340; easing.type: Easing.OutBack }
    }

    FrameAnimation {
        running: deckRoot.visible && deckRoot.heroMode === "vinyl" && (deckRoot.isPlaying || deckRoot.currentRpm > 0.25)
                 && deckRoot._windowActive
        onTriggered: {
            // Apparent optical strobe drift under quartz flash: stationary at 0% Quartz lock,
            // creeps forward (+) when pitched fast or backward (-) when pitched slow or coasting
            var slip = (deckRoot.motorSpeedRatio * deckRoot.pitchRate) - 1.0
            var nextPhase = deckRoot.opticalStrobePhase + slip * frameTime * 16.0
            nextPhase = nextPhase - Math.floor(nextPhase)
            deckRoot.opticalStrobePhase = nextPhase
        }
    }

    function formatMMSS(ms) {
        var total = Math.max(0, Math.floor(ms / 1000))
        var mm = Math.floor(total / 60)
        var ss = total % 60
        return (mm < 10 ? "0" : "") + mm + ":" + (ss < 10 ? "0" : "") + ss
    }

    function verifyHitboxIsolation() {
        var zOk = (deckControlsOverlay.z > platterAssembly.z) &&
                  (tonearmRestPost.z > platterAssembly.z) &&
                  (cueLeverControl.z > platterAssembly.z)
        var sizeOk = vinylMouseArea.width <= (plinthFrame.rVinyl * 2.0 + 0.5)
        var cornerRejected = !vinylMouseArea.contains(Qt.point(2, 2))
        var centerAccepted = vinylMouseArea.contains(Qt.point(vinylMouseArea.width * 0.5, vinylMouseArea.height * 0.5))
        return zOk && sizeOk && cornerRejected && centerAccepted
    }

    // ===================== HERO MODE B: GATEFOLD LP SLEEVE + HALF-EXPOSED VINYL =====================
    Item {
        id: coverHeroView
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        visible: opacity > 0.01
        opacity: (deckRoot.heroMode === "cover") ? 1.0 : 0.0
        scale: (deckRoot.heroMode === "cover") ? 1.0 : 0.94

        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.InOutQuad } }
        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // Fixed 440x440 reference coordinate stage scaled purely on GPU so drag-resize allocates 0 FBOs/CPU buffers
        Item {
            id: coverScaleStage
            anchors.centerIn: parent
            width: 440
            height: 440
            readonly property real targetSpan: deckRoot.isCompact
                                               ? Math.min(coverHeroView.width * 0.90, coverHeroView.height * 0.90)
                                               : Math.min(coverHeroView.width * 0.96, coverHeroView.height * 0.90)
            scale: Math.max(0.15, Math.min(2.2, targetSpan / 440.0))
            transformOrigin: Item.Center

            readonly property real jacketSize: deckRoot.isCompact ? (width * 0.92) : Math.min(width * 0.72, height * 0.84)
            readonly property real sleeveX: deckRoot.isCompact ? ((width - jacketSize) * 0.5) : Math.max(8, (width - jacketSize * 1.32) * 0.5)
            property real playSpringScale: deckRoot.isCompact ? 1.0 : (deckRoot.isPlaying ? 1.0 : 0.92)
            Behavior on playSpringScale { NumberAnimation { duration: 480; easing.type: Easing.OutBack; easing.overshoot: 1.45 } }

        // Feathered Ambient Album Halo behind gatefold jacket (Zero-FBO concentric glows for <8ms resize)
        Rectangle {
            anchors.centerIn: coverFrame
            width: (coverFrame.width + 54) * coverScaleStage.playSpringScale
            height: (coverFrame.height + 54) * coverScaleStage.playSpringScale
            radius: 34
            visible: coverHeroView.visible && !deckRoot.isCompact
            color: Qt.rgba(deckRoot.albumColor.r, deckRoot.albumColor.g, deckRoot.albumColor.b,
                           deckRoot.isPlaying ? (0.10 + 0.08 * deckRoot.bassEnergy) : 0.04)
        }
        Rectangle {
            anchors.centerIn: coverFrame
            width: (coverFrame.width + 24) * coverScaleStage.playSpringScale
            height: (coverFrame.height + 24) * coverScaleStage.playSpringScale
            radius: 26
            visible: coverHeroView.visible && !deckRoot.isCompact
            color: Qt.rgba(deckRoot.albumColor.r, deckRoot.albumColor.g, deckRoot.albumColor.b,
                           deckRoot.isPlaying ? (0.18 + 0.14 * deckRoot.bassEnergy) : 0.08)
        }

        // Protruding Spinning Vinyl Record slipping out of Gatefold Pocket (Desktop Cover Mode)
        Item {
            id: exposedVinylDisc
            visible: !deckRoot.isCompact
            width: coverScaleStage.jacketSize * 0.92
            height: width
            scale: coverScaleStage.playSpringScale
            x: coverScaleStage.sleeveX + coverScaleStage.jacketSize * 0.38 + deckRoot.sleeveSwapShift + (deckRoot.coverFlipped ? -34 : (deckRoot.isPlaying ? ((exposedDiskMa.containsMouse || coverParallax.hovered) ? 16 : 2) : -14))
            anchors.verticalCenter: coverFrame.verticalCenter
            z: 1

            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

            // Subtle vinyl drop shadow
            Rectangle {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 6
                width: parent.width
                height: parent.height
                radius: width / 2
                color: "#72020409"
            }

            Item {
                anchors.fill: parent
                rotation: deckRoot.vinylRotation

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: {
                                if (deckRoot.vinylVariant === 1) return Qt.rgba(deckRoot.albumColor.r * 0.72, deckRoot.albumColor.g * 0.72, deckRoot.albumColor.b * 0.72, 0.86)
                                if (deckRoot.vinylVariant === 2) return "#A15C14"
                                if (deckRoot.vinylVariant === 3) return "#80CBD5E1"
                                return "#0D1018"
                            }
                        }
                        GradientStop {
                            position: 0.58
                            color: {
                                if (deckRoot.vinylVariant === 1) return Qt.rgba(deckRoot.albumColor.r * 0.92, deckRoot.albumColor.g * 0.92, deckRoot.albumColor.b * 0.92, 0.74)
                                if (deckRoot.vinylVariant === 2) return "#D97706"
                                if (deckRoot.vinylVariant === 3) return "#66E2E8F0"
                                return "#121722"
                            }
                        }
                        GradientStop {
                            position: 1.0
                            color: {
                                if (deckRoot.vinylVariant === 1) return Qt.rgba(deckRoot.albumColor.r * 0.52, deckRoot.albumColor.g * 0.52, deckRoot.albumColor.b * 0.52, 0.90)
                                if (deckRoot.vinylVariant === 2) return "#78350F"
                                if (deckRoot.vinylVariant === 3) return "#9094A3B8"
                                return "#090B11"
                            }
                        }
                    }
                    border.color: deckRoot.vinylVariant > 0 ? "#68E2E8F0" : "#48CBD5E1"
                    border.width: 1.2
                }

                // Concentric micro-groove reflections
                Repeater {
                    model: 12
                    Rectangle {
                        required property int index
                        anchors.centerIn: parent
                        width: exposedVinylDisc.width * (0.44 + index * 0.044)
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.color: (index % 4 === 0) ? (deckRoot.vinylVariant > 0 ? "#40FFFFFF" : "#26FFFFFF") : (deckRoot.vinylVariant > 0 ? "#18FFFFFF" : "#10FFFFFF")
                        border.width: (index % 4 === 0) ? 1.1 : 0.7
                    }
                }

                // Asymmetric specular sector sheen so spin is immediately legible
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00FFFFFF" }
                        GradientStop { position: 0.42; color: "#1CFFFFFF" }
                        GradientStop { position: 0.52; color: "#05FFFFFF" }
                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                    }
                }

                // Peeking miniature album label inside pocket record
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.34
                    height: width
                    radius: width / 2
                    color: "#0F172A"
                    border.color: deckRoot.accentCol
                    border.width: 1.5
                    CrossfadeArt {
                        anchors.fill: parent
                        anchors.margins: 2
                        circular: true
                        pixmap: deckRoot.musicLoader ? deckRoot.musicLoader.albumArt : null
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 8; height: 8; radius: 4
                        color: "#060911"
                        border.color: "#64748B"
                        border.width: 1
                    }
                }
            }

            // Click exposed vinyl edge to eject/pull onto turntable!
            MouseArea {
                id: exposedDiskMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: deckRoot.requestToggleHeroMode()
            }
        }

        // Soft feathered concentric elevation shadows behind cover jacket (shifts opposite to 3D tilt)
        Rectangle {
            anchors.centerIn: coverFrame
            anchors.horizontalCenterOffset: -coverParallax.normX * 14
            anchors.verticalCenterOffset: (deckRoot.isPlaying ? 10 : 4) - coverParallax.normY * 14
            Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
            width: (coverFrame.width + 24) * coverScaleStage.playSpringScale
            height: (coverFrame.height + 24) * coverScaleStage.playSpringScale
            radius: 26
            z: 1
            visible: coverHeroView.visible && !deckRoot.isCompact
            color: deckRoot.isPlaying ? "#26020409" : "#18020409"
        }
        Rectangle {
            anchors.centerIn: coverFrame
            anchors.horizontalCenterOffset: -coverParallax.normX * 8
            anchors.verticalCenterOffset: (deckRoot.isPlaying ? 10 : 4) - coverParallax.normY * 8
            Behavior on anchors.horizontalCenterOffset { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
            width: (coverFrame.width + 10) * coverScaleStage.playSpringScale
            height: (coverFrame.height + 10) * coverScaleStage.playSpringScale
            radius: 22
            z: 1
            visible: coverHeroView.visible && !deckRoot.isCompact
            color: deckRoot.isPlaying ? "#48020409" : "#30020409"
        }

        // Crisp Gatefold Cardboard Album Cover Frame with 3D Parallax Tilt & Prismatic Holographic Glint
        Rectangle {
            id: coverFrame
            x: coverScaleStage.sleeveX + coverParallax.normX * 6
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: coverParallax.normY * 6
            width: coverScaleStage.jacketSize
            height: width
            scale: coverScaleStage.playSpringScale
            z: 2
            radius: deckRoot.isCompact ? 14 : 18
            color: "#0E1320"
            border.color: coverParallax.hovered
                          ? Qt.rgba(1, 1, 1, 0.36 + 0.14 * Math.min(1.0, Math.abs(coverParallax.normX) + Math.abs(coverParallax.normY)))
                          : "#3CFFFFFF"
            border.width: coverParallax.hovered ? 1.4 : 1.0
            clip: true
            transform: [
                Rotation {
                    origin.x: coverFrame.width * 0.5
                    origin.y: coverFrame.height * 0.5
                    axis { x: 1; y: 0; z: 0 }
                    angle: (deckRoot.flipAngle < 90 ? -coverParallax.normY * 7.5 : coverParallax.normY * 4.5)
                    Behavior on angle { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                },
                Rotation {
                    origin.x: coverFrame.width * 0.5
                    origin.y: coverFrame.height * 0.5
                    axis { x: 0; y: 1; z: 0 }
                    angle: deckRoot.flipAngle + (deckRoot.flipAngle < 90 ? coverParallax.normX * 7.5 : -coverParallax.normX * 5.0)
                    Behavior on angle { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                }
            ]

            Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
            Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

            HoverHandler {
                id: coverParallax
                readonly property real normX: hovered ? Math.max(-1, Math.min(1, (point.position.x / Math.max(1, coverFrame.width) - 0.5) * 2.0)) : 0.0
                readonly property real normY: hovered ? Math.max(-1, Math.min(1, (point.position.y / Math.max(1, coverFrame.height) - 0.5) * 2.0)) : 0.0
            }

            // ===================== FRONT FACE (HOLOGRAPHIC LP JACKET ART) =====================
            Item {
                id: coverFrontFace
                anchors.fill: parent
                visible: deckRoot.flipAngle < 90.0

                CrossfadeArt {
                    id: sharpCoverImage
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: coverFrame.radius - 1
                    pixmap: deckRoot.musicLoader ? deckRoot.musicLoader.albumArt : null
                }

                // Prismatic Iridescent Holographic Sheen Overlay (follows pointer tilt & music energy)
                Rectangle {
                    anchors.fill: parent
                    radius: coverFrame.radius - 1
                    visible: opacity > 0.01
                    opacity: coverParallax.hovered
                             ? (0.36 + 0.16 * Math.min(1.0, Math.abs(coverParallax.normX) + Math.abs(coverParallax.normY)))
                             : (deckRoot.isPlaying ? (0.06 + 0.14 * deckRoot.trebleEnergy + 0.08 * deckRoot.bassEnergy) : 0.0)
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00FFFFFF" }
                        GradientStop { position: Math.max(0.05, Math.min(0.45, 0.25 + coverParallax.normX * 0.18 + deckRoot.trebleEnergy * 0.08)); color: "#2C38BDF8" }
                        GradientStop { position: Math.max(0.35, Math.min(0.68, 0.50 + coverParallax.normY * 0.15 - deckRoot.bassEnergy * 0.06)); color: "#28A855F7" }
                        GradientStop { position: Math.max(0.55, Math.min(0.95, 0.76 - coverParallax.normX * 0.16)); color: "#2AF59E0B" }
                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                    }
                }

                // Diagonal Specular Glass Reflection Ribbon (glides across sleeve on tilt/hover)
                Rectangle {
                    width: coverFrame.width * 0.46
                    height: coverFrame.height * 1.75
                    x: coverFrame.width * 0.27 + coverParallax.normX * coverFrame.width * 0.36
                    y: -coverFrame.height * 0.38 + coverParallax.normY * coverFrame.height * 0.12
                    rotation: -28
                    opacity: coverParallax.hovered ? 0.30 : (0.07 + 0.06 * deckRoot.bassEnergy)
                    Behavior on opacity { NumberAnimation { duration: 220 } }
                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
                    Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00FFFFFF" }
                        GradientStop { position: 0.45; color: "#66FFFFFF" }
                        GradientStop { position: 0.65; color: Qt.rgba(deckRoot.accentCol.r, deckRoot.accentCol.g, deckRoot.accentCol.b, 0.38) }
                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                    }
                }

                // Embossed Left Gatefold Spine Crease
                Rectangle {
                    visible: !deckRoot.isCompact
                    x: 11
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 2
                    color: "#35000000"
                    Rectangle {
                        x: 1
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 1
                        color: "#22FFFFFF"
                    }
                }

                // Subtle Sleeve Edge Pocket Bevel + Matte Paper Highlight
                Rectangle {
                    anchors.fill: parent
                    radius: coverFrame.radius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#1CFFFFFF" }
                        GradientStop { position: 0.05; color: "#06FFFFFF" }
                        GradientStop { position: 0.92; color: "#00000000" }
                        GradientStop { position: 1.0; color: "#44020409" }
                    }
                }

                // Double-click anywhere on front artwork to flip to Back Liner Notes
                MouseArea {
                    anchors.fill: parent
                    z: 1
                    onDoubleClicked: deckRoot.coverFlipped = !deckRoot.coverFlipped
                }

                // Bottom-Left Vinyl Pressing Badge on Cover Sleeve
                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    anchors.margins: 12
                    visible: !deckRoot.isCompact
                    height: 28
                    width: sleeveMetaRow.implicitWidth + 16
                    radius: 14
                    z: 3
                    color: "#B4090E1B"
                    border.color: "#2EFFFFFF"
                    border.width: 1
                    Row {
                        id: sleeveMetaRow
                        anchors.centerIn: parent
                        spacing: 6
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: deckRoot.isPlaying ? deckRoot.accentCol : "#64748B"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (deckRoot.rpm45Mode ? "45 RPM" : "33⅓ LP") + " • " + deckRoot.vinylVariantNames[deckRoot.vinylVariant]
                            color: "#E2E8F0"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                // Bottom-Right Quick Action Pills: Flip Back (Liner Notes) & Return to Turntable
                Row {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 12
                    spacing: 6
                    visible: !deckRoot.isCompact
                    z: 4

                    Rectangle {
                        height: 30
                        width: flipBackRow.implicitWidth + 16
                        radius: 15
                        color: flipBackMa.containsMouse ? "#DC12192B" : "#B00A0E18"
                        border.color: flipBackMa.containsMouse ? "#FBBF24" : "#34FFFFFF"
                        border.width: 1
                        Row {
                            id: flipBackRow
                            anchors.centerIn: parent
                            spacing: 5
                            AppIcon { name: "lyrics"; size: 12; color: "#FBBF24"; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                text: "Mặt sau"
                                color: "#F8FAFC"
                                font.family: "Segoe UI"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                        MouseArea {
                            id: flipBackMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: deckRoot.coverFlipped = true
                        }
                    }

                    Rectangle {
                        height: 30
                        width: flipToVinylRow.implicitWidth + 16
                        radius: 15
                        color: coverFlipArea.containsMouse ? "#D012192B" : "#9E0A0E18"
                        border.color: coverFlipArea.containsMouse ? deckRoot.accentCol : "#30FFFFFF"
                        border.width: 1

                        RowLayout {
                            id: flipToVinylRow
                            anchors.centerIn: parent
                            spacing: 5
                            AppIcon { name: "vinyl"; size: 13; color: deckRoot.accentCol }
                            Text {
                                text: "Turntable"
                                color: "#E2E8F0"
                                font.family: "Segoe UI"
                                font.pixelSize: 11
                                font.weight: Font.Medium
                            }
                        }

                        MouseArea {
                            id: coverFlipArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: deckRoot.requestToggleHeroMode()
                        }
                    }
                }
            }

            // ===================== BACK FACE (180° COLLECTOR LP LINER NOTES & MASTERING CARD) =====================
            Item {
                id: coverBackFace
                anchors.fill: parent
                visible: deckRoot.flipAngle >= 90.0
                transform: Rotation {
                    origin.x: coverFrame.width * 0.5
                    origin.y: coverFrame.height * 0.5
                    axis { x: 0; y: 1; z: 0 }
                    angle: 180
                }

                // Heavy Textured Matte Obsidian Sleeve Back
                Rectangle {
                    anchors.fill: parent
                    radius: coverFrame.radius - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#141926" }
                        GradientStop { position: 0.55; color: "#0B0F19" }
                        GradientStop { position: 1.0; color: "#070910" }
                    }
                    border.color: Qt.rgba(deckRoot.accentCol.r, deckRoot.accentCol.g, deckRoot.accentCol.b, 0.38)
                    border.width: 1
                }

                // Top Editorial Accent Bar
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 4
                    color: deckRoot.accentCol
                    opacity: 0.85
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    // Header Strip
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "AURALIS MASTER PRESSING • SIDE A"
                            color: deckRoot.accentCol
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 1.0
                            Layout.fillWidth: true
                        }
                        Text {
                            text: deckRoot.musicLoader ? (deckRoot.musicLoader.currentYear !== "-" ? deckRoot.musicLoader.currentYear : "STUDIO") : "STUDIO"
                            color: "#94A3B8"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }

                    // Track & Credits Title
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: deckRoot.musicLoader ? deckRoot.musicLoader.currentTitle : "-"
                            color: "#F8FAFC"
                            font.family: "Segoe UI"
                            font.pixelSize: 15
                            font.bold: true
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: deckRoot.musicLoader
                                  ? ((deckRoot.musicLoader.currentArtist || "Unknown") + "  •  " + (deckRoot.musicLoader.currentAlbum || "-"))
                                  : ""
                            color: "#CBD5E1"
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: deckRoot.musicLoader
                                  ? ("Composer: " + deckRoot.musicLoader.currentComposer + "  •  " + deckRoot.musicLoader.currentGenre)
                                  : ""
                            color: "#94A3B8"
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            elide: Text.ElideRight
                        }
                    }

                    // 4-Cell Audiophile Mastering Tech Stamp
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        columnSpacing: 6
                        rowSpacing: 4
                        Repeater {
                            model: [
                                { k: "BPM", v: (deckRoot.musicLoader && deckRoot.musicLoader.currentBpm > 0) ? String(Math.round(deckRoot.musicLoader.currentBpm)) : "—" },
                                { k: "KEY", v: (deckRoot.musicLoader && deckRoot.musicLoader.currentCamelotKey.length > 0) ? deckRoot.musicLoader.currentCamelotKey : "—" },
                                { k: "GAIN", v: deckRoot.musicLoader ? ((deckRoot.musicLoader.currentReplayGainDb >= 0 ? "+" : "") + deckRoot.musicLoader.currentReplayGainDb.toFixed(1) + "dB") : "0.0dB" },
                                { k: "FMT", v: deckRoot.musicLoader ? deckRoot.musicLoader.currentFileFormat : "MP3" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                radius: 6
                                color: "#14FFFFFF"
                                border.color: "#22FFFFFF"
                                border.width: 1
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 0
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.k
                                        color: "#64748B"
                                        font.family: "Cascadia Mono"
                                        font.pixelSize: 8
                                        font.bold: true
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.v
                                        color: "#F8FAFC"
                                        font.family: "Cascadia Mono"
                                        font.pixelSize: 10
                                        font.bold: true
                                    }
                                }
                            }
                        }
                    }

                    // Interactive Mini Song Structure Strip on Back Sleeve
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        visible: Boolean(deckRoot.musicLoader && deckRoot.musicLoader.songSections && deckRoot.musicLoader.songSections.length > 0)
                        Repeater {
                            model: (deckRoot.musicLoader && deckRoot.musicLoader.songSections) ? deckRoot.musicLoader.songSections : []
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool isCh: modelData.kind === "chorus"
                                Layout.fillWidth: true
                                Layout.preferredHeight: 16
                                radius: 4
                                color: isCh ? "#30FBBF24" : "#12FFFFFF"
                                border.color: isCh ? "#FBBF24" : "#22FFFFFF"
                                border.width: 1
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label || ""
                                    color: isCh ? "#FDE68A" : "#94A3B8"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 8
                                    font.bold: isCh
                                    elide: Text.ElideRight
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (deckRoot.musicLoader && deckRoot.musicLoader.duration > 0) {
                                            var midFrac = (Number(modelData.startFrac) + Number(modelData.endFrac)) * 0.5
                                            deckRoot.musicLoader.setPosition(Math.round(midFrac * deckRoot.musicLoader.duration))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Scrollable Liner Notes Lyrics Paper Box
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 10
                        color: "#0CFFFFFF"
                        border.color: "#1CFFFFFF"
                        border.width: 1
                        clip: true

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 10
                            contentWidth: width
                            contentHeight: backLyricsTxt.implicitHeight + 8
                            clip: true
                            Text {
                                id: backLyricsTxt
                                width: parent.width
                                text: (deckRoot.musicLoader && deckRoot.musicLoader.plainLyricsText.length > 0)
                                      ? deckRoot.musicLoader.plainLyricsText
                                      : "Instrumental Acoustic Master Recording.\nDouble-click or press 'Mặt trước' to flip cover."
                                color: "#CBD5E1"
                                font.family: "Segoe UI"
                                font.pixelSize: 11
                                lineHeight: 1.32
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    // Bottom Footer Bar on Back Cover
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "DOUBLE-CLICK TO FLIP"
                            color: "#64748B"
                            font.family: "Cascadia Mono"
                            font.pixelSize: 8
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            height: 26
                            width: flipFrontRow.implicitWidth + 16
                            radius: 13
                            color: flipFrontMa.containsMouse ? deckRoot.accentCol : "#22FFFFFF"
                            border.color: deckRoot.accentCol
                            border.width: 1
                            Row {
                                id: flipFrontRow
                                anchors.centerIn: parent
                                spacing: 5
                                AppIcon { name: "cover"; size: 11; color: flipFrontMa.containsMouse ? "#060911" : "#F8FAFC"; anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    text: "Mặt trước"
                                    color: flipFrontMa.containsMouse ? "#060911" : "#F8FAFC"
                                    font.family: "Segoe UI"
                                    font.pixelSize: 10
                                    font.bold: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            MouseArea {
                                id: flipFrontMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: deckRoot.coverFlipped = false
                            }
                        }
                    }
                }
            }
        }
        } // end coverScaleStage
    }

    // ===================== HERO MODE A: HYPER-REAL MECHANICAL TURNTABLE DECK =====================
    Item {
        id: turntableDeck
        anchors.fill: parent
        visible: opacity > 0.01
        opacity: (deckRoot.heroMode === "vinyl") ? 1.0 : 0.0
        scale: (deckRoot.heroMode === "vinyl") ? 1.0 : 0.96

        Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.InOutQuad } }
        Behavior on scale { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // Master Physical Unit Scale (keeps plinth, platter, gimbal, counterweight & headshell inside deck cleanly)
        readonly property real u: Math.max(40, Math.min(width / 2.66, height / 2.24))

        Item {
            id: plinthFrame
            anchors.centerIn: parent
            // Render all 7 Shape.CurveRenderer vectors, 13 text nodes & 4 platter Canvases at one fixed
            // reference scale and scale cleanly on GPU so H/V drag-resize costs zero CPU tessellation.
            readonly property real uBase: 224.0
            width: uBase * 2.58
            height: uBase * 2.18
            scale: Math.max(0.15, Math.min(2.4, turntableDeck.u / uBase))
            transformOrigin: Item.Center

            // Real Audiophile Geometry Constants (Technics SL-1200 Overhang Proportion)
            readonly property real u: uBase
            readonly property real cx: u * 1.10
            readonly property real cy: u * 1.09
            readonly property real rPlatter: u * 0.99
            readonly property real rVinyl: u * 0.865
            readonly property real rGrooveOuter: u * 0.805
            readonly property real rGrooveInner: u * 0.375
            readonly property real rDeadwax: u * 0.340
            readonly property real rLabel: u * 0.320

            // Gimbal Pivot anchored solidly ON RIGHT PLINTH outside rotating platter well
            readonly property real pivotX: cx + u * 1.12
            readonly property real pivotY: cy - u * 0.60
            readonly property real distSpindlePivot: Math.hypot(pivotX - cx, pivotY - cy) // ~1.270*u (> 1.02*u well)
            readonly property real effectiveLength: distSpindlePivot * 1.072              // ~1.362*u (+7.2% overhang)
            readonly property real spindleAngleDeg: Math.atan2(cy - pivotY, cx - pivotX) * 180.0 / Math.PI

            // Headshell Offset & Collar Geometry (G1 tangent S-arm landing at +23 deg)
            readonly property real headOffsetDeg: 23.0
            readonly property real headRad: headOffsetDeg * Math.PI / 180.0
            readonly property real headDist: effectiveLength * 0.155
            readonly property real bx: effectiveLength - headDist * Math.cos(headRad)
            readonly property real by: -headDist * Math.sin(headRad)

            // Shared Cubic Bezier Control Points for authentic double-inflection Technics S-Wand
            readonly property real sCtrl1X: effectiveLength * 0.34
            readonly property real sCtrl1Y: effectiveLength * 0.095
            readonly property real sCtrl2X: bx - effectiveLength * 0.24 * Math.cos(headRad)
            readonly property real sCtrl2Y: by - effectiveLength * 0.24 * Math.sin(headRad)

            // Inverse Kinematics: Law of Cosines mapping exact radial groove position -> Pivot angle
            function solveAngleForRadius(r) {
                var d2 = distSpindlePivot * distSpindlePivot
                var l2 = effectiveLength * effectiveLength
                var cosA = Math.max(-1.0, Math.min(1.0, (d2 + l2 - r * r) / (2.0 * distSpindlePivot * effectiveLength)))
                return spindleAngleDeg - (Math.acos(cosA) * 180.0 / Math.PI)
            }

            readonly property real restAngleDeg: 92.8
            readonly property real grooveRadius: rGrooveOuter - deckRoot.armProgress * (rGrooveOuter - rGrooveInner)
            readonly property real grooveAngleDeg: solveAngleForRadius(grooveRadius)

            // Micro-Tracking Physics when diamond stylus tracks live grooves
            readonly property bool isTrackingLive: deckRoot.armElevation < 0.22 && deckRoot.armParkBlend < 0.06 &&
                                                   deckRoot.isPlaying && !deckRoot.isDraggingTonearm && !deckRoot.isCompact
            readonly property real eccentricSwayDeg: isTrackingLive ? (0.24 * Math.sin(deckRoot.vinylRotation * Math.PI / 180.0)) : 0.0
            readonly property real cantileverJitterPx: isTrackingLive ? (Math.sin(deckRoot.vinylRotation * 0.37) * (0.45 * deckRoot.bassEnergy + 0.35 * deckRoot.trebleEnergy)) : 0.0

            readonly property real effectiveArmAngle: (grooveAngleDeg * (1.0 - deckRoot.armParkBlend) + restAngleDeg * deckRoot.armParkBlend) + eccentricSwayDeg
            readonly property real effectiveArmRad: effectiveArmAngle * Math.PI / 180.0

            // Live world coordinates of Stylus Diamond Tip on vinyl / platter surface
            readonly property real stylusX: pivotX + effectiveLength * Math.cos(effectiveArmRad)
            readonly property real stylusY: pivotY + effectiveLength * Math.sin(effectiveArmRad)

            // Tonearm Rest Post evaluated directly ON the S-tube Bezier curve at t = 0.56 when parked
            readonly property real restT: 0.56
            readonly property real restCurveLocalX: 3 * (1 - restT) * (1 - restT) * restT * sCtrl1X +
                                                    3 * (1 - restT) * restT * restT * sCtrl2X +
                                                    restT * restT * restT * bx
            readonly property real restCurveLocalY: 3 * (1 - restT) * (1 - restT) * restT * sCtrl1Y +
                                                    3 * (1 - restT) * restT * restT * sCtrl2Y +
                                                    restT * restT * restT * by
            readonly property real restRad: restAngleDeg * Math.PI / 180.0
            readonly property real restPostX: pivotX + restCurveLocalX * Math.cos(restRad) - restCurveLocalY * Math.sin(restRad)
            readonly property real restPostY: pivotY + restCurveLocalX * Math.sin(restRad) + restCurveLocalY * Math.cos(restRad)

            // Soft Plinth Under-Glow Ambient Bass Aura + Braun SK-4 Light-Mode Elevation Shadow
            Rectangle {
                anchors.centerIn: plinthChassis
                anchors.verticalCenterOffset: 6
                width: plinthChassis.width + 6
                height: plinthChassis.height + 6
                radius: plinthChassis.radius + 3
                color: "#1C0F172A"
                visible: deckRoot.isLight && !deckRoot.isCompact
            }
            Rectangle {
                anchors.centerIn: plinthChassis
                width: plinthChassis.width + 16
                height: plinthChassis.height + 16
                radius: plinthChassis.radius + 8
                color: "transparent"
                border.color: Qt.rgba(deckRoot.accentCol.r, deckRoot.accentCol.g, deckRoot.accentCol.b,
                                      deckRoot.isPlaying ? (0.14 + 0.22 * deckRoot.bassEnergy) : 0.06)
                border.width: 2.0
                visible: !deckRoot.isCompact
            }

            // 1. Machined Obsidian-Titanium / Braun SK-4 Light Plinth Chassis (Passive Structural Shell, z: 1)
            Rectangle {
                id: plinthChassis
                anchors.fill: parent
                z: 1
                radius: plinthFrame.u * 0.115
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: deckRoot.isLight ? "#EFECE4" : "#171D2B" }
                    GradientStop { position: 0.45; color: deckRoot.isLight ? "#E4DFD3" : "#101521" }
                    GradientStop { position: 1.0; color: deckRoot.isLight ? "#D6D0C2" : "#090C14" }
                }
                border.color: deckRoot.isLight ? "#380F172A" : "#2EFFFFFF"
                border.width: 1.2

                // Top-edge metallic bevel highlight
                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.leftMargin: parent.radius
                    anchors.rightMargin: parent.radius
                    anchors.topMargin: 1
                    height: 1.2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 0.35; color: deckRoot.isLight ? "#B8FFFFFF" : "#40FFFFFF" }
                        GradientStop { position: 0.65; color: deckRoot.isLight ? "#80FFFFFF" : "#28FFFFFF" }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                // 4 Precision Socket Hex Isolation Screws on Plinth Corners
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        x: (index % 2 === 0) ? (plinthFrame.u * 0.09) : (plinthFrame.width - plinthFrame.u * 0.14)
                        y: (index < 2) ? (plinthFrame.u * 0.09) : (plinthFrame.height - plinthFrame.u * 0.14)
                        width: Math.max(6, plinthFrame.u * 0.045)
                        height: width
                        radius: width / 2
                        color: deckRoot.isLight ? "#CBC5B7" : "#080B12"
                        border.color: deckRoot.isLight ? "#550F172A" : "#3594A3B8"
                        border.width: 1
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * 0.42
                            height: width
                            radius: width / 2
                            color: deckRoot.isLight ? "#64748B" : "#475569"
                        }
                    }
                }

                // Right-Top Machined Gunmetal / Brushed Warm Aluminum Tonearm Mounting Plate (Armboard)
                Rectangle {
                    x: plinthFrame.pivotX - plinthFrame.u * 0.21
                    y: plinthFrame.pivotY - plinthFrame.u * 0.24
                    width: plinthFrame.u * 0.49
                    height: plinthFrame.u * 0.68
                    radius: plinthFrame.u * 0.06
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: deckRoot.isLight ? "#DCD7CA" : "#1E2536" }
                        GradientStop { position: 1.0; color: deckRoot.isLight ? "#CDC7B8" : "#121724" }
                    }
                    border.color: deckRoot.isLight ? "#280F172A" : "#22FFFFFF"
                    border.width: 1
                }

                // Recessed Dark Platter Well Cavity
                Rectangle {
                    id: platterWell
                    x: plinthFrame.cx - width / 2
                    y: plinthFrame.cy - height / 2
                    width: plinthFrame.u * 2.04
                    height: width
                    radius: width / 2
                    color: deckRoot.isLight ? "#121722" : "#05070C"
                    border.color: deckRoot.isLight ? "#500F172A" : "#28334A"
                    border.width: 1.4
                }
            }

            // 1B. ELEVATED PLINTH HARDWARE CONTROLS OVERLAY (z: 24 — Strictly above Platter so buttons NEVER bleed into Vinyl Scratch!)
            Item {
                id: deckControlsOverlay
                anchors.fill: parent
                z: 24

                // Top-Left Collector Vinyl Hardware Strip (Pressing / Slipmat / Acrylic Lid)
                Row {
                    id: vinylHardwareRow
                    visible: !deckRoot.isCompact
                    x: plinthFrame.u * 0.12
                    y: plinthFrame.u * 0.062
                    spacing: 6

                    // 1. Collector Vinyl Pressing Selector
                    Rectangle {
                        id: vinylPressingSwitch
                        height: Math.max(22, plinthFrame.u * 0.096)
                        width: pressRow.implicitWidth + 14
                        radius: 5
                        color: deckRoot.isLight
                               ? (pressMa.containsMouse ? "#FFFFFF" : "#F7F4EE")
                               : (pressMa.containsMouse ? "#1E293B" : "#0B0F1A")
                        border.color: pressMa.containsMouse
                                      ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                                      : (deckRoot.vinylVariant > 0 ? deckRoot.accentCol : (deckRoot.isLight ? "#380F172A" : "#28354D"))
                        border.width: 1

                        Row {
                            id: pressRow
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: {
                                    if (deckRoot.vinylVariant === 1) return deckRoot.albumColor
                                    if (deckRoot.vinylVariant === 2) return "#F59E0B"
                                    if (deckRoot.vinylVariant === 3) return "#E2E8F0"
                                    return deckRoot.isLight ? "#475569" : "#334155"
                                }
                                border.color: "#94A3B8"
                                border.width: 0.7
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: deckRoot.vinylVariantNames[deckRoot.vinylVariant]
                                color: deckRoot.isLight
                                       ? (deckRoot.vinylVariant > 0 ? "#0F172A" : "#334155")
                                       : (deckRoot.vinylVariant > 0 ? "#F8FAFC" : "#CBD5E1")
                                font.family: "Cascadia Mono"
                                font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.032))
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: pressMa
                            anchors.fill: parent
                            anchors.margins: -2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: deckRoot.vinylVariant = (deckRoot.vinylVariant + 1) % 4
                        }
                    }

                    // 2. Platter Slipmat Texture Selector (FELT / CORK / SUEDE)
                    Rectangle {
                        height: Math.max(22, plinthFrame.u * 0.096)
                        width: matRow.implicitWidth + 12
                        radius: 5
                        color: deckRoot.isLight
                               ? (matMa.containsMouse ? "#FFFFFF" : "#F7F4EE")
                               : (matMa.containsMouse ? "#1E293B" : "#0B0F1A")
                        border.color: matMa.containsMouse
                                      ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                                      : (deckRoot.slipmatType > 0 ? deckRoot.accentCol : (deckRoot.isLight ? "#380F172A" : "#28354D"))
                        border.width: 1

                        Row {
                            id: matRow
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                width: 6; height: 6; radius: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: deckRoot.slipmatType === 1 ? "#A16E44" : (deckRoot.slipmatType === 2 ? "#991B1B" : (deckRoot.isLight ? "#475569" : "#1E293B"))
                                border.color: "#94A3B8"
                                border.width: 0.7
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: deckRoot.slipmatNames[deckRoot.slipmatType]
                                color: deckRoot.isLight
                                       ? (deckRoot.slipmatType > 0 ? "#0F172A" : "#334155")
                                       : (deckRoot.slipmatType > 0 ? "#F8FAFC" : "#CBD5E1")
                                font.family: "Cascadia Mono"
                                font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.032))
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: matMa
                            anchors.fill: parent
                            anchors.margins: -2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: deckRoot.slipmatType = (deckRoot.slipmatType + 1) % 3
                        }
                    }

                    // 3. Acrylic Dust Cover Latch Toggle (LID)
                    Rectangle {
                        height: Math.max(22, plinthFrame.u * 0.096)
                        width: lidTxt.implicitWidth + 14
                        radius: 5
                        color: deckRoot.dustCoverClosed
                               ? Qt.rgba(deckRoot.accentCol.r, deckRoot.accentCol.g, deckRoot.accentCol.b, deckRoot.isLight ? 0.16 : 0.22)
                               : (deckRoot.isLight ? (lidMa.containsMouse ? "#FFFFFF" : "#F7F4EE") : (lidMa.containsMouse ? "#1E293B" : "#0B0F1A"))
                        border.color: lidMa.containsMouse
                                      ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                                      : (deckRoot.dustCoverClosed ? deckRoot.accentCol : (deckRoot.isLight ? "#380F172A" : "#28354D"))
                        border.width: 1

                        Text {
                            id: lidTxt
                            anchors.centerIn: parent
                            text: deckRoot.dustCoverClosed ? "LID" : "OPEN"
                            color: deckRoot.isLight
                                   ? (deckRoot.dustCoverClosed ? "#C2410C" : "#334155")
                                   : (deckRoot.dustCoverClosed ? "#F8FAFC" : "#94A3B8")
                            font.family: "Cascadia Mono"
                            font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.032))
                            font.bold: true
                        }

                        MouseArea {
                            id: lidMa
                            anchors.fill: parent
                            anchors.margins: -2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: deckRoot.dustCoverClosed = !deckRoot.dustCoverClosed
                        }
                    }
                }

                // Upper-Left Recessed Twin 12AX7 Vacuum Tube Filament Window
                Item {
                    id: tubePreampBay
                    visible: !deckRoot.isCompact && !deckRoot.stylusCamActive
                    x: plinthFrame.u * 0.12
                    y: plinthFrame.u * 0.205
                    width: Math.max(66, plinthFrame.u * 0.34)
                    height: Math.max(26, plinthFrame.u * 0.13)

                    readonly property bool isLit: deckRoot.tubeWarmth > 0.05
                    readonly property real liveGlow: isLit ? Math.min(1.0, 0.45 + 0.35 * deckRoot.tubeWarmth + 0.35 * deckRoot.rmsEnergy) : 0.0

                    // Soft radial warm filament bloom onto brushed plinth chassis
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width + 18
                        height: parent.height + 16
                        radius: 12
                        color: Qt.rgba(0.98, 0.48, 0.08, 0.18 * tubePreampBay.liveGlow)
                        visible: tubePreampBay.isLit
                    }

                    // Smoked Glass Vacuum Bay Frame
                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: "#060911"
                        border.color: tubeBayMa.containsMouse ? "#FB923C" : (tubePreampBay.isLit ? "#85F97316" : "#223047")
                        border.width: 1

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            // Twin 12AX7 Miniature Vacuum Envelopes
                            Repeater {
                                model: 2
                                Rectangle {
                                    width: Math.max(10, tubePreampBay.height * 0.56)
                                    height: Math.max(14, tubePreampBay.height * 0.68)
                                    radius: width * 0.42
                                    color: "#0D121D"
                                    border.color: tubePreampBay.isLit ? "#60FB923C" : "#2E3A50"
                                    border.width: 0.8

                                    // Metallic cathode anode plate
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.width * 0.52
                                        height: parent.height * 0.46
                                        radius: 1.5
                                        color: "#1E293B"
                                    }

                                    // Hot tungsten core filament
                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: Math.max(3, parent.width * 0.32)
                                        height: Math.max(4, parent.height * 0.36)
                                        radius: width / 2
                                        color: tubePreampBay.isLit
                                               ? Qt.rgba(1.0, 0.58 + 0.32 * tubePreampBay.liveGlow, 0.12 + 0.25 * tubePreampBay.liveGlow, 0.55 + 0.45 * tubePreampBay.liveGlow)
                                               : "#263144"
                                    }
                                }
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 0
                                Text {
                                    text: "12AX7"
                                    color: tubePreampBay.isLit ? "#FDBA74" : "#64748B"
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: Math.max(7, Math.round(plinthFrame.u * 0.027))
                                    font.bold: true
                                }
                                Text {
                                    text: tubePreampBay.isLit ? "WARM" : "BYP"
                                    color: tubePreampBay.isLit ? "#FB923C" : "#475569"
                                    font.family: "Cascadia Mono"
                                    font.pixelSize: Math.max(6, Math.round(plinthFrame.u * 0.023))
                                }
                            }
                        }

                        MouseArea {
                            id: tubeBayMa
                            anchors.fill: parent
                            anchors.margins: -3
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (deckRoot.musicLoader && deckRoot.musicLoader.dspEngine) {
                                    var cur = deckRoot.musicLoader.dspEngine.tubeWarmth
                                    deckRoot.musicLoader.dspEngine.tubeWarmth = (cur > 0.05) ? 0.0 : 0.65
                                }
                            }
                        }
                    }
                }

                // Bottom-Right Subtle Engraved Chassis Telemetry
                Row {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.rightMargin: plinthFrame.u * 0.21
                    anchors.bottomMargin: plinthFrame.u * 0.075
                    spacing: 6
                    opacity: 0.78
                    Rectangle {
                        width: 5; height: 5; radius: 2.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: deckRoot.isDeckActive ? deckRoot.accentCol : "#475569"
                    }
                    Text {
                        text: deckRoot.isDraggingTonearm
                              ? "MANUAL CUE SEEK"
                              : (deckRoot.isWaitingForNeedle
                                 ? ("CUEING  " + deckRoot.currentRpm.toFixed(1) + " RPM")
                                 : ((deckRoot.motorMode === 0 ? "QUARTZ DD  " : (deckRoot.motorMode === 1 ? "BELT DRIVE  " : "MAG-LEV  ")) + deckRoot.currentRpm.toFixed(1) + " RPM"))
                        color: deckRoot.isLight ? "#334155" : "#94A3B8"
                        font.family: "Cascadia Mono"
                        font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.036))
                        font.letterSpacing: 0.7
                    }
                }

                // Right-Column SL-1200 ±8% Vertical Pitch Control Fader + Quartz 0% Lock LED
                Item {
                    id: pitchFaderControl
                    visible: !deckRoot.isCompact
                    x: plinthFrame.width - width - plinthFrame.u * 0.07
                    y: plinthFrame.pivotY + plinthFrame.u * 0.44
                    width: Math.max(38, plinthFrame.u * 0.21)
                    height: Math.max(120, plinthFrame.u * 0.94)

                    readonly property bool isQuartzLocked: Math.abs(deckRoot.pitchPercent) < 0.15

                    // Recessed Brushed Fader Housing
                    Rectangle {
                        anchors.fill: parent
                        radius: 6
                        color: deckRoot.isLight ? "#D5D0C3" : "#0C111D"
                        border.color: deckRoot.isLight ? "#320F172A" : "#223047"
                        border.width: 1
                    }

                    // Top +8% Label & Quartz Lock LED Indicator
                    Row {
                        id: pitchHdr
                        anchors.top: parent.top
                        anchors.topMargin: 5
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 4
                        Rectangle {
                            width: 5; height: 5; radius: 2.5
                            anchors.verticalCenter: parent.verticalCenter
                            color: pitchFaderControl.isQuartzLocked
                                   ? (deckRoot.isLight ? "#15803D" : "#4ADE80")
                                   : (deckRoot.isLight ? "#C2410C" : deckRoot.accentCol)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: pitchFaderControl.isQuartzLocked
                                  ? "QUARTZ"
                                  : ((deckRoot.pitchPercent >= 0 ? "+" : "") + deckRoot.pitchPercent.toFixed(1) + "%")
                            color: pitchFaderControl.isQuartzLocked
                                   ? (deckRoot.isLight ? "#15803D" : "#4ADE80")
                                   : (deckRoot.isLight ? "#C2410C" : deckRoot.accentCol)
                            font.family: "Cascadia Mono"
                            font.pixelSize: Math.max(7, Math.round(plinthFrame.u * 0.029))
                            font.bold: true
                        }
                    }

                    // Vertical Calibration Slot + Travel Cap
                    Item {
                        id: pitchSlotArea
                        anchors.top: pitchHdr.bottom
                        anchors.bottom: pitchBotLabel.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 5
                        anchors.bottomMargin: 5

                        // Engraved Calibration Ticks (-8, -4, 0, +4, +8)
                        Repeater {
                            model: [-8, -4, 0, 4, 8]
                            Rectangle {
                                required property int modelData
                                readonly property real nrm: 1.0 - ((modelData + 8.0) / 16.0)
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 9 + nrm * Math.max(10, pitchSlotArea.height - 18)
                                width: modelData === 0 ? 24 : 16
                                height: modelData === 0 ? 1.5 : 1
                                color: modelData === 0
                                       ? (deckRoot.isLight ? "#15803D" : "#4ADE80")
                                       : (deckRoot.isLight ? "#64748B" : "#475569")
                            }
                        }

                        // Dark Vertical Fader Groove
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 4
                            height: parent.height - 8
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 2
                            color: deckRoot.isLight ? "#1E293B" : "#04060B"
                            border.color: deckRoot.isLight ? "#334155" : "#1E293B"
                            border.width: 0.8
                        }

                        // Tactile Brushed Aluminum Slider Cap (Top=+8%, Mid=0%, Bot=-8%)
                        Rectangle {
                            id: pitchCap
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.max(20, pitchFaderControl.width * 0.56)
                            height: 15
                            radius: 3
                            readonly property real normPos: Math.max(0.0, Math.min(1.0, 1.0 - ((deckRoot.pitchPercent + 8.0) / 16.0)))
                            y: normPos * Math.max(1, pitchSlotArea.height - height)
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#E2E8F0" }
                                GradientStop { position: 0.5; color: "#94A3B8" }
                                GradientStop { position: 1.0; color: "#475569" }
                            }
                            border.color: (pitchDragMa.containsMouse || pitchDragMa.pressed) ? deckRoot.accentCol : "#0F172A"
                            border.width: 1

                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width - 4
                                height: 1.6
                                color: pitchFaderControl.isQuartzLocked ? "#22C55E" : "#0F172A"
                            }
                        }

                        MouseArea {
                            id: pitchDragMa
                            anchors.fill: parent
                            anchors.margins: -4
                            hoverEnabled: true
                            cursorShape: Qt.SizeVerCursor
                            function applyPitchAtY(my) {
                                if (!deckRoot.musicLoader) return
                                var h = Math.max(1, pitchSlotArea.height)
                                var localY = my - 4
                                var norm = Math.max(0.0, Math.min(1.0, 1.0 - (localY / h)))
                                var pct = (norm * 16.0) - 8.0
                                // Subtle 0% magnetic center detent snap
                                if (Math.abs(pct) < 0.35) pct = 0.0
                                var rate = 1.0 + (pct / 100.0)
                                deckRoot.musicLoader.setPlaybackRate(rate)
                            }
                            onPressed: (mouse) => applyPitchAtY(mouse.y)
                            onPositionChanged: (mouse) => { if (pressed) applyPitchAtY(mouse.y) }
                            onDoubleClicked: {
                                if (deckRoot.musicLoader) deckRoot.musicLoader.setPlaybackRate(1.0)
                            }
                        }
                    }

                    Text {
                        id: pitchBotLabel
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "PITCH ±8%"
                        color: deckRoot.isLight ? "#475569" : "#64748B"
                        font.family: "Cascadia Mono"
                        font.pixelSize: Math.max(7, Math.round(plinthFrame.u * 0.025))
                        font.bold: true
                    }
                }

                // Bottom-Left Audiophile START • STOP Brushed Switch + 33 / 45 Indicators
                RowLayout {
                    x: plinthFrame.u * 0.11
                    y: plinthFrame.height - height - plinthFrame.u * 0.075
                    spacing: 7

                    Rectangle {
                        id: deckStartStopBtn
                        Layout.preferredWidth: Math.max(44, plinthFrame.u * 0.22)
                        Layout.preferredHeight: Math.max(23, plinthFrame.u * 0.115)
                        radius: 5
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop {
                                position: 0.0
                                color: deckRoot.isLight
                                       ? (deckStartMa.containsMouse ? "#FFFFFF" : "#FAF8F3")
                                       : (deckStartMa.containsMouse ? "#475569" : "#2D3648")
                            }
                            GradientStop {
                                position: 1.0
                                color: deckRoot.isLight ? "#E6E0D3" : "#151B28"
                            }
                        }
                        border.color: deckStartMa.containsMouse
                                      ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                                      : (deckRoot.isDeckActive ? deckRoot.accentCol : (deckRoot.isLight ? "#450F172A" : "#475569"))
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            Rectangle {
                                width: 4; height: 8; radius: 2
                                anchors.verticalCenter: parent.verticalCenter
                                color: deckRoot.isDeckActive ? deckRoot.accentCol : "#64748B"
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: deckRoot.isWaitingForNeedle ? "CUE.." : "PLAY"
                                color: deckRoot.isLight ? "#0F172A" : (deckRoot.isDeckActive ? "#F8FAFC" : "#CBD5E1")
                                font.family: "Cascadia Mono"
                                font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.034))
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: deckStartMa
                            anchors.fill: parent
                            anchors.margins: -2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (deckRoot.musicLoader) deckRoot.musicLoader.playPauseToggle()
                            }
                        }
                    }

                    // Interactive 33.3 / 45 RPM Speed Selector Pill
                    Rectangle {
                        Layout.preferredHeight: Math.max(23, plinthFrame.u * 0.115)
                        Layout.preferredWidth: speedTxt.implicitWidth + 14
                        radius: 5
                        color: deckRoot.isLight
                               ? (speedPillMa.containsMouse ? "#FFFFFF" : "#F7F4EE")
                               : (speedPillMa.containsMouse ? "#1E293B" : "#0B0F1A")
                        border.color: speedPillMa.containsMouse
                                      ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                                      : (deckRoot.rpm45Mode ? deckRoot.accentCol : (deckRoot.isLight ? "#450F172A" : "#28354D"))
                        border.width: 1
                        Text {
                            id: speedTxt
                            anchors.centerIn: parent
                            text: deckRoot.rpm45Mode ? "45 RPM" : "33.3"
                            color: deckRoot.isLight
                                   ? ((deckRoot.isPlaying || deckRoot.rpm45Mode) ? "#C2410C" : "#334155")
                                   : ((deckRoot.isPlaying || deckRoot.rpm45Mode) ? deckRoot.accentCol : "#CBD5E1")
                            font.family: "Cascadia Mono"
                            font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.034))
                            font.bold: true
                        }
                        MouseArea {
                            id: speedPillMa
                            anchors.fill: parent
                            anchors.margins: -2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (deckRoot.musicLoader && deckRoot.musicLoader.dspEngine) {
                                    deckRoot.musicLoader.dspEngine.rpm45Mode = !deckRoot.musicLoader.dspEngine.rpm45Mode
                                }
                            }
                        }
                    }

                    // Instant Phono Cartridge Selector Pill (MM 2M Red / MC Shibata / Concorde Club)
                    Rectangle {
                        Layout.preferredHeight: Math.max(23, plinthFrame.u * 0.115)
                        Layout.preferredWidth: cartPillRow.implicitWidth + 14
                        radius: 5
                        color: deckRoot.isLight
                               ? (cartPillMa.containsMouse ? "#FFFFFF" : "#F7F4EE")
                               : (cartPillMa.containsMouse ? "#1E293B" : "#0B0F1A")
                        border.color: cartPillMa.containsMouse
                                      ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                                      : deckRoot.cartridgeBadgeCol()
                        border.width: 1
                        Row {
                            id: cartPillRow
                            anchors.centerIn: parent
                            spacing: 5
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6
                                height: 6
                                radius: 3
                                color: deckRoot.cartridgeBadgeCol()
                            }
                            Text {
                                id: cartTxt
                                anchors.verticalCenter: parent.verticalCenter
                                text: deckRoot.cartridgeShortNames[Math.max(0, Math.min(3, deckRoot.cartridgeType))]
                                color: deckRoot.cartridgeBadgeCol()
                                font.family: "Cascadia Mono"
                                font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.033))
                                font.bold: true
                            }
                        }
                        MouseArea {
                            id: cartPillMa
                            anchors.fill: parent
                            anchors.margins: -2
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (deckRoot.musicLoader && deckRoot.musicLoader.dspEngine) {
                                    deckRoot.musicLoader.dspEngine.cycleCartridgeMode()
                                }
                            }
                        }
                    }
                }
            }

            // 2. SPINNING MACHINED PLATTER + 3-ROW STROBE DOTS + PRESSED 180G VINYL LP
            Item {
                id: platterAssembly
                z: 4
                x: plinthFrame.cx - plinthFrame.rPlatter
                y: plinthFrame.cy - plinthFrame.rPlatter
                width: plinthFrame.rPlatter * 2.0
                height: width

                // Machined Platter Rotor with True Rotating 3-Row Strobe Dots
                Item {
                    id: platterRotor
                    anchors.fill: parent
                    rotation: deckRoot.vinylRotation

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#1A2233" }
                            GradientStop { position: 0.5; color: "#283246" }
                            GradientStop { position: 1.0; color: "#121826" }
                        }
                        border.color: "#4564748B"
                        border.width: 1.2
                    }

                    // 3-Row Technics Strobe Dot Canvas (Painted ONCE on resize/theme, rotated on GPU at 60/120fps)
                    Canvas {
                        id: strobeDotsCanvas
                        anchors.fill: parent
                        renderStrategy: Canvas.Cooperative
                        property bool _paintedOnce: false
                        Timer {
                            id: strobeResizeTimer
                            interval: 75
                            repeat: false
                            onTriggered: if (strobeDotsCanvas.width >= 40) { strobeDotsCanvas._paintedOnce = true; strobeDotsCanvas.requestPaint() }
                        }
                        function _schedulePaint() {
                            if (width < 40) return
                            if (!_paintedOnce) { _paintedOnce = true; requestPaint() }
                            else strobeResizeTimer.restart()
                        }
                        Component.onCompleted: _schedulePaint()
                        onWidthChanged: _schedulePaint()
                        Connections {
                            target: deckRoot
                            function onAccentColChanged() { strobeDotsCanvas.requestPaint() }
                        }
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            if (width < 40) return
                            var cx = width / 2
                            var cy = height / 2
                            var rMax = width / 2

                            // Dark beveled strobe track channel
                            ctx.beginPath()
                            ctx.arc(cx, cy, rMax * 0.945, 0, Math.PI * 2)
                            ctx.strokeStyle = "#080B12"
                            ctx.lineWidth = rMax * 0.085
                            ctx.stroke()

                            // 3 Concentric Precision Strobe Dot Rows
                            var rows = [
                                { r: rMax * 0.970, n: 90, sz: Math.max(1.0, rMax * 0.0085), col: "#8594A3B8" },
                                { r: rMax * 0.945, n: 72, sz: Math.max(1.5, rMax * 0.0130), col: "#FFE2E8F0" },
                                { r: rMax * 0.920, n: 90, sz: Math.max(1.0, rMax * 0.0085), col: "#7094A3B8" }
                            ]
                            for (var k = 0; k < rows.length; k++) {
                                var row = rows[k]
                                ctx.fillStyle = row.col
                                for (var i = 0; i < row.n; i++) {
                                    var a = (i / row.n) * Math.PI * 2.0
                                    var dx = cx + Math.cos(a) * row.r
                                    var dy = cy + Math.sin(a) * row.r
                                    ctx.beginPath()
                                    ctx.arc(dx, dy, row.sz, 0, Math.PI * 2)
                                    ctx.fill()
                                }
                            }
                        }
                    }

                    // Custom Platter Slipmat Texture Canvas (FELT / CORK / CRIMSON SUEDE)
                    Canvas {
                        id: slipMatCanvas
                        anchors.centerIn: parent
                        width: plinthFrame.rPlatter * 2.0 * 0.892
                        height: width
                        renderStrategy: Canvas.Cooperative
                        property bool _paintedOnce: false
                        Timer {
                            id: slipMatResizeTimer
                            interval: 75
                            repeat: false
                            onTriggered: if (slipMatCanvas.width >= 40) { slipMatCanvas._paintedOnce = true; slipMatCanvas.requestPaint() }
                        }
                        function _schedulePaint() {
                            if (width < 40) return
                            if (!_paintedOnce) { _paintedOnce = true; requestPaint() }
                            else slipMatResizeTimer.restart()
                        }
                        Component.onCompleted: _schedulePaint()
                        onWidthChanged: _schedulePaint()
                        Connections {
                            target: deckRoot
                            function onSlipmatTypeChanged() { slipMatCanvas.requestPaint() }
                            function onAccentColChanged() { slipMatCanvas.requestPaint() }
                        }
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            if (width < 40) return
                            var cx = width / 2
                            var cy = height / 2
                            var rM = width / 2

                            var g = ctx.createRadialGradient(cx, cy, rM * 0.12, cx, cy, rM)
                            if (deckRoot.slipmatType === 1) {
                                // Natural Warm Cork Mat
                                g.addColorStop(0.0, "#8B633C")
                                g.addColorStop(0.65, "#74502E")
                                g.addColorStop(1.0, "#4F351C")
                            } else if (deckRoot.slipmatType === 2) {
                                // Crimson Studio Suede Mat
                                g.addColorStop(0.0, "#7F1D1D")
                                g.addColorStop(0.68, "#5B1218")
                                g.addColorStop(1.0, "#38090D")
                            } else {
                                // Technics Matte Charcoal Felt
                                g.addColorStop(0.0, "#121722")
                                g.addColorStop(0.70, "#0C1018")
                                g.addColorStop(1.0, "#07090E")
                            }
                            ctx.fillStyle = g
                            ctx.beginPath()
                            ctx.arc(cx, cy, rM - 1, 0, Math.PI * 2)
                            ctx.fill()

                            // Organic surface texture granules (deterministic pattern so zero jitter)
                            if (deckRoot.slipmatType === 1) {
                                for (var k = 0; k < 220; k++) {
                                    var ang = (k * 2.39996)
                                    var rad = rM * (0.20 + 0.76 * ((k * 37 % 100) / 100.0))
                                    var px = cx + Math.cos(ang) * rad
                                    var py = cy + Math.sin(ang) * rad
                                    ctx.fillStyle = (k % 3 === 0) ? "rgba(255, 224, 178, 0.22)" : "rgba(42, 24, 10, 0.34)"
                                    ctx.fillRect(px, py, (k % 2) + 1.5, (k % 2) + 1.5)
                                }
                            } else {
                                // Subtle audiophile slipmat branding ring & fiber grain
                                ctx.strokeStyle = deckRoot.slipmatType === 2 ? "rgba(254, 202, 202, 0.20)" : "rgba(203, 213, 225, 0.14)"
                                ctx.lineWidth = 1.2
                                ctx.beginPath()
                                ctx.arc(cx, cy, rM * 0.54, 0, Math.PI * 2)
                                ctx.stroke()
                                ctx.beginPath()
                                ctx.arc(cx, cy, rM * 0.88, 0, Math.PI * 2)
                                ctx.stroke()
                            }
                        }
                    }

                    // Pressed 180g / Collector Translucent Vinyl Record Disc
                    Rectangle {
                        id: vinylDisc
                        anchors.centerIn: parent
                        width: plinthFrame.rVinyl * 2.0
                        height: width
                        radius: width / 2
                        color: {
                            if (deckRoot.vinylVariant === 1) return Qt.rgba(deckRoot.albumColor.r, deckRoot.albumColor.g, deckRoot.albumColor.b, 0.36)
                            if (deckRoot.vinylVariant === 2) return Qt.rgba(0.85, 0.46, 0.06, 0.34)
                            if (deckRoot.vinylVariant === 3) return Qt.rgba(0.80, 0.88, 0.96, 0.24)
                            return "#090B10"
                        }
                        border.color: deckRoot.vinylVariant > 0 ? "#60E2E8F0" : "#30CBD5E1"
                        border.width: 1.0

                        // Etched Concentric Track Grooves & Translucent Sheen Canvas
                        Canvas {
                            id: vinylGroovesCanvas
                            anchors.fill: parent
                            renderStrategy: Canvas.Cooperative
                            property bool _paintedOnce: false
                            Timer {
                                id: groovesResizeTimer
                                interval: 75
                                repeat: false
                                onTriggered: if (vinylGroovesCanvas.width >= 40) { vinylGroovesCanvas._paintedOnce = true; vinylGroovesCanvas.requestPaint() }
                            }
                            function _schedulePaint() {
                                if (width < 40) return
                                if (!_paintedOnce) { _paintedOnce = true; requestPaint() }
                                else groovesResizeTimer.restart()
                            }
                            Component.onCompleted: _schedulePaint()
                            onWidthChanged: _schedulePaint()
                            Connections {
                                target: deckRoot
                                function onVinylVariantChanged() { vinylGroovesCanvas.requestPaint() }
                                function onAlbumColorChanged() { if (deckRoot.vinylVariant === 1) vinylGroovesCanvas.requestPaint() }
                            }
                            onPaint: {
                                var ctx = getContext("2d")
                                ctx.clearRect(0, 0, width, height)
                                if (width < 40) return
                                var cx = width / 2
                                var cy = height / 2
                                var rDisc = width / 2

                                // Base polycarbonate sheen gradient per collector pressing
                                var grad = ctx.createRadialGradient(cx, cy, rDisc * 0.32, cx, cy, rDisc)
                                if (deckRoot.vinylVariant === 1) {
                                    var ac = deckRoot.albumColor
                                    var r0 = Math.round(ac.r * 140), g0 = Math.round(ac.g * 140), b0 = Math.round(ac.b * 140)
                                    var r1 = Math.round(ac.r * 200), g1 = Math.round(ac.g * 200), b1 = Math.round(ac.b * 200)
                                    var r2 = Math.round(ac.r * 120), g2 = Math.round(ac.g * 120), b2 = Math.round(ac.b * 120)
                                    grad.addColorStop(0.0, "rgba(" + r0 + "," + g0 + "," + b0 + ",0.65)")
                                    grad.addColorStop(0.55, "rgba(" + r1 + "," + g1 + "," + b1 + ",0.54)")
                                    grad.addColorStop(1.0, "rgba(" + r2 + "," + g2 + "," + b2 + ",0.72)")
                                } else if (deckRoot.vinylVariant === 2) {
                                    grad.addColorStop(0.0, "rgba(180, 83, 9, 0.68)")
                                    grad.addColorStop(0.55, "rgba(217, 119, 6, 0.52)")
                                    grad.addColorStop(1.0, "rgba(120, 53, 15, 0.74)")
                                } else if (deckRoot.vinylVariant === 3) {
                                    grad.addColorStop(0.0, "rgba(226, 232, 240, 0.46)")
                                    grad.addColorStop(0.60, "rgba(148, 163, 184, 0.34)")
                                    grad.addColorStop(1.0, "rgba(203, 213, 225, 0.52)")
                                } else {
                                    grad.addColorStop(0.0, "#0A0D14")
                                    grad.addColorStop(0.42, "#0E121B")
                                    grad.addColorStop(0.75, "#0B0E16")
                                    grad.addColorStop(0.97, "#111622")
                                    grad.addColorStop(1.0, "#07090E")
                                }
                                ctx.fillStyle = grad
                                ctx.beginPath()
                                ctx.arc(cx, cy, rDisc - 1, 0, Math.PI * 2)
                                ctx.fill()

                                // Playable micro-grooves + 3 natural album track gap rings
                                var rStart = rDisc * (plinthFrame.rGrooveInner / plinthFrame.rVinyl)
                                var rEnd = rDisc * (plinthFrame.rGrooveOuter / plinthFrame.rVinyl)
                                var grooveCount = 46
                                var isTrans = deckRoot.vinylVariant > 0
                                for (var g = 0; g <= grooveCount; g++) {
                                    var t = g / grooveCount
                                    var rg = rStart + t * (rEnd - rStart)
                                    var isGap = (g === 13 || g === 27 || g === 39)
                                    var isLeadIn = (g === grooveCount)
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, rg, 0, Math.PI * 2)
                                    if (isGap || isLeadIn) {
                                        ctx.strokeStyle = isTrans ? "rgba(255, 255, 255, 0.24)" : "rgba(255, 255, 255, 0.14)"
                                        ctx.lineWidth = 1.25
                                    } else {
                                        ctx.strokeStyle = (g % 2 === 0)
                                                          ? (isTrans ? "rgba(255, 255, 255, 0.085)" : "rgba(255, 255, 255, 0.048)")
                                                          : (isTrans ? "rgba(255, 255, 255, 0.036)" : "rgba(255, 255, 255, 0.022)")
                                        ctx.lineWidth = 0.75
                                    }
                                    ctx.stroke()
                                }

                                // Smooth Glossy Run-Out Deadwax Collar around Center Label
                                var rLabelEdge = rDisc * (plinthFrame.rLabel / plinthFrame.rVinyl)
                                ctx.beginPath()
                                ctx.arc(cx, cy, (rStart + rLabelEdge) * 0.5, 0, Math.PI * 2)
                                ctx.strokeStyle = "rgba(255, 255, 255, 0.085)"
                                ctx.lineWidth = (rStart - rLabelEdge) * 0.65
                                ctx.stroke()
                            }
                        }

                        // Center Circular Album Paper Label & CNC Spindle Pin
                        Rectangle {
                            id: centerLabelContainer
                            anchors.centerIn: parent
                            width: plinthFrame.rLabel * 2.0
                            height: width
                            radius: width / 2
                            color: "#0F172A"
                            border.color: deckRoot.accentCol
                            border.width: 1.6

                            CrossfadeArt {
                                id: vinylCenterArt
                                anchors.fill: parent
                                anchors.margins: 2
                                circular: true
                                pixmap: deckRoot.musicLoader ? deckRoot.musicLoader.albumArt : null
                            }

                            // Center Paper Rim Highlight Ring
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.24
                                height: width
                                radius: width / 2
                                color: "#28000000"
                                border.color: "#30FFFFFF"
                                border.width: 0.8
                            }

                            // Brushed Stainless Steel Center Spindle Pin
                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.max(9, parent.width * 0.115)
                                height: width
                                radius: width / 2
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "#FFFFFF" }
                                    GradientStop { position: 0.45; color: "#94A3B8" }
                                    GradientStop { position: 1.0; color: "#1E293B" }
                                }
                                border.color: "#020617"
                                border.width: 1.4
                            }
                        }
                    }
                }

                // Overhead Anisotropic Vinyl Lacquer Reflection (Breathes subtly with rotational wobble)
                Canvas {
                    id: vinylSpecularCanvas
                    anchors.centerIn: parent
                    width: plinthFrame.rVinyl * 2.0
                    height: width
                    rotation: deckRoot.isPlaying ? (Math.sin(deckRoot.vinylRotation * 0.05) * 3.2 + deckRoot.trebleEnergy * 3.8) : 0.0
                    renderStrategy: Canvas.Cooperative
                    property bool _paintedOnce: false
                    Timer {
                        id: specularResizeTimer
                        interval: 75
                        repeat: false
                        onTriggered: if (vinylSpecularCanvas.width >= 40) { vinylSpecularCanvas._paintedOnce = true; vinylSpecularCanvas.requestPaint() }
                    }
                    function _schedulePaint() {
                        if (width < 40) return
                        if (!_paintedOnce) { _paintedOnce = true; requestPaint() }
                        else specularResizeTimer.restart()
                    }
                    Component.onCompleted: _schedulePaint()
                    onWidthChanged: _schedulePaint()
                    onPaint: {
                        var ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        if (width < 40) return
                        var cx = width / 2
                        var cy = height / 2
                        var rOut = width * 0.495
                        var rIn = width * (plinthFrame.rLabel / plinthFrame.rVinyl)

                        function drawBeam(angCenterDeg, spreadDeg, peakAlpha) {
                            var a0 = (angCenterDeg - spreadDeg) * Math.PI / 180.0
                            var a1 = (angCenterDeg + spreadDeg) * Math.PI / 180.0
                            var grad = ctx.createRadialGradient(cx, cy, rIn, cx, cy, rOut)
                            grad.addColorStop(0.0, "rgba(255,255,255," + (peakAlpha * 0.45) + ")")
                            grad.addColorStop(0.55, "rgba(255,255,255," + peakAlpha + ")")
                            grad.addColorStop(1.0, "rgba(255,255,255,0.02)")
                            ctx.fillStyle = grad
                            ctx.beginPath()
                            ctx.arc(cx, cy, rOut, a0, a1)
                            ctx.arc(cx, cy, rIn, a1, a0, true)
                            ctx.closePath()
                            ctx.fill()
                        }
                        drawBeam(-38, 19, 0.14)
                        drawBeam(142, 17, 0.10)
                    }
                }

                // Manual Groove Target Guide Ring + Radial Hover/Drag Track Indicator
                Rectangle {
                    visible: deckRoot.isDraggingTonearm || deckRoot.isHeadshellHovered
                    anchors.centerIn: parent
                    width: plinthFrame.grooveRadius * 2.0
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.color: deckRoot.cartridgeTintCol()
                    border.width: deckRoot.isDraggingTonearm ? 1.8 : 1.15
                    opacity: deckRoot.isDraggingTonearm ? 0.85 : 0.42
                }

                // Native C++ Circular Containment Mask strictly matching playable vinyl disc (rVinyl)
                CircleHitMask {
                    id: vinylCircleMask
                    diameter: vinylMouseArea.width
                }

                Timer {
                    id: vinylBrakeHoldTimer
                    interval: 150
                    repeat: false
                    onTriggered: {
                        if (vinylMouseArea.pressed && !vinylMouseArea.scratchEngaged) {
                            vinylMouseArea.scratchEngaged = true
                            deckRoot.scratchStarted()
                        }
                    }
                }

                // Touch / Mouse Scratch Platter Interaction (Circular Mask + Intentional Drag/Hold Guard)
                MouseArea {
                    id: vinylMouseArea
                    anchors.centerIn: parent
                    width: plinthFrame.rVinyl * 2.0
                    height: width
                    containmentMask: vinylCircleMask
                    hoverEnabled: true
                    cursorShape: deckRoot.isDraggingVinyl ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                    property real lastMouseAngle: 0
                    property real lastDragTime: 0
                    property real totalDeltaDeg: 0
                    property real pressX: 0
                    property real pressY: 0
                    property bool scratchEngaged: false

                    function calcAngle(mx, my) {
                        var dx = mx - width / 2
                        var dy = my - height / 2
                        return Math.atan2(dy, dx) * 180.0 / Math.PI
                    }

                    onPressed: (mouse) => {
                        pressX = mouse.x
                        pressY = mouse.y
                        lastMouseAngle = calcAngle(mouse.x, mouse.y)
                        lastDragTime = Date.now()
                        totalDeltaDeg = 0
                        scratchEngaged = false
                        vinylBrakeHoldTimer.restart()
                    }
                    onPositionChanged: (mouse) => {
                        if (!pressed) return
                        if (!scratchEngaged) {
                            if (Math.hypot(mouse.x - pressX, mouse.y - pressY) < 3.0) return
                            scratchEngaged = true
                            vinylBrakeHoldTimer.stop()
                            deckRoot.scratchStarted()
                        }
                        var now = Date.now()
                        var dt = Math.max(0.008, (now - lastDragTime) / 1000.0)
                        lastDragTime = now
                        var currentAngle = calcAngle(mouse.x, mouse.y)
                        var delta = currentAngle - lastMouseAngle
                        if (delta > 180) delta -= 360
                        if (delta < -180) delta += 360
                        lastMouseAngle = currentAngle
                        totalDeltaDeg += delta
                        var nextRot = (deckRoot.vinylRotation + delta) % 360.0
                        if (nextRot < 0) nextRot += 360.0
                        deckRoot.scratchMoved(delta, dt, nextRot)
                    }
                    onReleased: {
                        vinylBrakeHoldTimer.stop()
                        if (scratchEngaged) deckRoot.scratchEnded(totalDeltaDeg)
                        scratchEngaged = false
                    }
                    onCanceled: {
                        vinylBrakeHoldTimer.stop()
                        if (scratchEngaged) deckRoot.scratchEnded(totalDeltaDeg)
                        scratchEngaged = false
                    }
                }
            }

            // 3. BOTTOM-LEFT STROBE PITCH ILLUMINATOR TOWER, LIGHT BEAM & OPTICAL STROBE LOCK DOTS
            Repeater {
                // Optical strobe beads illuminated strictly within the bottom-left lamp cone (141.3 deg sector)
                // Locked steady at 0.0% Quartz Lock; creep forward/backward when pitched or coasting!
                model: 7
                Rectangle {
                    required property int index
                    visible: !deckRoot.isCompact && (deckRoot.isDeckActive || deckRoot.currentRpm > 0.25)
                    readonly property real relIdx: (index - 3) + deckRoot.opticalStrobePhase
                    readonly property real wrappedOffset: relIdx > 3.5 ? (relIdx - 7.0) : (relIdx < -3.5 ? (relIdx + 7.0) : relIdx)
                    readonly property real angRad: (141.3 + wrappedOffset * 5.0) * Math.PI / 180.0
                    readonly property real dotR: plinthFrame.rPlatter * 0.945
                    readonly property real falloff: Math.max(0.0, 1.0 - Math.abs(wrappedOffset) / 3.4)
                    width: Math.max(3.5, plinthFrame.rPlatter * 0.030)
                    height: width
                    radius: width / 2
                    x: plinthFrame.cx + Math.cos(angRad) * dotR - width / 2
                    y: plinthFrame.cy + Math.sin(angRad) * dotR - height / 2
                    color: Math.abs(deckRoot.pitchPercent) < 0.15 ? "#E0F2FE" : deckRoot.accentCol
                    opacity: falloff * (0.65 + 0.35 * deckRoot.bassEnergy)
                    z: 8
                }
            }

            Item {
                id: strobeTower
                x: plinthFrame.cx - plinthFrame.u * 0.85 - width / 2
                y: plinthFrame.cy + plinthFrame.u * 0.68 - height / 2
                width: plinthFrame.u * 0.14
                height: plinthFrame.u * 0.16
                rotation: 52

                // Localized Feathered Strobe LED Glow strictly illuminating the 3-row Strobe Dots rim
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: -4
                    width: plinthFrame.u * 0.28
                    height: plinthFrame.u * 0.24
                    opacity: deckRoot.isDeckActive ? (0.48 + 0.16 * deckRoot.bassEnergy) : 0.12
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    Shape {
                        id: strobeOuterCone
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: Qt.rgba(deckRoot.accentCol.r, deckRoot.accentCol.g, deckRoot.accentCol.b, 0.22)
                            strokeColor: "transparent"
                            startX: strobeOuterCone.width * 0.44; startY: strobeOuterCone.height
                            PathLine { x: strobeOuterCone.width * 0.06; y: strobeOuterCone.height * 0.08 }
                            PathLine { x: strobeOuterCone.width * 0.94; y: strobeOuterCone.height * 0.08 }
                            PathLine { x: strobeOuterCone.width * 0.56; y: strobeOuterCone.height }
                        }
                    }

                    Shape {
                        id: strobeCoreCone
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            fillColor: Qt.rgba(deckRoot.accentCol.r, deckRoot.accentCol.g, deckRoot.accentCol.b, 0.34)
                            strokeColor: "transparent"
                            startX: strobeCoreCone.width * 0.46; startY: strobeCoreCone.height
                            PathLine { x: strobeCoreCone.width * 0.26; y: strobeCoreCone.height * 0.22 }
                            PathLine { x: strobeCoreCone.width * 0.74; y: strobeCoreCone.height * 0.22 }
                            PathLine { x: strobeCoreCone.width * 0.54; y: strobeCoreCone.height }
                        }
                    }
                }

                // Brushed Gunmetal Strobe Prism Housing
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.78
                    height: parent.height * 0.64
                    radius: 4
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#334155" }
                        GradientStop { position: 1.0; color: "#0F172A" }
                    }
                    border.color: "#475569"
                    border.width: 1

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        anchors.topMargin: 2
                        width: parent.width * 0.55
                        height: 3
                        radius: 1.5
                        color: deckRoot.isDeckActive ? deckRoot.accentCol : "#475569"
                    }
                }
            }

            // Dedicated Top-Right Hardware Tonearm Auto-Return ON/OFF Pill (aligned cleanly with Pitch column & top row)
            Rectangle {
                id: armRestTogglePill
                visible: !deckRoot.isCompact
                z: 24
                readonly property bool armOffRest: deckRoot.armParkBlend < 0.85
                x: pitchFaderControl.x + pitchFaderControl.width - width
                y: plinthFrame.u * 0.062
                width: armRestBadgeRow.implicitWidth + 12
                height: Math.max(22, plinthFrame.u * 0.096)
                radius: 5
                color: deckRoot.isLight
                       ? (armRestBadgeMa.containsMouse ? "#FFFFFF" : "#F7F4EE")
                       : (armRestBadgeMa.containsMouse ? "#1E293B" : "#0B0F1A")
                border.color: (armRestBadgeMa.containsMouse || restHover.containsMouse)
                              ? (deckRoot.isLight ? "#0F172A" : "#F8FAFC")
                              : (armOffRest ? deckRoot.accentCol : (deckRoot.isLight ? "#380F172A" : "#28354D"))
                border.width: 1

                Row {
                    id: armRestBadgeRow
                    anchors.centerIn: parent
                    spacing: 4
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 5; height: 5; radius: 2.5
                        color: deckRoot.isWaitingForNeedle ? "#FBBF24" : (armRestTogglePill.armOffRest ? deckRoot.accentCol : "#475569")
                    }
                    Text {
                        id: armRestBadgeTxt
                        anchors.verticalCenter: parent.verticalCenter
                        text: deckRoot.isWaitingForNeedle ? "CUEING" : (armRestTogglePill.armOffRest ? "ARM ON" : "PARK")
                        color: deckRoot.isLight
                               ? (armRestTogglePill.armOffRest ? "#0F172A" : "#334155")
                               : (armRestTogglePill.armOffRest ? "#F8FAFC" : "#94A3B8")
                        font.family: "Cascadia Mono"
                        font.pixelSize: Math.max(8, Math.round(plinthFrame.u * 0.031))
                        font.bold: true
                    }
                }

                MouseArea {
                    id: armRestBadgeMa
                    anchors.fill: parent
                    anchors.margins: -3
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: deckRoot.requestTogglePark()
                }
            }

            // 4. STATIC ARMBOARD CONTROLS: TONEARM REST POST, CUEING BAR, ANTI-SKATE, CUE LEVER

            // 4A. Tonearm Rest Pedestal & Locking C-Clasp
            Item {
                id: tonearmRestPost
                z: 24
                x: plinthFrame.restPostX - width / 2
                y: plinthFrame.restPostY - height / 2
                width: plinthFrame.u * 0.14
                height: plinthFrame.u * 0.14
                rotation: plinthFrame.restAngleDeg - 90

                // Circular Mounting Flange
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.82
                    height: width
                    radius: width / 2
                    color: "#0D121D"
                    border.color: restHover.containsMouse ? deckRoot.accentCol : "#334155"
                    border.width: 1.2
                }

                // U-Shaped Rubberized Cradle Saddle
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.62
                    height: parent.height * 0.42
                    radius: 3
                    color: "#1E293B"
                    border.color: (deckRoot.armParkBlend > 0.85) ? deckRoot.accentCol : "#64748B"
                    border.width: 1.1
                }

                MouseArea {
                    id: restHover
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: deckRoot.requestTogglePark()
                }
            }

            // 4B. Curved Silicone-Damped Cueing Lift Rail (Physically cradles underside of S-Arm!)
            Shape {
                id: cueLiftBarShape
                readonly property real barR: plinthFrame.u * 0.225
                x: plinthFrame.pivotX - barR - 12
                y: plinthFrame.pivotY - barR - 12
                width: (barR + 12) * 2
                height: width
                preferredRendererType: Shape.CurveRenderer
                scale: 1.0 + 0.045 * deckRoot.armElevation
                opacity: 0.72 + 0.28 * deckRoot.armElevation

                // Drop Shadow under Cue Rail
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#66000000"
                    strokeWidth: 6.5
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: cueLiftBarShape.width / 2 + 2
                        centerY: cueLiftBarShape.height / 2 + 3
                        radiusX: cueLiftBarShape.barR
                        radiusY: cueLiftBarShape.barR
                        startAngle: 92
                        sweepAngle: 52
                    }
                }
                // Brushed Rubber-Capped Cue Lift Bar
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: (deckRoot.isDraggingTonearm || deckRoot.isHeadshellHovered)
                                 ? deckRoot.cartridgeTintCol()
                                 : ((deckRoot.armElevation > 0.2) ? "#CBD5E1" : "#64748B")
                    strokeWidth: 4.5
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: cueLiftBarShape.width / 2
                        centerY: cueLiftBarShape.height / 2
                        radiusX: cueLiftBarShape.barR
                        radiusY: cueLiftBarShape.barR
                        startAngle: 92
                        sweepAngle: 52
                    }
                }
            }

            // 4C. Knurled Rotary Anti-Skate Dial (on top-right Armboard)
            Item {
                x: plinthFrame.pivotX + plinthFrame.u * 0.175 - width / 2
                y: plinthFrame.pivotY + plinthFrame.u * 0.105 - height / 2
                width: plinthFrame.u * 0.13
                height: width

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#334155" }
                        GradientStop { position: 1.0; color: "#0F172A" }
                    }
                    border.color: "#475569"
                    border.width: 1
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * 0.62
                    height: width
                    radius: width / 2
                    rotation: 36 + deckRoot.cartridgeType * 18
                    color: "#1E293B"
                    border.color: "#94A3B8"
                    border.width: 0.9

                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 1.8
                        height: parent.height * 0.35
                        radius: 0.9
                        color: deckRoot.accentCol
                    }
                }
            }

            // 4D. Interactive Cueing Lever (CUE UP / DOWN switch right below Gimbal)
            Item {
                id: cueLeverControl
                z: 24
                x: plinthFrame.pivotX + plinthFrame.u * 0.18 - width / 2
                y: plinthFrame.pivotY + plinthFrame.u * 0.285 - height / 2
                width: plinthFrame.u * 0.14
                height: plinthFrame.u * 0.22

                // Vertical Slotted Lever Channel
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    width: 6
                    height: parent.height * 0.66
                    radius: 3
                    color: deckRoot.isLight ? "#1E293B" : "#05070C"
                    border.color: deckRoot.isLight ? "#475569" : "#334155"
                    border.width: 1
                }

                // Brushed Metal Toggle Knob (Locked 1:1 to physical silicone dashpot elevation)
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property real travelSpan: Math.max(4, parent.height * 0.66 - height - 4)
                    y: 2 + (1.0 - deckRoot.armElevation) * travelSpan
                    width: Math.max(12, parent.width * 0.64)
                    height: Math.max(8, parent.width * 0.36)
                    radius: 3
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#E2E8F0" }
                        GradientStop { position: 1.0; color: "#475569" }
                    }
                    border.color: (deckRoot.armElevation > 0.25) ? deckRoot.accentCol : "#1E293B"
                    border.width: 1
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    text: (deckRoot.armElevation > 0.25) ? "CUE ▲" : "CUE ▼"
                    color: deckRoot.isLight
                           ? (cueLeverMa.containsMouse ? "#0F172A" : ((deckRoot.armElevation > 0.25) ? "#C2410C" : "#334155"))
                           : (cueLeverMa.containsMouse ? "#F8FAFC" : ((deckRoot.armElevation > 0.25) ? deckRoot.accentCol : "#94A3B8"))
                    font.family: "Cascadia Mono"
                    font.pixelSize: Math.max(7, Math.round(plinthFrame.u * 0.030))
                    font.bold: true
                }

                MouseArea {
                    id: cueLeverMa
                    anchors.fill: parent
                    anchors.margins: -5
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: deckRoot.requestToggleCue()
                }
            }

            // 5. DYNAMIC REAL-TIME VECTOR SHADOW OF S-ARM + COUNTERWEIGHT + HEADSHELL
            // Separates & softens physically as needle elevates off platter
            Item {
                id: tonearmShadowLayer
                z: 12
                x: plinthFrame.pivotX + 2.5 + 16.0 * deckRoot.armElevation
                y: plinthFrame.pivotY + 3.5 + 22.0 * deckRoot.armElevation
                rotation: plinthFrame.effectiveArmAngle
                transformOrigin: Item.TopLeft
                visible: !deckRoot.isCompact

                readonly property real shadowCoreOpacity: 0.56 - 0.30 * deckRoot.armElevation
                readonly property real shadowPenumbraOpacity: 0.18 + 0.12 * deckRoot.armElevation

                // Counterweight Tail Shadow
                Rectangle {
                    x: -plinthFrame.u * 0.23
                    y: -plinthFrame.u * 0.044
                    width: plinthFrame.u * 0.145
                    height: plinthFrame.u * 0.088
                    radius: 4
                    color: Qt.rgba(0, 0, 0, tonearmShadowLayer.shadowCoreOpacity)
                }

                // Exact S-Curve Armtube Shadow (Dual Penumbra + Core passes)
                Shape {
                    id: sArmShadowShape
                    readonly property real originY: plinthFrame.effectiveLength * 0.25
                    x: 0
                    y: -originY
                    width: plinthFrame.effectiveLength
                    height: plinthFrame.effectiveLength * 0.42
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Qt.rgba(0, 0, 0, tonearmShadowLayer.shadowPenumbraOpacity)
                        strokeWidth: 7.5 + 6.5 * deckRoot.armElevation
                        capStyle: ShapePath.RoundCap
                        startX: 0
                        startY: sArmShadowShape.originY
                        PathCubic {
                            x: plinthFrame.bx
                            y: sArmShadowShape.originY + plinthFrame.by
                            control1X: plinthFrame.sCtrl1X
                            control1Y: sArmShadowShape.originY + plinthFrame.sCtrl1Y
                            control2X: plinthFrame.sCtrl2X
                            control2Y: sArmShadowShape.originY + plinthFrame.sCtrl2Y
                        }
                    }

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Qt.rgba(0, 0, 0, tonearmShadowLayer.shadowCoreOpacity)
                        strokeWidth: 4.5 - 1.0 * deckRoot.armElevation
                        capStyle: ShapePath.RoundCap
                        startX: 0
                        startY: sArmShadowShape.originY
                        PathCubic {
                            x: plinthFrame.bx
                            y: sArmShadowShape.originY + plinthFrame.by
                            control1X: plinthFrame.sCtrl1X
                            control1Y: sArmShadowShape.originY + plinthFrame.sCtrl1Y
                            control2X: plinthFrame.sCtrl2X
                            control2Y: sArmShadowShape.originY + plinthFrame.sCtrl2Y
                        }
                    }
                }

                // Angled Headshell / Concorde Spear Silhouette Shadow
                Rectangle {
                    readonly property bool isConcorde: deckRoot.cartridgeType === 3
                    x: plinthFrame.bx
                    y: plinthFrame.by - (isConcorde ? plinthFrame.u * 0.022 : plinthFrame.u * 0.042)
                    width: plinthFrame.headDist * (isConcorde ? 0.98 : 0.88)
                    height: plinthFrame.u * (isConcorde ? 0.044 : 0.084)
                    radius: isConcorde ? 9 : 4
                    rotation: plinthFrame.headOffsetDeg
                    transformOrigin: Item.Left
                    color: Qt.rgba(0, 0, 0, tonearmShadowLayer.shadowCoreOpacity * 0.92)
                }
            }

            // 6. CLASS-1 SEESAW S-SHAPED TONEARM & AUDIOPHILE CARTRIDGE ASSEMBLY
            Item {
                id: tonearmRoot
                z: 16
                x: plinthFrame.pivotX
                y: plinthFrame.pivotY
                rotation: plinthFrame.effectiveArmAngle
                transformOrigin: Item.TopLeft
                visible: !deckRoot.isCompact

                // Rotating U-Shaped Gimbal Yoke Housing (rotates horizontally with arm!)
                Rectangle {
                    x: -width / 2
                    y: -height / 2
                    width: plinthFrame.u * 0.145
                    height: plinthFrame.u * 0.195
                    radius: 5
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#2D3648" }
                        GradientStop { position: 0.5; color: "#141A26" }
                        GradientStop { position: 1.0; color: "#0B0F18" }
                    }
                    border.color: "#475569"
                    border.width: 1
                }

                // 6A. Rear Counterweight Tail (Moves OPPOSITE vertical direction as Class-1 Lever!)
                Item {
                    id: counterweightTail
                    x: 0
                    y: deckRoot.armElevation * 1.4
                    scale: 1.0 - 0.024 * deckRoot.armElevation
                    transformOrigin: Item.Left

                    // Rear Counterweight Stub Shaft
                    Rectangle {
                        x: -plinthFrame.u * 0.255
                        y: -plinthFrame.u * 0.011
                        width: plinthFrame.u * 0.255
                        height: plinthFrame.u * 0.022
                        radius: 2
                        color: "#64748B"
                    }

                    // Machined Counterweight Barrel + VTF Gauge Ring
                    Rectangle {
                        x: -plinthFrame.u * 0.225
                        y: -plinthFrame.u * 0.044
                        width: plinthFrame.u * 0.140
                        height: plinthFrame.u * 0.088
                        radius: 4
                        gradient: Gradient {
                            orientation: Gradient.Vertical
                            GradientStop { position: 0.0; color: "#CBD5E1" }
                            GradientStop { position: 0.35; color: "#64748B" }
                            GradientStop { position: 0.85; color: "#1E293B" }
                            GradientStop { position: 1.0; color: "#475569" }
                        }
                        border.color: "#0F172A"
                        border.width: 1

                        // VTF Calibrated Front Tracking-Force Ring
                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: 2
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.margins: 1
                            width: Math.max(4, parent.width * 0.22)
                            radius: 2
                            color: "#0F172A"
                            border.color: "#64748B"
                            border.width: 0.6

                            Column {
                                anchors.centerIn: parent
                                spacing: 2.2
                                Repeater {
                                    model: 4
                                    Rectangle { width: 3.5; height: 1.0; color: index === 1 ? deckRoot.accentCol : "#94A3B8" }
                                }
                            }
                        }
                    }
                }

                // 6B. Forward S-Arm Boom + SME Bayonet + Vented Headshell + Cartridge + Diamond Tip
                Item {
                    id: armFrontBoom
                    x: 0
                    y: -deckRoot.armElevation * 2.2 + deckRoot.touchdownBouncePx
                    scale: 1.0 + 0.056 * deckRoot.armElevation
                    transformOrigin: Item.Left

                    // True G1-Continuous S-Shaped Machined Anodized Wand
                    Shape {
                        id: sArmTubeShape
                        readonly property real originY: plinthFrame.effectiveLength * 0.25
                        x: 0
                        y: -originY
                        width: plinthFrame.effectiveLength
                        height: plinthFrame.effectiveLength * 0.42
                        preferredRendererType: Shape.CurveRenderer

                        // Outer Dark Metallic Barrel Rim
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: "#1E293B"
                            strokeWidth: Math.max(4.6, plinthFrame.u * 0.024)
                            capStyle: ShapePath.RoundCap
                            startX: 0
                            startY: sArmTubeShape.originY
                            PathCubic {
                                x: plinthFrame.bx
                                y: sArmTubeShape.originY + plinthFrame.by
                                control1X: plinthFrame.sCtrl1X
                                control1Y: sArmTubeShape.originY + plinthFrame.sCtrl1Y
                                control2X: plinthFrame.sCtrl2X
                                control2Y: sArmTubeShape.originY + plinthFrame.sCtrl2Y
                            }
                        }
                        // Mid Satin Brushed Aluminum Core
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: "#94A3B8"
                            strokeWidth: Math.max(3.2, plinthFrame.u * 0.017)
                            capStyle: ShapePath.RoundCap
                            startX: 0
                            startY: sArmTubeShape.originY
                            PathCubic {
                                x: plinthFrame.bx
                                y: sArmTubeShape.originY + plinthFrame.by
                                control1X: plinthFrame.sCtrl1X
                                control1Y: sArmTubeShape.originY + plinthFrame.sCtrl1Y
                                control2X: plinthFrame.sCtrl2X
                                control2Y: sArmTubeShape.originY + plinthFrame.sCtrl2Y
                            }
                        }
                        // Top Specular Machined Chrome Filament
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: "#F1F5F9"
                            strokeWidth: Math.max(1.0, plinthFrame.u * 0.0055)
                            capStyle: ShapePath.RoundCap
                            startX: 0
                            startY: sArmTubeShape.originY - 0.7
                            PathCubic {
                                x: plinthFrame.bx
                                y: sArmTubeShape.originY + plinthFrame.by - 0.7
                                control1X: plinthFrame.sCtrl1X
                                control1Y: sArmTubeShape.originY + plinthFrame.sCtrl1Y - 0.7
                                control2X: plinthFrame.sCtrl2X
                                control2Y: sArmTubeShape.originY + plinthFrame.sCtrl2Y - 0.7
                            }
                        }
                    }

                    // Coaxial SME Bayonet + Vented Magnesium Headshell + Top-Down Phono Cartridge
                    // Coordinate origin (0,0) = Bayonet Collar, front axis +X -> Stylus Diamond Tip AT (headDist, 0)
                    Item {
                        id: headshellAssembly
                        x: plinthFrame.bx
                        y: plinthFrame.by + deckRoot.cartSwapLiftPx
                        rotation: plinthFrame.headOffsetDeg
                        transformOrigin: Item.TopLeft

                        readonly property real hd: plinthFrame.headDist
                        readonly property real hw: Math.max(16, plinthFrame.u * 0.078)

                        // Pop-Up Target Illuminator: Feathered Soft Optical Cone (beat-reactive SL-1200 Target Light)
                        Item {
                            id: opticalSpotCone
                            readonly property color spotCol: deckRoot.cartridgeTintCol()
                            readonly property real beatGain: deckRoot.cartridgeType === 3 ? (0.76 + 0.24 * deckRoot.bassEnergy)
                                                          : (deckRoot.cartridgeType === 0 ? (0.48 + 0.16 * deckRoot.bassEnergy)
                                                                                          : (0.64 + 0.20 * deckRoot.bassEnergy))
                            x: headshellAssembly.hd * 0.88
                            y: -height / 2
                            width: headshellAssembly.hd * ((deckRoot.cartridgeType === 3 ? 1.05 : 0.88) + 0.18 * deckRoot.armElevation + 0.12 * deckRoot.bassEnergy)
                            height: headshellAssembly.hw * ((deckRoot.cartridgeType === 3 ? 1.48 : 1.25) + 0.65 * deckRoot.armElevation + 0.18 * deckRoot.bassEnergy)
                            opacity: (deckRoot.isDeckActive || deckRoot.isDraggingTonearm || deckRoot.isHeadshellHovered)
                                     ? Math.min(1.0, (1.0 - 0.42 * deckRoot.armElevation) * opticalSpotCone.beatGain * 1.28)
                                     : 0.0
                            Behavior on opacity { NumberAnimation { duration: 180 } }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 0
                                width: parent.width * 0.96
                                height: parent.height
                                radius: height / 2
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: Qt.alpha(opticalSpotCone.spotCol, 0.34) }
                                    GradientStop { position: 0.45; color: Qt.alpha(opticalSpotCone.spotCol, 0.12) }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: 0
                                width: parent.width * 0.58
                                height: parent.height * 0.46
                                radius: height / 2
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: Qt.rgba(1, 0.98, 0.92, 0.34) }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }
                        }

                        // SME Bayonet Locking Collar Nut
                        Rectangle {
                            x: -2
                            y: -plinthFrame.u * 0.020
                            width: Math.max(6, headshellAssembly.hd * 0.14)
                            height: plinthFrame.u * 0.040
                            radius: 2
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: deckRoot.cartridgeType === 3 ? "#38BDF8" : (deckRoot.cartridgeType === 0 ? deckRoot.cartridgeTintCol() : "#E2E8F0") }
                                GradientStop { position: 0.5; color: deckRoot.cartridgeType === 3 ? "#1E293B" : "#64748B" }
                                GradientStop { position: 1.0; color: "#0F172A" }
                            }
                            border.color: deckRoot.cartridgeType === 3 ? "#0284C7" : (deckRoot.cartridgeType === 0 ? deckRoot.cartridgeTintCol() : "#0F172A")
                            border.width: 0.8
                        }

                        // Curved Ergonomic Chrome Finger Lift Hook (Visible for discrete headshell cartridges)
                        Shape {
                            id: fingerLiftShape
                            visible: deckRoot.cartridgeType !== 3
                            x: headshellAssembly.hd * 0.40
                            y: -headshellAssembly.hw * 1.15
                            width: headshellAssembly.hd * 0.45
                            height: headshellAssembly.hw * 0.80
                            preferredRendererType: Shape.CurveRenderer

                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: headDragArea.containsMouse || deckRoot.isDraggingTonearm ? deckRoot.cartridgeTintCol() : "#CBD5E1"
                                strokeWidth: Math.max(2.0, plinthFrame.u * 0.011)
                                capStyle: ShapePath.RoundCap
                                startX: 0; startY: headshellAssembly.hw * 0.70
                                PathCubic {
                                    x: headshellAssembly.hd * 0.34; y: headshellAssembly.hw * 0.18
                                    control1X: headshellAssembly.hd * 0.04; control1Y: headshellAssembly.hw * 0.24
                                    control2X: headshellAssembly.hd * 0.22; control2Y: headshellAssembly.hw * 0.14
                                }
                            }
                        }

                        // Vented Headshell Carrier Plate (Adaptive Alloy for AUTO, Charcoal for WARM 2M, Brushed Silver for WIDE MC; hidden on Concorde)
                        Rectangle {
                            id: headshellPlate
                            visible: deckRoot.cartridgeType !== 3
                            x: headshellAssembly.hd * 0.10
                            y: -headshellAssembly.hw * 0.50
                            width: headshellAssembly.hd * 0.62
                            height: headshellAssembly.hw
                            radius: 3.5
                            gradient: Gradient {
                                orientation: Gradient.Vertical
                                GradientStop { position: 0.0; color: deckRoot.cartridgeType === 2 ? "#94A3B8" : (deckRoot.cartridgeType === 0 ? "#475569" : "#334155") }
                                GradientStop { position: 0.45; color: deckRoot.cartridgeType === 2 ? "#475569" : "#1E293B" }
                                GradientStop { position: 1.0; color: deckRoot.cartridgeType === 2 ? "#1E293B" : "#0B1120" }
                            }
                            border.color: (headDragArea.containsMouse || deckRoot.isDraggingTonearm || deckRoot.cartridgeType === 0)
                                          ? deckRoot.cartridgeTintCol()
                                          : (deckRoot.cartridgeType === 2 ? "#CBD5E1" : "#64748B")
                            border.width: 1.0

                            // Twin Weight-Reduction Vent Slots + Cartridge Mount Hex Bolts
                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                Repeater {
                                    model: 2
                                    Column {
                                        spacing: Math.max(2, headshellAssembly.hw * 0.20)
                                        Rectangle { width: headshellAssembly.hd * 0.14; height: 2.0; radius: 1; color: "#05070C" }
                                        Rectangle { width: headshellAssembly.hd * 0.14; height: 2.0; radius: 1; color: "#05070C" }
                                    }
                                }
                            }
                        }

                        // Phono Cartridge Body: Adaptive Album-Sync (0), Faceted 2M Red (1), Walnut-Gold MC Shibata (2)
                        Rectangle {
                            id: cartridgeBody
                            visible: deckRoot.cartridgeType !== 3
                            x: headshellAssembly.hd * 0.46
                            y: -headshellAssembly.hw * 0.34 + plinthFrame.cantileverJitterPx * 0.35
                            width: headshellAssembly.hd * 0.45
                            height: headshellAssembly.hw * 0.68
                            radius: (deckRoot.cartridgeType === 1) ? 1.5 : 3.0
                            color: (deckRoot.cartridgeType === 0) ? Qt.darker(deckRoot.albumColor, 1.35)
                                 : ((deckRoot.cartridgeType === 1) ? "#DC2626" : "#78350F")
                            border.color: (deckRoot.cartridgeType === 0) ? deckRoot.cartridgeTintCol()
                                        : ((deckRoot.cartridgeType === 1) ? "#FCA5A5" : "#FDE047")
                            border.width: 1.0
                            Behavior on color { ColorAnimation { duration: 450; easing.type: Easing.InOutQuad } }
                            Behavior on border.color { ColorAnimation { duration: 450; easing.type: Easing.InOutQuad } }

                            // Top Alignment Accent Stripe
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width * 0.62
                                height: (deckRoot.cartridgeType === 2 || deckRoot.cartridgeType === 0) ? 2.4 : 1.6
                                radius: 1
                                color: (deckRoot.cartridgeType === 2) ? "#FDE047"
                                     : ((deckRoot.cartridgeType === 0) ? deckRoot.cartridgeTintCol() : "#45FFFFFF")
                            }

                            // Chamfered Cartridge Front Beak Nose
                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: -2
                                anchors.verticalCenter: parent.verticalCenter
                                width: 4.5
                                height: parent.height * 0.54
                                radius: 1.5
                                color: (deckRoot.cartridgeType === 1) ? "#EF4444"
                                     : ((deckRoot.cartridgeType === 2) ? "#FACC15" : deckRoot.cartridgeTintCol())
                            }
                        }

                        // Integrated One-Piece Aerodynamic ORTOFON CONCORDE DJ Spear (Type 3 = CLUB)
                        Item {
                            id: concordeSpearBody
                            visible: deckRoot.cartridgeType === 3
                            x: headshellAssembly.hd * 0.08
                            y: -headshellAssembly.hw * 0.60 + plinthFrame.cantileverJitterPx * 0.30
                            width: headshellAssembly.hd * 0.85
                            height: headshellAssembly.hw * 1.20

                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer

                                // Tapered Futuristic DJ Fuselage Shell
                                ShapePath {
                                    fillColor: "#0F172A"
                                    strokeColor: (headDragArea.containsMouse || deckRoot.isDraggingTonearm) ? "#BAE6FD" : "#38BDF8"
                                    strokeWidth: 1.25
                                    joinStyle: ShapePath.RoundJoin
                                    startX: 0; startY: concordeSpearBody.height * 0.28
                                    PathLine { x: concordeSpearBody.width * 0.34; y: concordeSpearBody.height * 0.16 }
                                    PathLine { x: concordeSpearBody.width * 0.84; y: concordeSpearBody.height * 0.34 }
                                    PathLine { x: concordeSpearBody.width * 1.00; y: concordeSpearBody.height * 0.44 }
                                    PathLine { x: concordeSpearBody.width * 1.00; y: concordeSpearBody.height * 0.56 }
                                    PathLine { x: concordeSpearBody.width * 0.84; y: concordeSpearBody.height * 0.66 }
                                    PathLine { x: concordeSpearBody.width * 0.34; y: concordeSpearBody.height * 0.84 }
                                    PathLine { x: 0; y: concordeSpearBody.height * 0.72 }
                                    PathLine { x: 0; y: concordeSpearBody.height * 0.28 }
                                }

                                // Swept Wing Concorde DJ Finger Spur
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: (headDragArea.containsMouse || deckRoot.isDraggingTonearm) ? "#7DD3FC" : "#94A3B8"
                                    strokeWidth: 2.2
                                    capStyle: ShapePath.RoundCap
                                    startX: concordeSpearBody.width * 0.22; startY: concordeSpearBody.height * 0.22
                                    PathLine { x: concordeSpearBody.width * 0.46; y: 0 }
                                }
                            }

                            // Fluorescent Cyan Dorsal Tracking Ridge + Illuminated Snout Tip
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.width * 0.14
                                width: parent.width * 0.68
                                height: Math.max(2.0, parent.height * 0.16)
                                radius: height / 2
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: "#0284C7" }
                                    GradientStop { position: 0.7; color: "#38BDF8" }
                                    GradientStop { position: 1.0; color: "#BAE6FD" }
                                }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: parent.width * 0.86
                                width: Math.max(4.0, parent.width * 0.13)
                                height: Math.max(3.0, parent.height * 0.22)
                                radius: 1.5
                                color: "#7DD3FC"
                                border.color: "#E0F2FE"
                                border.width: 0.6
                            }
                        }

                        // True Top-Down Cantilever & Diamond Tip (Protrudes straight along groove axis to (hd, 0)!)
                        Rectangle {
                            id: stylusCantilever
                            x: headshellAssembly.hd * 0.89
                            y: -0.65 + plinthFrame.cantileverJitterPx
                            width: headshellAssembly.hd * 0.11
                            height: deckRoot.cartridgeType === 2 ? 1.0 : 1.35
                            radius: 0.65
                            color: deckRoot.cartridgeType === 2 ? "#FDE047"
                                 : (deckRoot.cartridgeType === 3 ? "#7DD3FC"
                                 : (deckRoot.cartridgeType === 0 ? deckRoot.cartridgeTintCol() : "#E2E8F0"))

                            // Micro Diamond Contact Point EXACTLY AT (hd, 0)
                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: -1.5
                                anchors.verticalCenter: parent.verticalCenter
                                width: 3.6
                                height: 3.6
                                radius: 1.8
                                color: (deckRoot.armElevation < 0.08 && deckRoot.isDeckActive) ? deckRoot.cartridgeTintCol() : "#F8FAFC"
                                border.color: "#0F172A"
                                border.width: 0.5
                            }
                        }

                        // Interactive Drag & Drop Headshell Area (Focused on headshell so neighboring controls stay crisp!)
                        MouseArea {
                            id: headDragArea
                            x: -2
                            y: -headshellAssembly.hw * 0.90
                            width: headshellAssembly.hd + (deckRoot.armParkBlend > 0.5 ? 4 : 10)
                            height: headshellAssembly.hw * 1.80
                            hoverEnabled: true
                            onContainsMouseChanged: deckRoot.isHeadshellHovered = containsMouse
                            cursorShape: deckRoot.isDraggingTonearm ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            z: 50

                            property real grabBiasR: 0.0
                            property real lastDragProgress: 0.0

                            function computeProgressFromMouse(mouse) {
                                var pt = headDragArea.mapToItem(plinthFrame, mouse.x, mouse.y)
                                var distRaw = Math.hypot(pt.x - plinthFrame.cx, pt.y - plinthFrame.cy) + grabBiasR
                                var distClamped = Math.max(plinthFrame.rGrooveInner, Math.min(plinthFrame.rGrooveOuter, distRaw))
                                return (plinthFrame.rGrooveOuter - distClamped) / (plinthFrame.rGrooveOuter - plinthFrame.rGrooveInner)
                            }

                            onPressed: (mouse) => {
                                var pt = headDragArea.mapToItem(plinthFrame, mouse.x, mouse.y)
                                var mouseR = Math.hypot(pt.x - plinthFrame.cx, pt.y - plinthFrame.cy)
                                grabBiasR = plinthFrame.grooveRadius - mouseR
                                if (deckRoot.armParkBlend > 0.5) grabBiasR = 0.0
                                lastDragProgress = deckRoot.armProgress
                                deckRoot.cueDragStarted()
                            }
                            onPositionChanged: (mouse) => {
                                if (!pressed) return
                                lastDragProgress = computeProgressFromMouse(mouse)
                                deckRoot.cueDragMoved(lastDragProgress)
                            }
                            onReleased: deckRoot.cueDragEnded(lastDragProgress)
                            onCanceled: deckRoot.cueDragEnded(lastDragProgress)
                        }
                    }
                }

                // Precision Gimbal Pivot Bridge Cap & Vertical Bearing Bolt (Sits on top at (0, 0))
                Rectangle {
                    x: -width / 2
                    y: -height / 2
                    width: plinthFrame.u * 0.125
                    height: width
                    radius: width / 2
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#475569" }
                        GradientStop { position: 0.5; color: "#1E293B" }
                        GradientStop { position: 1.0; color: "#090D16" }
                    }
                    border.color: "#64748B"
                    border.width: 1.2

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width * 0.44
                        height: width
                        radius: width / 2
                        color: "#CBD5E1"
                        border.color: "#0F172A"
                        border.width: 1
                    }
                }
            }

            // 6B. Diamond Stylus Groove Contact Micro-Glint (tinted per Phono Cartridge)
            Rectangle {
                id: needleGlint
                readonly property color glintCol: deckRoot.cartridgeTintCol()
                visible: plinthFrame.isTrackingLive
                x: plinthFrame.stylusX - width / 2
                y: plinthFrame.stylusY - height / 2
                width: Math.max(10, plinthFrame.u * (0.048 + 0.025 * deckRoot.trebleEnergy))
                height: width
                radius: width / 2
                color: Qt.alpha(glintCol, 0.28 + 0.28 * deckRoot.trebleEnergy)
                z: 19
                Rectangle {
                    anchors.centerIn: parent
                    width: 3.5; height: 3.5; radius: 1.75
                    color: "#FFFFFF"
                    opacity: 0.72 + 0.28 * deckRoot.trebleEnergy
                }
            }

            // 6C. Tactile Stylus Touchdown Concentric Ripple Ring
            Rectangle {
                id: touchdownRippleRing
                visible: deckRoot.touchdownRippleActive && !deckRoot.isCompact
                readonly property real maxD: Math.max(26, plinthFrame.u * 0.24)
                width: 8 + (maxD - 8) * deckRoot.touchdownRippleProgress
                height: width
                radius: width / 2
                x: plinthFrame.stylusX - width / 2
                y: plinthFrame.stylusY - height / 2
                color: "transparent"
                border.width: Math.max(1.0, 2.4 * (1.0 - deckRoot.touchdownRippleProgress))
                border.color: deckRoot.cartridgeTintCol()
                opacity: (1.0 - deckRoot.touchdownRippleProgress) * 0.88
                z: 19
            }

            // 7. FLOATING MANUAL CUE SEEK / HOVER GUIDE BADGE ABOVE STYLUS TIP
            Rectangle {
                visible: (deckRoot.isDraggingTonearm || deckRoot.isHeadshellHovered) && !deckRoot.isCompact
                x: Math.max(8, Math.min(plinthFrame.width - width - 8, plinthFrame.stylusX - width / 2))
                y: Math.max(8, plinthFrame.stylusY - height - 18)
                width: cueSeekTxt.implicitWidth + 16
                height: 24
                radius: 8
                color: "#EA090D18"
                border.color: deckRoot.isDraggingTonearm ? deckRoot.cartridgeTintCol() : "#475569"
                border.width: 1.2
                z: 60

                Text {
                    id: cueSeekTxt
                    anchors.centerIn: parent
                    readonly property real dur: (deckRoot.musicLoader && deckRoot.musicLoader.duration > 0) ? deckRoot.musicLoader.duration : 0
                    text: deckRoot.isDraggingTonearm
                          ? ("CUE " + deckRoot.formatMMSS(deckRoot.armProgress * dur) + (dur > 0 ? (" / " + deckRoot.formatMMSS(dur)) : ""))
                          : ("DRAG TO SEEK • " + deckRoot.formatMMSS(deckRoot.armProgress * dur))
                    color: "#F8FAFC"
                    font.family: "Cascadia Mono"
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            // 8. PROTECTIVE ACRYLIC DUST COVER OVERLAY (Translucent Beveled Mica + Chrome Hinges)
            Item {
                id: dustCoverOverlay
                anchors.fill: plinthChassis
                z: 35
                enabled: false
                visible: opacity > 0.01
                opacity: (!deckRoot.isCompact && deckRoot.dustCoverClosed) ? 1.0 : 0.0
                scale: deckRoot.dustCoverClosed ? 1.0 : 1.025
                Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
                Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                // Chamfered Translucent Acrylic Glass Dome
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Math.max(8, plinthChassis.radius - 3)
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "#1CE2E8F0" }
                        GradientStop { position: 0.16; color: "#09CBD5E1" }
                        GradientStop { position: 0.85; color: "#0494A3B8" }
                        GradientStop { position: 1.0; color: "#14CBD5E1" }
                    }
                    border.color: "#48F8FAFC"
                    border.width: 1.4
                    clip: true

                    // Inner Smoked Side Bevel Line
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 5
                        radius: Math.max(6, parent.radius - 4)
                        color: "transparent"
                        border.color: "#1CFFFFFF"
                        border.width: 0.8
                    }

                    // Diagonal Studio Overhead Reflection Streak
                    Rectangle {
                        x: parent.width * 0.14
                        y: -parent.height * 0.22
                        width: parent.width * 0.24
                        height: parent.height * 1.45
                        rotation: 26
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "transparent" }
                            GradientStop { position: 0.5; color: "#14FFFFFF" }
                            GradientStop { position: 1.0; color: "transparent" }
                        }
                    }
                }

                // Dual Brushed Chrome Rear Hinge Brackets on Top Edge
                Repeater {
                    model: [0.22, 0.78]
                    Rectangle {
                        required property real modelData
                        x: dustCoverOverlay.width * modelData - width / 2
                        y: 1
                        width: Math.max(24, plinthFrame.u * 0.14)
                        height: 8
                        radius: 2
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: "#94A3B8" }
                            GradientStop { position: 0.5; color: "#CBD5E1" }
                            GradientStop { position: 1.0; color: "#475569" }
                        }
                        border.color: "#0F172A"
                        border.width: 0.8
                    }
                }
            }
        }

        // ================= FLOATING 100x STYLUS MICRO-CAM PIP (RELOCATED & DRAGGABLE) =================
        StylusMicroCamView {
            id: stylusMicroCamOverlay
            width: 282
            height: 190
            x: 16
            y: 16
            z: 25
            musicLoader: deckRoot.musicLoader
            currentTheme: deckRoot.currentTheme
            visible: deckRoot.stylusCamActive && !deckRoot.isCompact && deckRoot.width >= 380
            opacity: visible ? 1.0 : 0.0
            scale: visible ? Math.min(1.0, Math.max(0.65, Math.min((deckRoot.width - 24) / 340, (deckRoot.height - 24) / 240))) : 0.90
            transformOrigin: Item.TopLeft
            Behavior on opacity { NumberAnimation { duration: 220 } }
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            DragHandler {
                target: stylusMicroCamOverlay
                dragThreshold: 4
                xAxis.minimum: 8
                xAxis.maximum: Math.max(8, deckRoot.width - stylusMicroCamOverlay.width * stylusMicroCamOverlay.scale - 8)
                yAxis.minimum: 8
                yAxis.maximum: Math.max(8, deckRoot.height - stylusMicroCamOverlay.height * stylusMicroCamOverlay.scale - 8)
            }

            onCloseRequested: {
                if (deckRoot.musicLoader && deckRoot.musicLoader.dspEngine) {
                    deckRoot.musicLoader.dspEngine.stylusCamActive = false
                }
            }
            onCueToggleRequested: {
                if (deckRoot.musicLoader) {
                    deckRoot.musicLoader.playPauseToggle()
                }
            }
        }
    }
}
