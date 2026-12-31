import QtQuick
import QtQuick.Effects
import QtQuick3D
import QtQuick3D.Helpers

// "Edgeon": the built-in dynamic wallpaper, real 3D (QtQuick3D).
// Rounded cube + torus + sphere with vertex-colour gradients, Phong-style
// lighting, a soft blur, and a pose per shell state (aod / lock / notif / home).
// Port of the VamoraOS three.js concept. Parameters: palette, blur, speed.
Item {
    id: scene
    property var wp

    // ---- inputs ----------------------------------------------------------
    readonly property real w: wp ? wp.width : width
    readonly property real h: wp ? wp.height : height
    readonly property string st: wp ? wp.state : "home"
    readonly property int pageNo: wp ? wp.page : 0
    readonly property bool dark: wp ? wp.dark : false
    readonly property color accent: wp ? wp.accent : "#2563eb"
    readonly property real tod: wp ? wp.timeOfDay : 12
    readonly property real day: Math.max(0, Math.sin((tod - 6) / 24 * 2 * Math.PI))
    readonly property var prm: (wp && wp.params) ? wp.params : ({})
    // `wp.baking`: render the settled pose for `wp.state` immediately (no transitions, no idle motion).
    readonly property bool baking: wp ? !!wp.baking : false
    readonly property real blurMult: prm.blur !== undefined ? prm.blur : 1
    readonly property real spd: ({ "slow": 0.5, "normal": 1, "fast": 1.8 })[prm.speed || "normal"] || 1

    // ---- palettes: [from, to] gradient per shape --------------------------
    readonly property var palettes: ({
        "ocean":    { cube: ["#ffd03a", "#ff7d02"], torus: ["#0e68b0", "#80c0dd"], sphere: ["#8fcbe3", "#1c74b8"] },
        "magenta":  { cube: ["#f5b1d6", "#e0578a"], torus: ["#a06be0", "#5b3bb0"], sphere: ["#c9a3ee", "#8a4fe0"] },
        "forest":   { cube: ["#c7e884", "#6bbf3f"], torus: ["#2f8f4a", "#63c47f"], sphere: ["#8fe0a6", "#2fa35a"] },
        "graphite": { cube: ["#c4c8d1", "#8a8f98"], torus: ["#5c5c66", "#26262c"], sphere: ["#a6aab3", "#3c3c44"] }
    })
    readonly property real hue: Math.max(0, accent.hslHue)
    readonly property var pal: {
        var id = prm.palette || "ocean"
        if (id !== "system" && palettes[id]) return palettes[id]
        var hh = hue
        return {
            cube:   [Qt.hsla((hh + 0.08) % 1, 0.8, 0.75, 1), Qt.hsla((hh + 0.04) % 1, 0.9, 0.55, 1)],
            torus:  [Qt.hsla(hh, 0.8, 0.35, 1), Qt.hsla(hh, 0.6, 0.78, 1)],
            sphere: [Qt.hsla(hh, 0.6, 0.82, 1), Qt.hsla(hh, 0.75, 0.45, 1)]
        }
    }
    onPalChanged: repaint()

    // ---- states: [x, y (screen fractions), size (fraction of height)] -----
    readonly property var poses: ({
        "notif": { sphere: [-0.04, 0.3, 0.24], cube: [1.02, 0.16, 0.28], torus: [0.9, 0.98, 0.7],   blur: 12, op: 1,    bg: "#bfdde8" },
        "home":  { sphere: [0.02, 0.27, 0.17], cube: [0.85, 0.05, 0.19], torus: [1.0, 0.6, 0.62],   blur: 14, op: 1,    bg: "#bfdde8" },
        "lock":  { sphere: [0.14, 0.52, 0.27], cube: [0.8, 0.3, 0.32],   torus: [0.8, 0.76, 0.78],  blur: 9,  op: 1,    bg: "#bfdde8" },
        "aod":   { sphere: [0.36, 0.2, 0.05],  cube: [0.5, 0.17, 0.055], torus: [0.64, 0.2, 0.055], blur: 3,  op: 0.55, bg: "#000000" }
    })
    // Landscape screens (desktops): the phone layout would leave the shapes tiny and hugging one edge.
    readonly property var wide: ({
        "home": { sphere: [0.08, 0.30, 0.30], cube: [0.91, 0.14, 0.34], torus: [0.74, 0.82, 0.92], blur: 14, op: 1, bg: "#bfdde8" }
    })
    // "home1", "home2": the home pose on page 1, 2 (the shapes slide with the pages); "settings" = home with the settings blur
    function baseKey(key) { return key.indexOf("home") === 0 ? "home" : key }
    function pageOf(key) { return (key.length > 4 && key.indexOf("home") === 0) ? parseInt(key.slice(4)) : 0 }
    function poseOf(key) { var k = baseKey(key); return (w / h > 1.2 && wide[k]) ? wide[k] : (poses[k] || poses["home"]) }
    readonly property real pageStep: 0.08          // how far the shapes slide per page, as a fraction of the screen width
    // the "pop" when something is tapped: 0 -> 1 fast, then an elastic settle back to 0
    function bumpCurve(b) { return b < 0.25 ? Math.sin(b / 0.25 * Math.PI / 2) : Math.exp(-(b - 0.25) * 5) * Math.cos((b - 0.25) * 12) }
    readonly property var target: poseOf(st)

    // ---- baking: the scene is rendered frame by frame into clips (see FORMAT.md "Baked rendering")
    // from/to = state keys ("settings" = home with the settings blur), p = 0..1 progress, t = seconds in the idle loop.
    readonly property string bFrom: wp && wp.bakeFrom ? wp.bakeFrom : "home"
    readonly property string bTo: wp && wp.bakeTo ? wp.bakeTo : "home"
    readonly property real bP: wp && wp.bakeP !== undefined ? wp.bakeP : 1
    readonly property real bT: wp && wp.bakeT !== undefined ? wp.bakeT : 0
    readonly property real bE: 1 - Math.pow(1 - bP, 3)
    readonly property real maxBlur: 24

    function mix(a, b, t) {
        a = Qt.color(a); b = Qt.color(b)
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }
    function bgFor(key) {
        if (key === "aod") return Qt.color("#000000")
        var c = mix(poseOf(key).bg, "#0b1620", 0.35 * (1 - day))
        return dark ? mix(c, "#05090d", 0.8) : c
    }
    property color bgColor: baking ? mix(bgFor(bFrom), bgFor(bTo), bE) : bgFor(st)
    Behavior on bgColor { enabled: !scene.baking; ColorAnimation { duration: 700 } }

    // blur as the concept defines it (CSS px on a 412px-wide phone), scaled to this screen
    function blurFor(key) { return key === "settings" ? maxBlur : poseOf(key).blur * blurMult }
    readonly property real cssBlur: baking ? blurFor(bFrom) + (blurFor(bTo) - blurFor(bFrom)) * bE
                                    : ((st === "home" && pageNo === -1) ? maxBlur : target.blur * blurMult + folderK * 4)
    property real blurNow: cssBlur
    Behavior on blurNow { enabled: !scene.baking; NumberAnimation { duration: 800; easing.type: Easing.OutCubic } }

    // ---- motion state ------------------------------------------------------
    property real t: 0
    property real folderK: 0
    Behavior on folderK { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
    property bool aodOff: false
    onStChanged: aodOff = false
    Timer { interval: 20000; running: scene.st === "aod" && !scene.aodOff; repeat: false; onTriggered: scene.aodOff = true }

    readonly property var keys: ["sphere", "cube", "torus"]
    readonly property var phase: ({ "sphere": 0, "cube": 2, "torus": 4 })
    readonly property var speedK: ({ "sphere": 0.9, "cube": 0.7, "torus": 0.55 })
    readonly property var depth: ({ "sphere": 1, "cube": 1.4, "torus": 0.8 })
    property var cur: ({ "sphere": [0.36, 0.2, 0.05], "cube": [0.5, 0.17, 0.055], "torus": [0.64, 0.2, 0.055] })
    property var pulse: ({ "sphere": 0, "cube": 0, "torus": 0 })
    property var push: ({ "sphere": [0, 0], "cube": [0, 0], "torus": [0, 0] })
    property real pageShift: pageNo
    Behavior on pageShift { enabled: !scene.baking; NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

    property bool settled: false
    onTargetChanged: settled = false
    readonly property bool awake: !(scene.st === "aod" && scene.aodOff && !scene.baking) && scene.visible
    FrameAnimation {
        running: scene.awake && !scene.settled && !scene.baking
        onTriggered: scene.step(frameTime)
    }
    Timer {   // nothing is transitioning: the slow idle float doesn't need 60 fps
        interval: 50; repeat: true
        running: scene.awake && scene.settled && !scene.baking
        onTriggered: scene.step(0.05)
    }



    // idle motion: every rate is a whole multiple of 2π/8 s, so an 8 s baked loop closes seamlessly
    readonly property real omega: Math.PI * 2 / 8
    function floatAt(key, tt, amp) {
        var a = omega * tt
        if (key === "sphere") return [Math.cos(a) * amp * 0.6, Math.sin(2 * a) * amp]
        if (key === "cube") return [Math.cos(2 * a + 2) * amp * 0.6, Math.sin(a + 2) * amp]
        return [Math.cos(a + 4) * amp * 0.6, Math.sin(a + 4) * amp]
    }
    function rotAt(key, tt) {   // degrees
        var a = omega * tt, d = 57.29578
        if (key === "cube") return [(0.5 + Math.sin(a) * 0.22) * d, (0.6 + Math.sin(a + 1) * 0.3) * d, (0.3 + Math.sin(a + 2) * 0.1) * d]
        if (key === "torus") return [Math.sin(a) * 0.3 * d, Math.cos(a) * 0.35 * d, 0]
        return [Math.sin(2 * a) * 0.2 * d, 0, 0]
    }

    function step(dt) {
        if (baking) return
        dt = Math.min(dt, 0.1)
        t += dt * spd
        var VH = 6.3095                         // visible height at z=0 for fov 35 at distance 10
        var VW = VH * (w / h)
        var k = 1 - Math.exp(-dt * 3.7)
        var squeeze = wp ? 0.55 + 0.45 * Math.min(1, wp.hinge / 180) : 1
        var tx = wp ? wp.tiltX : 0, ty = wp ? wp.tiltY : 0
        var aod = st === "aod"
        var decay = Math.exp(-dt * 5)
        for (var i = 0; i < 3; i++) {
            var key = keys[i], c = cur[key], g = target[key], m = models[key]
            for (var j = 0; j < 3; j++) c[j] += (g[j] - c[j]) * k
            var f = floatAt(key, t, (aod ? 0.012 : 0.03) * VH)
            var r = rotAt(key, t)
            pulse[key] *= decay
            push[key][0] *= decay; push[key][1] *= decay
            m.position = Qt.vector3d((c[0] - 0.5) * VW * squeeze + f[0] + push[key][0]
                                     - pageShift * pageStep * VW * depth[key] + tx * 0.04 * VW * depth[key],
                                     (0.5 - c[1]) * VH + f[1] + push[key][1] - ty * 0.04 * VH * depth[key], 0)
            var s = c[2] * VH * (1 + pulse[key] * 0.12) * (1 - folderK * 0.06)
            m.scale = Qt.vector3d(s, s, s)
            m.eulerRotation = Qt.vector3d(r[0], r[1], r[2])
        }
        var dist = 0
        for (var q = 0; q < 3; q++) {
            var cc = cur[keys[q]], gg = target[keys[q]]
            for (var rr = 0; rr < 3; rr++) dist = Math.max(dist, Math.abs(gg[rr] - cc[rr]))
        }
        var calm = dist < 0.002 && Math.abs(blurNow - cssBlur) < 0.05 && Math.abs(pageShift - pageNo) < 0.01
                   && (folderK === 0 || folderK === 1)
                   && pulse.sphere < 0.01 && pulse.cube < 0.01 && pulse.torus < 0.01
        if (calm !== settled) settled = calm
    }

    // One baked frame: pose = blend(from at t=0, to at bT) with the same easing as the live transition.
    function bakeFrame() {
        var VH = 6.3095, VW = VH * (w / h)
        var A = poseOf(bFrom), B = poseOf(bTo), e = bE
        var ampA = (bFrom === "aod" ? 0.012 : 0.03) * VH, ampB = (bTo === "aod" ? 0.012 : 0.03) * VH
        var pg = pageOf(bFrom) + (pageOf(bTo) - pageOf(bFrom)) * e
        var bmp = (wp && wp.bakeBump !== undefined && wp.bakeBump >= 0) ? bumpCurve(wp.bakeBump) : 0
        for (var i = 0; i < 3; i++) {
            var key = keys[i], a = A[key], b = B[key], m = models[key]
            var c0 = a[0] + (b[0] - a[0]) * e, c1 = a[1] + (b[1] - a[1]) * e, c2 = a[2] + (b[2] - a[2]) * e
            var fa = floatAt(key, 0, ampA), fb = floatAt(key, bT, ampB)
            var ra = rotAt(key, 0), rb = rotAt(key, bT)
            m.position = Qt.vector3d((c0 - 0.5) * VW * (1 + 0.12 * bmp) + fa[0] * (1 - e) + fb[0] * e - pg * pageStep * VW * depth[key],
                                     (0.5 - c1) * VH * (1 + 0.08 * bmp) + fa[1] * (1 - e) + fb[1] * e, 0)
            var sz = c2 * VH * (1 + 0.30 * bmp)
            m.scale = Qt.vector3d(sz, sz, sz)
            var wob = (key === "cube" ? 22 : (key === "torus" ? -14 : 0)) * bmp
            m.eulerRotation = Qt.vector3d(ra[0] * (1 - e) + rb[0] * e, ra[1] * (1 - e) + rb[1] * e, ra[2] * (1 - e) + rb[2] * e + wob)
        }
    }
    Connections {
        target: scene.wp
        ignoreUnknownSignals: true
        function onBakeTickChanged() { if (scene.baking) scene.bakeFrame() }
    }

    // ---- geometry (ProceduralMesh with vertex colours) --------------------
    property var grad: ({ "cube": [], "torus": [], "sphere": [] })   // per-vertex gradient parameter
    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)) }

    function grid(P, N, T, I, nu, nv, fn) {   // fn(u,v) -> [x,y,z,nx,ny,nz,t]
        var base = P.length
        for (var j = 0; j <= nv; j++)
            for (var i = 0; i <= nu; i++) {
                var r = fn(i / nu, j / nv)
                P.push(Qt.vector3d(r[0], r[1], r[2])); N.push(Qt.vector3d(r[3], r[4], r[5])); T.push(r[6])
            }
        for (var jj = 0; jj < nv; jj++)
            for (var ii = 0; ii < nu; ii++) {
                var a = base + jj * (nu + 1) + ii, b = a + 1, c = a + nu + 1, d = c + 1
                I.push(a, c, b, b, c, d)
            }
    }

    function build(mesh, name, P, N, T, I) {
        grad[name] = T
        mesh.positions = P; mesh.normals = N; mesh.indexes = I
        paint(mesh, name)
    }
    function paint(mesh, name) {
        var a = Qt.color(pal[name][0]), b = Qt.color(pal[name][1]), T = grad[name], C = []
        for (var i = 0; i < T.length; i++) {
            var t = T[i]
            C.push(Qt.vector4d(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1))
        }
        mesh.colors = C
    }
    function repaint() {
        if (!cubeMesh.ready) return
        paint(cubeMesh, "cube"); paint(torusMesh, "torus"); paint(sphereMesh, "sphere")
    }

    function buildAll() {
        // rounded cube: box(1, 10 segments per side) pushed out to a 0.16 radius
        var P = [], N = [], T = [], I = []
        var faces = [
            [[1, 0, 0], [0, 0, -1], [0, 1, 0]], [[-1, 0, 0], [0, 0, 1], [0, 1, 0]],
            [[0, 1, 0], [1, 0, 0], [0, 0, -1]], [[0, -1, 0], [1, 0, 0], [0, 0, 1]],
            [[0, 0, 1], [1, 0, 0], [0, 1, 0]], [[0, 0, -1], [-1, 0, 0], [0, 1, 0]]
        ]
        for (var f = 0; f < 6; f++) {
            var F = faces[f]
            grid(P, N, T, I, 10, 10, function (u, v) {
                u -= 0.5; v -= 0.5
                var x = F[0][0] * 0.5 + F[1][0] * u + F[2][0] * v
                var y = F[0][1] * 0.5 + F[1][1] * u + F[2][1] * v
                var z = F[0][2] * 0.5 + F[1][2] * u + F[2][2] * v
                var nx = clamp(x, -0.34, 0.34), ny = clamp(y, -0.34, 0.34), nz = clamp(z, -0.34, 0.34)
                var dx = x - nx, dy = y - ny, dz = z - nz
                var l = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1
                dx /= l; dy /= l; dz /= l
                x = nx + dx * 0.16; y = ny + dy * 0.16; z = nz + dz * 0.16
                return [x, y, z, dx, dy, dz, clamp((x - y) * 0.8 + 0.5, 0, 1)]
            })
        }
        build(cubeMesh, "cube", P, N, T, I)

        // torus: R 0.32, tube 0.18, ring faces the camera
        P = []; N = []; T = []; I = []
        grid(P, N, T, I, 96, 48, function (u, v) {
            var a = u * Math.PI * 2, b = v * Math.PI * 2
            var x = (0.32 + 0.18 * Math.cos(b)) * Math.cos(a), y = (0.32 + 0.18 * Math.cos(b)) * Math.sin(a), z = 0.18 * Math.sin(b)
            return [x, y, z, Math.cos(b) * Math.cos(a), Math.cos(b) * Math.sin(a), Math.sin(b), clamp((0.5 - y) / 0.5, 0, 1)]
        })
        build(torusMesh, "torus", P, N, T, I)

        // sphere: radius 0.5
        P = []; N = []; T = []; I = []
        grid(P, N, T, I, 48, 48, function (u, v) {
            var ph = u * Math.PI * 2, th = v * Math.PI
            var x = -Math.cos(ph) * Math.sin(th), y = Math.cos(th), z = Math.sin(ph) * Math.sin(th)
            return [x * 0.5, y * 0.5, z * 0.5, x, y, z, x * 0.5 + 0.5]
        })
        build(sphereMesh, "sphere", P, N, T, I)
        cubeMesh.ready = true
    }
    Component.onCompleted: buildAll()

    // ---- scene -------------------------------------------------------------
    Rectangle { anchors.fill: parent; color: scene.bgColor }

    Item {
        id: stage
        anchors.fill: parent
        scale: 1.12                                  // hide blur bleeding at the edges
        opacity: scene.aodOff ? 0 : (scene.baking ? scene.poseOf(scene.bFrom).op + (scene.poseOf(scene.bTo).op - scene.poseOf(scene.bFrom).op) * scene.bE : scene.target.op)
        Behavior on opacity { enabled: !scene.baking; NumberAnimation { duration: 800 } }

        // The shapes are heavily blurred anyway, so the 3D is rendered at a fraction of the
        // screen resolution (MSAA + blur on ~12% of the pixels) and scaled up smoothly.
        // This is what keeps it light enough to run live.
        readonly property real rs: 0.35
        Item {
            id: small
            width: scene.w * stage.rs
            height: scene.h * stage.rs
            transformOrigin: Item.TopLeft
            scale: 1 / stage.rs
            layer.enabled: true
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: true
                blurMax: 64
                blur: Math.min(1, scene.blurNow * (scene.w / 412) * stage.rs / 48)
            }

        View3D {
            id: view
            anchors.fill: parent
            environment: SceneEnvironment {
                backgroundMode: SceneEnvironment.Transparent
                antialiasingMode: SceneEnvironment.MSAA
                antialiasingQuality: SceneEnvironment.High
            }
            PerspectiveCamera { position: Qt.vector3d(0, 0, 10); fieldOfView: 35; clipNear: 0.1; clipFar: 50 }
            DirectionalLight {
                eulerRotation: Qt.vector3d(-38, 28, 0)
                brightness: scene.dark ? 0.3 : 0.42
                ambientColor: scene.dark ? Qt.rgba(0.4, 0.4, 0.4, 1) : Qt.rgba(0.62, 0.62, 0.62, 1)
            }
            ProceduralMesh { id: cubeMesh;   property bool ready: false }
            ProceduralMesh { id: torusMesh }
            ProceduralMesh { id: sphereMesh }
            DefaultMaterial {
                id: mat
                vertexColorsEnabled: true
                diffuseColor: "white"
                lighting: DefaultMaterial.FragmentLighting
                specularAmount: 0.25
                specularRoughness: 0.45
                cullMode: Material.NoCulling
            }
            Model { id: sphereM; geometry: sphereMesh; materials: [mat] }
            Model { id: cubeM;   geometry: cubeMesh;   materials: [mat] }
            Model { id: torusM;  geometry: torusMesh;  materials: [mat] }
        }
        }
    }
    readonly property var models: ({ "sphere": sphereM, "cube": cubeM, "torus": torusM })

    // Touch / app click: the nearest shape bumps away from the finger. Folders soften + shrink.
    Connections {
        target: scene.wp
        ignoreUnknownSignals: true
        function onEvent(name, x, y) {
            if (name === "folder-open") { scene.folderK = 1; return }
            if (name === "folder-close") { scene.folderK = 0; return }
            if (name === "touch") scene.aodOff = false
            if (name !== "touch" && name !== "app-click") return
            var VH = 6.3095, VW = VH * (scene.w / scene.h), best = "", bd = 1e9, bx = 0, by = 0
            for (var i = 0; i < 3; i++) {
                var key = scene.keys[i], p = scene.models[key].position
                var dx = (0.5 + p.x / VW) - x, dy = (0.5 - p.y / VH) - y
                var d = dx * dx + dy * dy
                if (d < bd) { bd = d; best = key; bx = dx; by = dy }
            }
            scene.settled = false
            var l = Math.sqrt(bx * bx + by * by) || 1
            scene.pulse[best] = 1
            scene.push[best] = [bx / l * VW * 0.03, -by / l * VH * 0.03]
        }
    }
}
