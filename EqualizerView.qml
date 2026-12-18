import QtQuick
import QtQuick.Window

Window {
    id: eqWindow
    width: 780
    height: 520
    minimumWidth: 680
    minimumHeight: 460
    title: "Equalizer & Studio Visualizer"
    color: "transparent"
    visible: false
    flags: Qt.Window | Qt.FramelessWindowHint

    property var musicLoader
    property var currentTheme
    property alias currentTab: eqPanelView.currentTab

    function open() {
        show()
        raise()
        requestActivate()
    }

    function toggle() {
        if (visible) close()
        else open()
    }

    function moveToTab(tabIdx) {
        eqPanelView.currentTab = tabIdx
    }

    EqualizerPanel {
        id: eqPanelView
        anchors.fill: parent
        musicLoader: eqWindow.musicLoader
        currentTheme: eqWindow.currentTheme
        isPoppedOut: true
        onRequestClose: eqWindow.close()
    }

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 96
        height: 44
        z: 5
        DragHandler {
            id: eqWindowDrag
            target: null
            onActiveChanged: if (active) eqWindow.startSystemMove()
        }
    }
}
