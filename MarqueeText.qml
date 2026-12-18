import QtQuick
import QtQuick.Window

Item {
    id: marqueeRoot

    property string text: ""
    property color color: "#FFFFFF"
    property string fontFamily: "Segoe UI"
    property int fontPixelSize: 14
    property int fontWeight: Font.Normal
    property bool fontBold: false
    property bool active: true
    property int pauseMs: 1800
    property real speedPxPerSec: 34.0
    property int gap: 44

    property real scrollOffset: 0.0
    property bool _widthChanging: false

    readonly property bool _windowActive: !Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized && Window.window.active)
    readonly property int effectiveWeight: fontBold ? Font.Bold : fontWeight

    TextMetrics {
        id: metrics
        font.family: marqueeRoot.fontFamily
        font.pixelSize: marqueeRoot.fontPixelSize
        font.weight: marqueeRoot.effectiveWeight
        text: marqueeRoot.text
    }

    readonly property bool needsScroll: metrics.width > (width + 2) && width > 20
    readonly property real cycleDist: metrics.width + gap

    implicitWidth: Math.ceil(metrics.width)
    implicitHeight: Math.ceil(metrics.height) > 0 ? Math.ceil(metrics.height) : 18
    clip: true

    Timer {
        id: resizeSettleTimer
        interval: 120
        repeat: false
        onTriggered: marqueeRoot._widthChanging = false
    }

    onWidthChanged: {
        if (width > 0) {
            _widthChanging = true
            resizeSettleTimer.restart()
        }
    }
    onTextChanged: scrollOffset = 0.0
    onNeedsScrollChanged: if (!needsScroll) scrollOffset = 0.0
    onActiveChanged: if (!active) scrollOffset = 0.0

    SequentialAnimation {
        id: marqueeAnim
        running: marqueeRoot.visible && marqueeRoot.needsScroll && marqueeRoot.active && marqueeRoot._windowActive && !marqueeRoot._widthChanging
        loops: Animation.Infinite

        PauseAnimation { duration: marqueeRoot.pauseMs }
        NumberAnimation {
            target: marqueeRoot
            property: "scrollOffset"
            from: 0.0
            to: marqueeRoot.cycleDist
            duration: Math.max(1200, Math.round((marqueeRoot.cycleDist / Math.max(10.0, marqueeRoot.speedPxPerSec)) * 1000))
            easing.type: Easing.Linear
        }
        PropertyAction {
            target: marqueeRoot
            property: "scrollOffset"
            value: 0.0
        }
    }

    Row {
        id: trackRow
        x: marqueeRoot.needsScroll ? -marqueeRoot.scrollOffset : 0
        spacing: marqueeRoot.gap
        anchors.verticalCenter: parent.verticalCenter

        Text {
            id: primaryTxt
            width: marqueeRoot.needsScroll ? Math.ceil(metrics.width) : marqueeRoot.width
            text: marqueeRoot.text
            color: marqueeRoot.color
            font.family: marqueeRoot.fontFamily
            font.pixelSize: marqueeRoot.fontPixelSize
            font.weight: marqueeRoot.effectiveWeight
            elide: marqueeRoot.needsScroll ? Text.ElideNone : Text.ElideRight
        }

        Text {
            visible: marqueeRoot.needsScroll
            text: marqueeRoot.text
            color: marqueeRoot.color
            font.family: marqueeRoot.fontFamily
            font.pixelSize: marqueeRoot.fontPixelSize
            font.weight: marqueeRoot.effectiveWeight
        }
    }
}
