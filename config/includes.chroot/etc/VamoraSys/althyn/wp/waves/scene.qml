import QtQuick

Item {
    id: scene
    property var wp
    readonly property bool baking: wp ? !!wp.baking : false
    readonly property color accent: wp ? wp.accent : "#2563eb"
    readonly property bool dark: wp ? !!wp.dark : true
    property real liveT: 0
    property real t: 0   // seconds into the 8 s loop
    onLiveTChanged: if (!baking) t = liveT

    NumberAnimation on liveT { from: 0; to: 8; duration: 8000; loops: Animation.Infinite; running: !scene.baking && (!scene.wp || scene.wp.state !== "aod") }

    function lift(s) { return s === "lock" ? 0.12 : s === "aod" ? 0.3 : s === "notif" ? 0.2 : 0 }
    readonly property real drop: {
        if (!wp) return 0
        if (!baking) return lift(wp.state)
        var p = wp.bakeP, e = p * p * (3 - 2 * p)
        return lift(wp.bakeFrom) + (lift(wp.bakeTo) - lift(wp.bakeFrom)) * e
    }
    Connections {
        target: scene.wp
        ignoreUnknownSignals: true
        function onBakeTickChanged() { if (scene.baking) { scene.t = scene.wp.bakeT; canvas.requestPaint() } }
    }
    onTChanged: canvas.requestPaint()
    onDropChanged: canvas.requestPaint()
    onAccentChanged: canvas.requestPaint()
    onDarkChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        renderStrategy: Canvas.Immediate
        onPaint: {
            var c = getContext("2d"), w = width, h = height, a = scene.accent
            c.reset()
            c.fillStyle = scene.dark ? "#0c101c" : "#eef0f6"
            c.fillRect(0, 0, w, h)
            for (var i = 0; i < 4; i++) {
                var base = h * (0.45 + i * 0.13 + scene.drop)
                c.fillStyle = Qt.rgba(a.r, a.g, a.b, 0.28 + i * 0.18)
                c.beginPath()
                c.moveTo(0, h)
                for (var x = 0; x <= w + 12; x += 12)
                    c.lineTo(x, base + Math.sin(x / w * 6.283 * (1 + i * 0.35) + scene.t / 8 * 6.283 + i * 1.7) * h * 0.05)
                c.lineTo(w, h)
                c.fill()
            }
        }
    }
}
