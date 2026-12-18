import QtQuick

Item {
    id: root

    property var currentTheme
    property color albumColor: "#38bdf8"
    property var albumArt: null
    property bool artWashEnabled: true
    property int artBackdropMode: 1 // 0: Studio Mesh Only, 1: Optical Bokeh Cover, 2: Architectural Fluted Glass, 3: Multi-Chromatic Silk Aurora
    property real shaderTime: 0.0
    property real bassEnergy: 0.0
    property bool playing: false
    property bool isResizing: false

    readonly property bool _windowActive: !Window.window || Window.window.active
    readonly property int effectiveArtMode: root.artWashEnabled ? (root.artBackdropMode > 0 ? root.artBackdropMode : 0) : 0
    readonly property color targetPrimary: Qt.lighter(albumColor, 1.15)
    readonly property color targetSecondary: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property color targetAccent: currentTheme ? currentTheme.accentSecondary : "#a855f7"

    property color smoothPrimary: targetPrimary
    property color smoothSecondary: targetSecondary
    property color smoothAccent: targetAccent

    Behavior on smoothPrimary { ColorAnimation { duration: 900; easing.type: Easing.InOutQuad } }
    Behavior on smoothSecondary { ColorAnimation { duration: 900; easing.type: Easing.InOutQuad } }
    Behavior on smoothAccent { ColorAnimation { duration: 900; easing.type: Easing.InOutQuad } }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: currentTheme ? currentTheme.bgTop : "#060911" }
            GradientStop { position: 0.52; color: currentTheme ? currentTheme.bgMid : "#0A101E" }
            GradientStop { position: 1.0; color: currentTheme ? currentTheme.bgBottom : "#04060A" }
        }
    }

    property bool _artFading: false
    Timer {
        id: artTexFadeTimer
        interval: 950
        repeat: false
        onTriggered: {
            artworkTexSource.scheduleUpdate()
            root._artFading = false
        }
    }

    function refreshArtworkSource() {
        if (root.effectiveArtMode > 0 && root.albumArt !== null) {
            root._artFading = true
            artTexFadeTimer.restart()
            artworkTexSource.scheduleUpdate()
        }
    }

    onAlbumArtChanged: refreshArtworkSource()
    onEffectiveArtModeChanged: refreshArtworkSource()
    onVisibleChanged: if (visible) refreshArtworkSource()
    on_WindowActiveChanged: if (_windowActive) refreshArtworkSource()
    Component.onCompleted: refreshArtworkSource()

    Item {
        id: artTexStage
        width: 256
        height: 256
        CrossfadeArt {
            anchors.fill: parent
            radius: 0
            pixmap: root.albumArt
            fadeDuration: 650
            subtleZoomPulse: false
        }
    }

    ShaderEffectSource {
        id: artworkTexSource
        sourceItem: artTexStage
        live: root.effectiveArtMode > 0 && root.albumArt !== null && root._artFading
        hideSource: true
        smooth: true
        mipmap: true
        textureSize: Qt.size(256, 256)
    }

    ShaderEffect {
        id: livingBackdropShader
        anchors.fill: parent
        visible: !root.isResizing
        opacity: 0.96

        property color colorPrimary: root.smoothPrimary
        property color colorSecondary: root.smoothSecondary
        property color colorAccent: root.smoothAccent
        property color colorBase: currentTheme ? currentTheme.bgMid : "#0A101E"
        property real uTime: root.shaderTime
        property real uEnergy: Math.min(1.0, Math.max(0.0, root.bassEnergy))
        property real uPlaying: root.playing ? 1.0 : 0.0
        property real uLightMode: (currentTheme && currentTheme.isLight) ? 1.0 : 0.0
        property real uHasArt: (root.effectiveArtMode > 0 && root.albumArt !== null) ? 1.0 : 0.0
        property real uArtMode: root.isResizing ? 0.0 : root.effectiveArtMode
        property real uAspect: root.height > 1 ? (root.width / root.height) : 1.56
        property variant srcArtwork: artworkTexSource

        fragmentShader: "qrc:/shaders/living_backdrop.frag.qsb"
    }

    // Top studio atmospheric vignette hairline
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.color: "#14FFFFFF"
        border.width: 1
    }
}
