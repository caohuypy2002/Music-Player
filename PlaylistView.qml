import QtQuick
import QtQuick.Window

Window {
    id: playlistWindow
    width: 440
    height: 580
    minimumWidth: 360
    minimumHeight: 440
    visible: false
    title: "Playlist & Music Queue"
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint

    property var musicLoader
    property var currentTheme
    property alias activeTab: playlistPanelView.activeTab

    function open() {
        show()
        raise()
        requestActivate()
        playlistPanelView.refreshSmartViews()
    }

    function toggle() {
        if (visible) close()
        else open()
    }

    function moveToTab(tabIdx) {
        playlistPanelView.activeTab = tabIdx
    }

    function refreshSmartViews() {
        playlistPanelView.refreshSmartViews()
    }

    PlaylistPanel {
        id: playlistPanelView
        anchors.fill: parent
        musicLoader: playlistWindow.musicLoader
        currentTheme: playlistWindow.currentTheme
        isPoppedOut: true
        onRequestClose: playlistWindow.close()
    }

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.rightMargin: 120
        height: 44
        z: 5
        DragHandler {
            id: playlistWindowDrag
            target: null
            onActiveChanged: if (active) playlistWindow.startSystemMove()
        }
    }
}
