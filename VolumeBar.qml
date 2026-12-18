import QtQuick
import QtQuick.Controls
import QtQuick.Effects

Item {
    id: rootVolume
    property var musicLoader
    property bool isDragging: false
    property bool isHovered: false
    property real lastNonZeroVolume: 0.5
    property color accentColor: "#38bdf8"
    property bool isLight: false
    readonly property bool isMuted: Boolean(musicLoader && (musicLoader.muted || musicLoader.volume <= 0.005))
    readonly property real displayVolume: isMuted ? 0.0 : (musicLoader ? Math.max(0, Math.min(1, musicLoader.volume)) : 0.0)
    readonly property bool isExpanded: isHovered || isDragging

    implicitWidth: sliderContainer.width + speakerBtn.width
    implicitHeight: 40

    Timer {
        id: collapseTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (!isDragging) {
                isHovered = false
            }
        }
    }

    function toggleMute() {
        if (!musicLoader) return
        if (musicLoader.muted) {
            if (musicLoader.volume <= 0.005) {
                musicLoader.setVolume(lastNonZeroVolume > 0.01 ? lastNonZeroVolume : 0.5)
            }
            musicLoader.setMuted(false)
        } else {
            if (musicLoader.volume > 0.005) lastNonZeroVolume = musicLoader.volume
            musicLoader.setMuted(true)
        }
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4

        // 1. YouTube-style Expandable Horizontal Slider
        Item {
            id: sliderContainer
            width: rootVolume.isExpanded ? 64 : 0
            height: 36
            clip: false
            opacity: rootVolume.isExpanded ? 1.0 : 0.0
            visible: width > 0

            Behavior on width {
                NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
            }
            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }

            // Clean Tooltip % (Placed neatly below slider track, completely within card)
            Rectangle {
                id: tooltip
                anchors.top: trackBg.bottom
                anchors.topMargin: 3
                x: Math.max(0, Math.min(parent.width - width, rootVolume.displayVolume * parent.width - width / 2))
                width: tooltipText.implicitWidth + 8
                height: 13
                radius: 3
                color: "#ee0c1018"
                border.color: "#405575"
                border.width: 0.8
                visible: rootVolume.isExpanded
                z: 10

                Text {
                    id: tooltipText
                    anchors.centerIn: parent
                    text: rootVolume.isMuted ? "MUTE" : (Math.round(rootVolume.displayVolume * 100) + "%")
                    color: "white"
                    font.pixelSize: 9
                    font.bold: true
                }
            }

            // Slider Track
            Rectangle {
                id: trackBg
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: 4
                radius: 2
                color: rootVolume.isLight ? "#2C0F172A" : "#50ffffff"

                // Active Volume Level
                Rectangle {
                    id: trackFill
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: parent.width * rootVolume.displayVolume
                    radius: 2
                    color: rootVolume.isLight ? "#0F172A" : "#ffffff"

                    Behavior on width {
                        enabled: !rootVolume.isDragging
                        NumberAnimation { duration: 80; easing.type: Easing.OutQuad }
                    }
                }

                // Thumb Knob
                Rectangle {
                    id: thumb
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.horizontalCenter: trackFill.right
                    width: sliderMouseArea.containsMouse || rootVolume.isDragging ? 12 : 8
                    height: width
                    radius: width / 2
                    color: rootVolume.isLight ? "#0F172A" : "#ffffff"

                    Behavior on width {
                        NumberAnimation { duration: 100 }
                    }
                }
            }

            // Mouse interaction for the slider
            MouseArea {
                id: sliderMouseArea
                anchors.fill: parent
                anchors.topMargin: -8
                anchors.bottomMargin: -8
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function updateVolumeFromMouse(mouseX) {
                    if (!musicLoader || sliderContainer.width <= 0) return
                    var clampedX = Math.max(0, Math.min(sliderContainer.width, mouseX))
                    var newVol = clampedX / sliderContainer.width
                    if (musicLoader.muted && newVol > 0.01) musicLoader.setMuted(false)
                    musicLoader.setVolume(newVol)
                }

                onPressed: (mouse) => {
                    collapseTimer.stop()
                    rootVolume.isDragging = true
                    updateVolumeFromMouse(mouse.x)
                }
                onPositionChanged: (mouse) => {
                    if (rootVolume.isDragging) {
                        collapseTimer.stop()
                        updateVolumeFromMouse(mouse.x)
                    }
                }
                onReleased: {
                    rootVolume.isDragging = false
                    if (!containsMouse && !speakerBtnArea.containsMouse) {
                        collapseTimer.restart()
                    }
                }
                onEntered: {
                    collapseTimer.stop()
                    rootVolume.isHovered = true
                }
                onExited: {
                    if (!rootVolume.isDragging && !speakerBtnArea.containsMouse) {
                        collapseTimer.restart()
                    }
                }
                onWheel: (wheel) => {
                    if (!musicLoader) return
                    collapseTimer.stop()
                    rootVolume.isHovered = true
                    var step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                    var nextVol = Math.max(0.0, Math.min(1.0, musicLoader.volume + step))
                    if (musicLoader.muted && nextVol > 0.01) musicLoader.setMuted(false)
                    musicLoader.setVolume(nextVol)
                    collapseTimer.restart()
                }
            }
        }

        // 2. Speaker Button (Click to Mute, Hover to Expand)
        Rectangle {
            id: speakerBtn
            width: 36
            height: 36
            radius: 18
            color: speakerBtnArea.containsMouse ? (rootVolume.isLight ? "#180F172A" : "#20ffffff") : "transparent"

            Behavior on color {
                ColorAnimation { duration: 120 }
            }

            Image {
                id: speakerIcon
                anchors.centerIn: parent
                width: 22
                height: 22
                fillMode: Image.PreserveAspectFit
                source: (!rootVolume.isMuted) ? "qrc:/Icon/volume.svg" : "qrc:/Icon/mute.png"
                opacity: speakerBtnArea.pressed ? 0.6 : 1.0
                layer.enabled: Boolean(rootVolume.isLight)
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: "#0F172A"
                }
            }

            MouseArea {
                id: speakerBtnArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onEntered: {
                    collapseTimer.stop()
                    rootVolume.isHovered = true
                }
                onExited: {
                    if (!rootVolume.isDragging && !sliderMouseArea.containsMouse) {
                        collapseTimer.restart()
                    }
                }
                onClicked: {
                    rootVolume.toggleMute()
                    collapseTimer.stop()
                    rootVolume.isHovered = true
                    collapseTimer.restart()
                }
                onWheel: (wheel) => {
                    if (!musicLoader) return
                    collapseTimer.stop()
                    rootVolume.isHovered = true
                    var step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
                    var nextVol = Math.max(0.0, Math.min(1.0, musicLoader.volume + step))
                    if (musicLoader.muted && nextVol > 0.01) musicLoader.setMuted(false)
                    musicLoader.setVolume(nextVol)
                    collapseTimer.restart()
                }
            }
        }
    }

    Connections {
        target: musicLoader
        function onVolumeChanged(vol) {
            if (vol > 0) {
                rootVolume.lastNonZeroVolume = vol
            }
        }
    }
}
