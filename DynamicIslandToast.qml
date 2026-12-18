import QtQuick
import QtQuick.Layouts

Item {
    id: islandRoot
    property real topOffset: 12
    anchors.top: parent.top
    anchors.topMargin: topOffset
    anchors.horizontalCenter: parent.horizontalCenter
    z: 155

    property bool active: false
    property string badgeText: "AURALIS"
    property string titleText: ""
    property color accentColor: "#38bdf8"
    property real shaderTime: 0.0

    width: Math.min(parent.width - 36, Math.max(210, islandRow.implicitWidth + 28))
    height: 36
    visible: opacity > 0.01
    opacity: active ? 1.0 : 0.0
    scale: active ? 1.0 : 0.86
    transformOrigin: Item.Top

    Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }
    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
    Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    function showIsland(badge, title, accentCol) {
        badgeText = badge || "AURALIS"
        titleText = title || ""
        if (accentCol !== undefined) accentColor = accentCol
        active = true
        autoHideTimer.interval = (titleText.length > 40) ? 4000 : 2600
        autoHideTimer.restart()
    }

    Timer {
        id: autoHideTimer
        interval: 2600
        repeat: false
        onTriggered: {
            if (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) return
            islandRoot.active = false
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 18
        color: "#E8070B14"
        border.color: Qt.rgba(islandRoot.accentColor.r, islandRoot.accentColor.g, islandRoot.accentColor.b, 0.72)
        border.width: 1

        RowLayout {
            id: islandRow
            anchors.centerIn: parent
            spacing: 8

            // Mini 3-Bar Live Pulse
            Row {
                Layout.preferredWidth: 13
                Layout.preferredHeight: 12
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        anchors.bottom: parent.bottom
                        width: 3
                        radius: 1
                        height: 4 + 7 * Math.abs(Math.sin(islandRoot.shaderTime * 4.5 + index * 1.3))
                        color: islandRoot.accentColor
                    }
                }
            }

            Rectangle {
                Layout.preferredHeight: 18
                Layout.preferredWidth: badgeLbl.implicitWidth + 10
                radius: 9
                color: Qt.rgba(islandRoot.accentColor.r, islandRoot.accentColor.g, islandRoot.accentColor.b, 0.22)
                Text {
                    id: badgeLbl
                    anchors.centerIn: parent
                    text: islandRoot.badgeText
                    color: islandRoot.accentColor
                    font.family: "Cascadia Mono"
                    font.pixelSize: 9
                    font.bold: true
                }
            }

            Text {
                Layout.maximumWidth: 430
                text: islandRoot.titleText
                color: "#F8FAFC"
                font.family: "Segoe UI"
                font.pixelSize: 11
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }
        }
    }
}
