import QtQuick
import QtQuick.Window

Item {
    id: barsRoot

    property bool playing: false
    property color color: "#38bdf8"
    property bool active: true

    readonly property bool _shouldAnimate: visible && playing && active && (!Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized && Window.window.active))

    property real barFrac1: 0.38
    property real barFrac2: 0.82
    property real barFrac3: 0.54

    implicitWidth: 14
    implicitHeight: 14
    width: 14
    height: 14

    SequentialAnimation {
        running: barsRoot._shouldAnimate
        loops: Animation.Infinite
        NumberAnimation { target: barsRoot; property: "barFrac1"; from: 0.28; to: 0.96; duration: 290; easing.type: Easing.InOutQuad }
        NumberAnimation { target: barsRoot; property: "barFrac1"; from: 0.96; to: 0.42; duration: 290; easing.type: Easing.InOutQuad }
    }

    SequentialAnimation {
        running: barsRoot._shouldAnimate
        loops: Animation.Infinite
        NumberAnimation { target: barsRoot; property: "barFrac2"; from: 0.85; to: 0.25; duration: 210; easing.type: Easing.InOutQuad }
        NumberAnimation { target: barsRoot; property: "barFrac2"; from: 0.25; to: 1.00; duration: 200; easing.type: Easing.InOutQuad }
    }

    SequentialAnimation {
        running: barsRoot._shouldAnimate
        loops: Animation.Infinite
        NumberAnimation { target: barsRoot; property: "barFrac3"; from: 0.45; to: 0.92; duration: 250; easing.type: Easing.InOutQuad }
        NumberAnimation { target: barsRoot; property: "barFrac3"; from: 0.92; to: 0.30; duration: 240; easing.type: Easing.InOutQuad }
    }

    Rectangle {
        x: Math.round(barsRoot.width * 0.08)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        width: Math.max(2, Math.round(barsRoot.width * 0.21))
        radius: width * 0.5
        height: Math.max(3, Math.round((barsRoot.height - 2) * (barsRoot._shouldAnimate ? barsRoot.barFrac1 : 0.38)))
        color: barsRoot.color
        Behavior on height { enabled: !barsRoot._shouldAnimate; NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
    }

    Rectangle {
        x: Math.round(barsRoot.width * 0.39)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        width: Math.max(2, Math.round(barsRoot.width * 0.21))
        radius: width * 0.5
        height: Math.max(3, Math.round((barsRoot.height - 2) * (barsRoot._shouldAnimate ? barsRoot.barFrac2 : 0.82)))
        color: barsRoot.color
        Behavior on height { enabled: !barsRoot._shouldAnimate; NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
    }

    Rectangle {
        x: Math.round(barsRoot.width * 0.70)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 1
        width: Math.max(2, Math.round(barsRoot.width * 0.21))
        radius: width * 0.5
        height: Math.max(3, Math.round((barsRoot.height - 2) * (barsRoot._shouldAnimate ? barsRoot.barFrac3 : 0.54)))
        color: barsRoot.color
        Behavior on height { enabled: !barsRoot._shouldAnimate; NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }
    }
}
