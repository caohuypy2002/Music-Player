import QtQuick
import QtQuick.Window

Item {
    id: weatherRoot
    anchors.fill: parent
    enabled: false

    property real rainLevel: 0.0
    property real fireLevel: 0.0
    property bool activeAllowed: true
    readonly property bool _windowActive: !Window.window || (Window.window.visible && Window.window.visibility !== Window.Minimized)

    readonly property bool showRain: rainLevel > 0.02
    readonly property bool showFire: fireLevel > 0.02
    visible: Boolean(activeAllowed && (showRain || showFire))

    property var rainParticles: []
    property var fireParticles: []

    function initParticles() {
        var rList = []
        var fList = []
        for (var i = 0; i < 28; ++i) {
            rList.push({
                nx: (i * 0.61803398875) % 1.0,
                ny: (i * 0.38196601125) % 1.0,
                speed: 0.45 + ((i * 7) % 13) * 0.06,
                len: 12 + (i % 6) * 5,
                alpha: 0.16 + (i % 5) * 0.06
            })
            fList.push({
                nx: ((i + 0.5) * 0.61803398875) % 1.0,
                ny: ((i * 0.43) % 0.82) + 0.18,
                speed: 0.45 + ((i * 5) % 11) * 0.06,
                radius: 1.4 + (i % 4) * 0.7,
                phase: i * 0.7,
                alpha: 0.18 + (i % 5) * 0.06
            })
        }
        rainParticles = rList
        fireParticles = fList
    }

    Component.onCompleted: initParticles()

    Timer {
        interval: 33
        repeat: true
        running: weatherRoot.visible && weatherRoot._windowActive
        onTriggered: {
            if (weatherRoot.showRain) {
                var rList = weatherRoot.rainParticles
                var rainSpd = 0.014 + weatherRoot.rainLevel * 0.012
                for (var i = 0; i < rList.length; ++i) {
                    var rp = rList[i]
                    rp.ny += rp.speed * rainSpd
                    rp.nx -= rp.speed * 0.0028
                    if (rp.ny > 1.06) {
                        rp.ny = -0.06
                        rp.nx = ((rp.nx + 0.37) % 1.0 + 1.0) % 1.0
                    }
                    if (rp.nx < -0.05) rp.nx += 1.05
                }
            }
            if (weatherRoot.showFire) {
                var fList = weatherRoot.fireParticles
                var fireSpd = 0.004 + weatherRoot.fireLevel * 0.004
                for (var j = 0; j < fList.length; ++j) {
                    var fp = fList[j]
                    fp.phase += 0.08
                    fp.ny -= fp.speed * fireSpd
                    fp.nx += Math.sin(fp.phase) * 0.0012
                    if (fp.ny < 0.18) {
                        fp.ny = 1.02
                        fp.nx = ((fp.nx + 0.29) % 1.0 + 1.0) % 1.0
                    }
                }
            }
            weatherCanvas.requestPaint()
        }
    }

    Canvas {
        id: weatherCanvas
        anchors.centerIn: parent
        width: 640
        height: 400
        renderStrategy: Canvas.Threaded
        transform: Scale {
            origin.x: 320
            origin.y: 200
            xScale: Math.max(0.1, weatherRoot.width / 640.0)
            yScale: Math.max(0.1, weatherRoot.height / 400.0)
        }
        onPaint: {
            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)

            if (weatherRoot.showRain) {
                var rList = weatherRoot.rainParticles
                var intensity = Math.min(1.0, 0.35 + weatherRoot.rainLevel * 0.85)
                ctx.lineCap = "round"
                for (var i = 0; i < rList.length; ++i) {
                    var p = rList[i]
                    var px = p.nx * width
                    var py = p.ny * height
                    ctx.strokeStyle = "rgba(186, 230, 253, " + (p.alpha * intensity).toFixed(3) + ")"
                    ctx.lineWidth = 1.2
                    ctx.beginPath()
                    ctx.moveTo(px, py)
                    ctx.lineTo(px - p.len * 0.26, py + p.len)
                    ctx.stroke()
                }
            }

            if (weatherRoot.showFire) {
                var fList = weatherRoot.fireParticles
                var fInt = Math.min(1.0, 0.40 + weatherRoot.fireLevel * 0.80)
                for (var j = 0; j < fList.length; ++j) {
                    var e = fList[j]
                    var ex = e.nx * width
                    var ey = e.ny * height
                    var pulse = 0.65 + 0.35 * Math.sin(e.phase * 1.4)
                    var a = Math.min(0.65, e.alpha * 1.5 * fInt * pulse)
                    ctx.fillStyle = (j % 3 === 0)
                        ? ("rgba(253, 224, 71, " + a.toFixed(3) + ")")
                        : ("rgba(251, 146, 60, " + a.toFixed(3) + ")")
                    ctx.beginPath()
                    ctx.arc(ex, ey, e.radius, 0, Math.PI * 2)
                    ctx.fill()
                }
            }
        }
    }
}
