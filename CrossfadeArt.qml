import QtQuick
import CustomImage 1.0

Item {
    id: artRoot

    property var pixmap: null
    property real radius: 12
    property bool circular: false
    property int fadeDuration: 420
    property bool subtleZoomPulse: true

    property bool _showingA: true
    property bool _hasShownOnce: false

    clip: true

    function applyIncomingPixmap(newPix) {
        if (!newPix) return
        if (!_hasShownOnce) {
            layerA.pixmap = newPix
            _showingA = true
            _hasShownOnce = true
            return
        }
        if (_showingA) {
            layerB.pixmap = newPix
            _showingA = false
        } else {
            layerA.pixmap = newPix
            _showingA = true
        }
    }

    onPixmapChanged: applyIncomingPixmap(pixmap)
    Component.onCompleted: applyIncomingPixmap(pixmap)

    CustomImage {
        id: layerA
        anchors.fill: parent
        radius: artRoot.radius
        circular: artRoot.circular
        visible: opacity > 0.005
        opacity: artRoot._showingA ? 1.0 : 0.0
        scale: (artRoot.subtleZoomPulse && !artRoot._showingA) ? 1.04 : 1.0
        z: artRoot._showingA ? 2 : 1

        Behavior on opacity {
            NumberAnimation { duration: artRoot.fadeDuration; easing.type: Easing.InOutQuad }
        }
        Behavior on scale {
            NumberAnimation { duration: artRoot.fadeDuration + 120; easing.type: Easing.OutCubic }
        }
    }

    CustomImage {
        id: layerB
        anchors.fill: parent
        radius: artRoot.radius
        circular: artRoot.circular
        visible: opacity > 0.005
        opacity: artRoot._showingA ? 0.0 : 1.0
        scale: (artRoot.subtleZoomPulse && artRoot._showingA) ? 1.04 : 1.0
        z: artRoot._showingA ? 1 : 2

        Behavior on opacity {
            NumberAnimation { duration: artRoot.fadeDuration; easing.type: Easing.InOutQuad }
        }
        Behavior on scale {
            NumberAnimation { duration: artRoot.fadeDuration + 120; easing.type: Easing.OutCubic }
        }
    }
}
