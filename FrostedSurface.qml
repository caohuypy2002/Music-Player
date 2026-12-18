import QtQuick
import QtQuick.Effects
import QtQuick.Window

Item {
    id: root

    property real radius: 18
    property color tintColor: "#0D1322"
    property real tintOpacity: 0.72
    property color borderColor: "#26FFFFFF"
    property real borderWidth: 1
    property Item backdropSource: null
    property real blurAmount: 0.72
    property int blurMax: 44
    property real saturationBoost: 0.14
    readonly property bool _windowActive: !Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized)
    readonly property bool _windowFocused: !Window.window || Window.window.active

    on_WindowFocusedChanged: {
        if (_windowFocused && visible && backdropSource !== null && !root._isResizing) {
            capturedBackdrop.scheduleUpdate()
        }
    }
    property bool liveRefreshAllowed: true
    property alias innerItem: contentSlot

    property bool _settledOnce: false
    property int _settledW: 256
    property int _settledH: 128
    property rect _settledRect: Qt.rect(0, 0, 256, 128)
    property bool _isResizing: false

    function _commitGeometry() {
        var tw = Math.max(1, Math.round(root.width))
        var th = Math.max(1, Math.round(root.height))
        _settledW = tw
        _settledH = th
        if (root.backdropSource && root.width > 0.5 && root.height > 0.5) {
            var pt = root.mapToItem(root.backdropSource, 0, 0)
            _settledRect = Qt.rect(pt.x, pt.y, tw, th)
        }
        _settledOnce = true
        _isResizing = false
        if (root.visible && root.backdropSource !== null) {
            capturedBackdrop.scheduleUpdate()
        }
    }

    function _onDimChanged() {
        if (!root.visible || root.width < 1 || root.height < 1) return
        if (!_settledOnce) {
            _commitGeometry()
        } else {
            _isResizing = true
            frostSettleTimer.restart()
        }
    }

    Timer {
        id: frostSettleTimer
        interval: 75
        repeat: false
        onTriggered: root._commitGeometry()
    }

    // Throttled 15 Hz ambient glass capture cuts ~85% of per-frame offscreen FBO blur passes
    Timer {
        id: frostRefreshTimer
        interval: 66
        repeat: true
        running: root.visible && root.opacity > 0.01 && root.backdropSource !== null && !root._isResizing && root.liveRefreshAllowed
                 && root._windowActive && root._windowFocused
        onTriggered: capturedBackdrop.scheduleUpdate()
    }

    Component.onCompleted: if (width >= 1 && height >= 1) _commitGeometry()
    onVisibleChanged: if (visible && width >= 1 && height >= 1) _commitGeometry()
    onWidthChanged: _onDimChanged()
    onHeightChanged: _onDimChanged()
    onBackdropSourceChanged: if (visible) _commitGeometry()

    clip: true

    Item {
        id: backdropClip
        anchors.fill: parent
        visible: root.backdropSource !== null && !root._isResizing

        Rectangle {
            id: backdropMaskRect
            width: root._settledW
            height: root._settledH
            radius: root.radius
            color: "#FFFFFFFF"
            visible: false
            layer.enabled: backdropClip.visible
            layer.textureSize: Qt.size(
                Math.max(128, Math.ceil(Math.max(1, width) / 128) * 128),
                Math.max(64, Math.ceil(Math.max(1, height) / 64) * 64)
            )
        }

        ShaderEffectSource {
            id: capturedBackdrop
            anchors.fill: parent
            visible: false
            sourceItem: root.backdropSource
            live: false
            textureSize: Qt.size(192, 192)
            sourceRect: root._settledRect
        }

        MultiEffect {
            anchors.fill: parent
            source: capturedBackdrop
            blurEnabled: true
            blur: root.blurAmount
            blurMax: Math.min(24, root.blurMax)
            autoPaddingEnabled: false
            maskEnabled: root.radius > 0
            maskSource: backdropMaskRect
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
            saturation: root.saturationBoost
            brightness: -0.06
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.tintColor
        opacity: (root.backdropSource && !root._isResizing) ? root.tintOpacity : Math.min(0.92, root.tintOpacity + 0.14)
    }

    // Specular optical glass sheen + bevel rim
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        opacity: 0.16
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: "#36FFFFFF" }
            GradientStop { position: 0.35; color: "#06FFFFFF" }
            GradientStop { position: 1.0; color: "#14FFFFFF" }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.color: root.borderColor
        border.width: Math.round(root.borderWidth)
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 1
        height: Math.min(28, parent.height * 0.25)
        radius: Math.max(0, root.radius - 1)
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#00FFFFFF" }
            GradientStop { position: 0.35; color: "#26FFFFFF" }
            GradientStop { position: 0.65; color: "#26FFFFFF" }
            GradientStop { position: 1.0; color: "#00FFFFFF" }
        }
    }

    Item {
        id: contentSlot
        anchors.fill: parent
    }
}
