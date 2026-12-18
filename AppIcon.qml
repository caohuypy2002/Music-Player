import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property string name: "play"
    property color color: "#F8FAFC"
    property real size: 18
    property real strokeScale: 1.0

    implicitWidth: size
    implicitHeight: size
    width: size
    height: size

    readonly property var iconTable: ({
        "play": {
            fill: true,
            d: "M 7 5.2 L 19 12 L 7 18.8 Z"
        },
        "pause": {
            fill: true,
            d: "M 6.5 5 L 10.2 5 L 10.2 19 L 6.5 19 Z M 13.8 5 L 17.5 5 L 17.5 19 L 13.8 19 Z"
        },
        "prev": {
            fill: true,
            d: "M 5.5 5.5 L 7.8 5.5 L 7.8 18.5 L 5.5 18.5 Z M 18.5 5.5 L 9.2 12 L 18.5 18.5 Z"
        },
        "next": {
            fill: true,
            d: "M 16.2 5.5 L 18.5 5.5 L 18.5 18.5 L 16.2 18.5 Z M 5.5 5.5 L 14.8 12 L 5.5 18.5 Z"
        },
        "shuffle": {
            fill: false, sw: 1.9,
            d: "M 16 3 L 21 3 L 21 8 M 4 20 L 21 3 M 21 16 L 21 21 L 16 21 M 15 15 L 21 21 M 4 4 L 9 9"
        },
        "repeat": {
            fill: false, sw: 1.9,
            d: "M 17 2 L 21 6 L 17 10 M 3 11 V 9 A 4 4 0 0 1 7 5 H 21 M 7 22 L 3 18 L 7 14 M 21 13 V 15 A 4 4 0 0 1 17 19 H 3"
        },
        "repeatOne": {
            fill: false, sw: 1.9,
            d: "M 17 2 L 21 6 L 17 10 M 3 11 V 9 A 4 4 0 0 1 7 5 H 21 M 7 22 L 3 18 L 7 14 M 21 13 V 15 A 4 4 0 0 1 17 19 H 3 M 11.5 10 L 13 9 V 15"
        },
        "vinyl": {
            fill: false, sw: 1.85,
            d: "M 12 2.5 A 9.5 9.5 0 1 0 12 21.5 A 9.5 9.5 0 1 0 12 2.5 Z M 12 9.2 A 2.8 2.8 0 1 0 12 14.8 A 2.8 2.8 0 1 0 12 9.2 Z"
        },
        "cassette": {
            fill: false, sw: 1.8,
            d: "M 3 6 A 2 2 0 0 1 5 4 H 19 A 2 2 0 0 1 21 6 V 18 A 2 2 0 0 1 19 20 H 5 A 2 2 0 0 1 3 18 Z M 8 10.5 A 1.8 1.8 0 1 0 8 14.1 A 1.8 1.8 0 1 0 8 10.5 Z M 16 10.5 A 1.8 1.8 0 1 0 16 14.1 A 1.8 1.8 0 1 0 16 10.5 Z M 8 14.1 H 16"
        },
        "cover": {
            fill: false, sw: 1.85,
            d: "M 4 5 A 2 2 0 0 1 6 3 H 18 A 2 2 0 0 1 20 5 V 19 A 2 2 0 0 1 18 21 H 6 A 2 2 0 0 1 4 19 Z M 4 15.5 L 8.5 11 L 13 15.5 L 16 12.5 L 20 16.5"
        },
        "hud": {
            fill: false, sw: 1.85,
            d: "M 4 7 H 20 M 4 12 H 20 M 4 17 H 20 M 8.5 5 V 9 M 15.5 10 V 14 M 10.5 15 V 19"
        },
        "lyrics": {
            fill: false, sw: 1.85,
            d: "M 4 6 H 20 M 4 11 H 15 M 4 16 H 12 M 17.5 19 V 11 L 21 10 V 17 M 17.5 19 A 1.7 1.7 0 1 1 14.1 19 A 1.7 1.7 0 1 1 17.5 19 Z"
        },
        "eq": {
            fill: false, sw: 2.0,
            d: "M 5 19 V 10 M 9.6 19 V 5 M 14.4 19 V 13 M 19 19 V 7"
        },
        "queue": {
            fill: false, sw: 1.9,
            d: "M 4 6 H 17 M 4 11 H 17 M 4 16 H 12 M 16.5 16 H 21 M 18.75 13.75 V 18.25"
        },
        "search": {
            fill: false, sw: 1.95,
            d: "M 10.5 4 A 6.5 6.5 0 1 0 10.5 17 A 6.5 6.5 0 1 0 10.5 4 Z M 15.4 15.4 L 20 20"
        },
        "popout": {
            fill: false, sw: 1.85,
            d: "M 14 4 H 20 V 10 M 10 14 L 20 4 M 18 13 V 18 A 2 2 0 0 1 16 20 H 6 A 2 2 0 0 1 4 18 V 8 A 2 2 0 0 1 6 6 H 11"
        },
        "close": {
            fill: false, sw: 2.0,
            d: "M 6 6 L 18 18 M 18 6 L 6 18"
        },
        "volumeHigh": {
            fill: false, sw: 1.85,
            d: "M 11 5 L 6 9 H 3 V 15 H 6 L 11 19 Z M 15.2 8.8 A 5 5 0 0 1 15.2 15.2 M 18.2 6 A 9 9 0 0 1 18.2 18"
        },
        "volumeLow": {
            fill: false, sw: 1.85,
            d: "M 11 5 L 6 9 H 3 V 15 H 6 L 11 19 Z M 15.2 9.2 A 4.5 4.5 0 0 1 15.2 14.8"
        },
        "volumeMute": {
            fill: false, sw: 1.85,
            d: "M 11 5 L 6 9 H 3 V 15 H 6 L 11 19 Z M 15.5 9.5 L 20.5 14.5 M 20.5 9.5 L 15.5 14.5"
        },
        "microcam": {
            fill: false, sw: 1.85,
            d: "M 10.5 4.5 A 6 6 0 1 0 10.5 16.5 A 6 6 0 1 0 10.5 4.5 Z M 15 15 L 20 20 M 10.5 8.2 V 12.8 M 8.2 10.5 H 12.8"
        },
        "pin": {
            fill: false, sw: 1.85,
            d: "M 9 4 H 15 L 14 10 L 17 13 V 14.5 H 7 V 13 L 10 10 Z M 12 14.5 V 20.5"
        },
        "heart": {
            fill: false, sw: 1.85,
            d: "M 12 20.2 C 12 20.2 4 14.8 4 9.2 A 4.4 4.4 0 0 1 12 6.8 A 4.4 4.4 0 0 1 20 9.2 C 20 14.8 12 20.2 12 20.2 Z"
        },
        "heartFilled": {
            fill: true,
            d: "M 12 20.2 C 12 20.2 4 14.8 4 9.2 A 4.4 4.4 0 0 1 12 6.8 A 4.4 4.4 0 0 1 20 9.2 C 20 14.8 12 20.2 12 20.2 Z"
        },
        "folder": {
            fill: false, sw: 1.85,
            d: "M 3 7 A 2 2 0 0 1 5 5 H 9.5 L 11.5 7.5 H 19 A 2 2 0 0 1 21 9.5 V 18 A 2 2 0 0 1 19 20 H 5 A 2 2 0 0 1 3 18 Z"
        },
        "sparkles": {
            fill: false, sw: 1.8,
            d: "M 12 3 L 13.8 8.8 L 19.5 10.5 L 13.8 12.2 L 12 18 L 10.2 12.2 L 4.5 10.5 L 10.2 8.8 Z M 18.5 16 V 20 M 16.5 18 H 20.5"
        },
        "check": {
            fill: false, sw: 2.1,
            d: "M 5 12.5 L 10 17.5 L 19 7"
        },
        "plus": {
            fill: false, sw: 2.0,
            d: "M 12 5 V 19 M 5 12 H 19"
        },
        "trash": {
            fill: false, sw: 1.85,
            d: "M 4 7 H 20 M 9 7 V 4.5 H 15 V 7 M 6.5 7 L 7.5 19.5 H 16.5 L 17.5 7"
        },
        "more": {
            fill: true,
            d: "M 5 10.2 A 1.8 1.8 0 1 0 5 13.8 A 1.8 1.8 0 1 0 5 10.2 Z M 12 10.2 A 1.8 1.8 0 1 0 12 13.8 A 1.8 1.8 0 1 0 12 10.2 Z M 19 10.2 A 1.8 1.8 0 1 0 19 13.8 A 1.8 1.8 0 1 0 19 10.2 Z"
        },
        "info": {
            fill: false, sw: 1.85,
            d: "M 12 3 A 9 9 0 1 0 12 21 A 9 9 0 1 0 12 3 Z M 12 11 V 16 M 12 8 V 8.2"
        },
        "music": {
            fill: false, sw: 1.85,
            d: "M 9 18 V 5 L 20 3 V 16 M 9 18 A 2.5 2.5 0 1 1 4 18 A 2.5 2.5 0 1 1 9 18 Z M 20 16 A 2.5 2.5 0 1 1 15 16 A 2.5 2.5 0 1 1 20 16 Z"
        },
        "clock": {
            fill: false, sw: 1.85,
            d: "M 12 3 A 9 9 0 1 0 12 21 A 9 9 0 1 0 12 3 Z M 12 7.5 V 12 L 15 14"
        },
        "chevronUp": {
            fill: false, sw: 2.0,
            d: "M 6 15 L 12 9 L 18 15"
        },
        "chevronDown": {
            fill: false, sw: 2.0,
            d: "M 6 9 L 12 15 L 18 9"
        },
        "dragHandle": {
            fill: false, sw: 1.8,
            d: "M 6 8.5 H 18 M 6 12 H 18 M 6 15.5 H 18"
        },
        "split": {
            fill: false, sw: 1.85,
            d: "M 4 5 H 20 V 19 H 4 Z M 11.5 5 V 19"
        },
        "bolt": {
            fill: true,
            d: "M 13 2.5 L 5.5 13.5 H 11.5 L 10.5 21.5 L 18.5 10.5 H 12.5 Z"
        },
        "spectrum": {
            fill: false, sw: 2.1,
            d: "M 4 19 V 12 M 8 19 V 7 M 12 19 V 4 M 16 19 V 9 M 20 19 V 13"
        },
        "gauge": {
            fill: false, sw: 1.9,
            d: "M 4.5 17 A 8.5 8.5 0 0 1 19.5 17 M 12 15 L 16.5 9.5 M 12 14 A 1.3 1.3 0 1 0 12 16.6 A 1.3 1.3 0 1 0 12 14 Z"
        },
        "rain": {
            fill: false, sw: 1.8,
            d: "M 7 15 H 17.5 A 3.5 3.5 0 0 0 18.2 8.1 A 5 5 0 0 0 8.5 7 A 3.8 3.8 0 0 0 7 15 Z M 8 18 L 7 20.5 M 12 18 L 11 20.5 M 16 18 L 15 20.5"
        },
        "coffee": {
            fill: false, sw: 1.8,
            d: "M 4.5 10 H 16.5 V 15 A 5 5 0 0 1 11.5 20 H 9.5 A 5 5 0 0 1 4.5 15 Z M 16.5 11 H 18.5 A 2 2 0 0 1 18.5 15 H 16.5 M 8 6.5 Q 9 4.5 8 3 M 12 6.5 Q 13 4.5 12 3"
        },
        "flame": {
            fill: false, sw: 1.85,
            d: "M 12 3 C 14.5 6.8 17.5 9.5 17.5 14 A 5.5 5.5 0 1 1 6.5 14 C 6.5 11 8 8.8 9.2 7.5 C 9.4 9.5 10.8 10.2 11.2 9.5 C 12 8.2 12 5.5 12 3 Z"
        },
        "folderPlus": {
            fill: false, sw: 1.85,
            d: "M 3 7 A 2 2 0 0 1 5 5 H 9.5 L 11.5 7.5 H 19 A 2 2 0 0 1 21 9.5 V 18 A 2 2 0 0 1 19 20 H 5 A 2 2 0 0 1 3 18 Z M 12 11 V 16 M 9.5 13.5 H 14.5"
        },
        "filePlus": {
            fill: false, sw: 1.8,
            d: "M 6 3 H 14 L 19 8 V 19 A 2 2 0 0 1 17 21 H 6 A 2 2 0 0 1 4 19 V 5 A 2 2 0 0 1 6 3 Z M 14 3 V 8 H 19 M 11.5 12 V 17 M 9 14.5 H 14"
        },
        "command": {
            fill: false, sw: 1.8,
            d: "M 8 8 H 16 V 16 H 8 Z M 8 8 V 5.5 A 2 2 0 1 0 6 7.5 H 8 M 16 8 V 5.5 A 2 2 0 1 1 18 7.5 H 16 M 8 16 V 18.5 A 2 2 0 1 1 6 16.5 H 8 M 16 16 V 18.5 A 2 2 0 1 0 18 16.5 H 16"
        },
        "mic": {
            fill: false, sw: 1.85,
            d: "M 12 3 A 3 3 0 0 1 15 6 V 11 A 3 3 0 0 1 9 11 V 6 A 3 3 0 0 1 12 3 Z M 6.5 11 A 5.5 5.5 0 0 0 17.5 11 M 12 16.5 V 20.5 M 8.5 20.5 H 15.5"
        },
        "grid": {
            fill: false, sw: 1.85,
            d: "M 4 4 H 10.5 V 10.5 H 4 Z M 13.5 4 H 20 V 10.5 H 13.5 Z M 4 13.5 H 10.5 V 20 H 4 Z M 13.5 13.5 H 20 V 20 H 13.5 Z"
        },
        "maximize": {
            fill: false, sw: 1.9,
            d: "M 4 9 V 4 H 9 M 15 4 H 20 V 9 M 20 15 V 20 H 15 M 9 20 H 4 V 15"
        },
        "camera": {
            fill: false, sw: 1.85,
            d: "M 4 8 A 2 2 0 0 1 6 6 H 8.2 L 9.8 4 H 14.2 L 15.8 6 H 18 A 2 2 0 0 1 20 8 V 18 A 2 2 0 0 1 18 20 H 6 A 2 2 0 0 1 4 18 Z M 12 9.5 A 3.5 3.5 0 1 0 12 16.5 A 3.5 3.5 0 1 0 12 9.5 Z"
        },
        "copy": {
            fill: false, sw: 1.85,
            d: "M 9 9 H 19 V 20 H 9 Z M 5 15 H 4 V 4 H 15 V 5"
        },
        "download": {
            fill: false, sw: 1.9,
            d: "M 12 4 V 15 M 7.5 10.5 L 12 15 L 16.5 10.5 M 5 19 H 19"
        },
        "help": {
            fill: false, sw: 1.9,
            d: "M 12 3 A 9 9 0 1 0 12 21 A 9 9 0 1 0 12 3 Z M 9.5 9.2 A 2.6 2.6 0 1 1 13.2 11.8 C 12.4 12.3 12 12.8 12 13.8 M 12 16.8 V 17"
        },
        "chart": {
            fill: false, sw: 2.0,
            d: "M 5 19 V 13 M 10 19 V 8 M 15 19 V 11 M 20 19 V 5"
        },
        "scope": {
            fill: false, sw: 1.85,
            d: "M 12 3 A 9 9 0 1 0 12 21 A 9 9 0 1 0 12 3 Z M 4.5 12 H 7.5 L 9.5 7.5 L 12 16.5 L 14.5 9.5 L 16.5 12 H 19.5"
        },
        "galaxy": {
            fill: false, sw: 1.8,
            d: "M 12 3.5 A 1.6 1.6 0 1 0 12 6.7 A 1.6 1.6 0 1 0 12 3.5 Z M 5 12 A 1.5 1.5 0 1 0 5 15 A 1.5 1.5 0 1 0 5 12 Z M 18 9.5 A 1.5 1.5 0 1 0 18 12.5 A 1.5 1.5 0 1 0 18 9.5 Z M 12.5 17.2 A 1.6 1.6 0 1 0 12.5 20.4 A 1.6 1.6 0 1 0 12.5 17.2 Z M 10.6 5.9 L 6.3 12.4 M 13.4 5.9 L 17.1 10 M 6.4 14.2 L 11.1 17.9 M 17.1 12.2 L 13.7 17.6"
        },
        "sun": {
            fill: false, sw: 1.8,
            d: "M 12 8 A 4 4 0 1 0 12 16 A 4 4 0 1 0 12 8 Z M 12 2.5 L 12 4.8 M 12 19.2 L 12 21.5 M 2.5 12 L 4.8 12 M 19.2 12 L 21.5 12 M 5.3 5.3 L 6.9 6.9 M 17.1 17.1 L 18.7 18.7 M 18.7 5.3 L 17.1 6.9 M 6.9 17.1 L 5.3 18.7"
        },
        "moon": {
            fill: false, sw: 1.8,
            d: "M 20.2 14.5 A 8.2 8.2 0 1 1 9.5 3.8 A 6.6 6.6 0 0 0 20.2 14.5 Z"
        }
    })

    readonly property var spec: iconTable[name] || iconTable["play"]

    Shape {
        width: 24
        height: 24
        anchors.centerIn: parent
        scale: root.size / 24.0
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: root.spec.fill ? root.color : "transparent"
            strokeColor: root.spec.fill ? "transparent" : root.color
            strokeWidth: root.spec.fill ? 0 : ((root.spec.sw || 1.85) * root.strokeScale)
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            fillRule: ShapePath.OddEvenFill

            PathSvg {
                path: root.spec.d
            }
        }
    }
}
