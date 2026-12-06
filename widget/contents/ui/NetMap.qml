// The map: the router as a chip in the middle, a golden trace to each device, pulses that step along them.
// The traces are drawn once per reading; only the small pulses move, 10 times a second, and only while seen.
import QtQuick

Item {
    id: map
    property var devices: []
    property string picked: ""
    property bool live: true                 // false: nothing moves
    property var icons: ({})                 // what each kind of device looks like
    signal pick(string key)

    readonly property var others: devices.filter(d => d.role !== "router")
    readonly property var router: devices.find(d => d.role === "router") || null
    property int step: 0

    function ink(d) {
        return !d || !d.here ? "#5d4c78" : d.level >= 3 ? "#ff3c38" : d.level === 2 ? "#ff9f1c" : "#e0b341"
    }
    // where device i sits, and the corner of its trace (straight first, then 45 degrees, as on a board)
    function spot(i) {
        const n = Math.max(1, others.length), a = -Math.PI / 2 + 2 * Math.PI * (i + 0.5) / n
        const r = others[i] && others[i].here ? 1 : 0.86
        return { x: width / 2 + Math.cos(a) * r * Math.max(30, width / 2 - 62), y: height / 2 + Math.sin(a) * r * Math.max(24, height / 2 - 40) }
    }
    function bend(p) {
        const dx = p.x - width / 2, dy = p.y - height / 2, m = Math.min(Math.abs(dx), Math.abs(dy))
        return { x: p.x - Math.sign(dx) * m, y: p.y - Math.sign(dy) * m }
    }
    function along(i, f) {
        const c = { x: width / 2, y: height / 2 }, p = spot(i), b = bend(p)
        const l1 = Math.hypot(b.x - c.x, b.y - c.y), l2 = Math.hypot(p.x - b.x, p.y - b.y), l = f * (l1 + l2)
        const s = l < l1 ? [c, b, l1 ? l / l1 : 0] : [b, p, l2 ? (l - l1) / l2 : 0]
        return { x: s[0].x + (s[1].x - s[0].x) * s[2], y: s[0].y + (s[1].y - s[0].y) * s[2] }
    }
    // the pulses move while you look (hover) and for 20 s after the network changed; still otherwise (Plasma redraws less)
    property bool lively: true
    property string seen: ""
    function wake() { lively = true; nap.restart() }
    Timer { id: nap; interval: 20000; running: true; onTriggered: map.lively = false }
    HoverHandler { id: hover; onHoveredChanged: if (hovered) map.wake() }
    onDevicesChanged: {
        traces.requestPaint()
        const now = JSON.stringify(devices.map(d => [d.key, d.here, d.level]))
        if (now !== seen) { seen = now; wake() }
    }

    Timer { interval: 100; repeat: true; running: map.live && map.visible && (map.lively || hover.hovered); onTriggered: map.step = (map.step + 1) % 4800 }

    Canvas {
        id: traces
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const g = getContext("2d")
            g.reset()
            g.lineCap = "round"
            g.lineJoin = "round"
            g.fillStyle = "#2a1c42"
            for (let x = 14; x < width; x += 22)
                for (let y = 14; y < height; y += 22)
                    g.fillRect(x, y, 1.5, 1.5)
            for (let i = 0; i < map.others.length; i++) {
                const p = map.spot(i), b = map.bend(p), here = map.others[i].here
                for (const w of here ? [[7, 0.14], [2, 0.95]] : [[1.2, 0.6]]) {
                    g.globalAlpha = w[1]
                    g.strokeStyle = map.ink(map.others[i])
                    g.lineWidth = w[0]
                    g.beginPath()
                    g.moveTo(width / 2, height / 2)
                    g.lineTo(b.x, b.y)
                    g.lineTo(p.x, p.y)
                    g.stroke()
                }
            }
        }
    }
    Repeater {                               // pulses: quick for a device that answers quickly, two on a red one
        model: map.others.length
        Rectangle {
            required property int index
            readonly property var dev: map.others[index] || null
            readonly property int turn: dev && dev.ms > 20 ? 60 : dev && dev.ms > 5 ? 42 : 28
            readonly property var at: map.along(index, ((map.step + index * 11) % turn) / turn)
            visible: map.live && !!dev && dev.here
            width: 6; height: 6; radius: 3
            x: at.x - 3; y: at.y - 3
            color: dev && dev.level >= 3 ? "#ff8a80" : "#fff0c2"
        }
    }
    Rectangle {
        anchors.centerIn: parent
        width: 58; height: 38; radius: 6
        color: "#1d1130"
        border { width: 2; color: map.ink(map.router) }
        Text { anchors.centerIn: parent; text: (map.icons.router || "") + " router"; color: "#ffd88a"; font.pixelSize: 11; textFormat: Text.PlainText }
        MouseArea { anchors.fill: parent; onClicked: if (map.router) map.pick(map.router.key) }
    }
    Repeater {
        model: map.others.length
        Item {
            id: node
            required property int index
            readonly property var dev: map.others[index] || ({})
            readonly property var at: map.spot(index)
            x: at.x - 55; y: at.y - 13
            width: 110; height: 42
            opacity: dev.here ? 1 : 0.5
            Rectangle {
                id: pad
                anchors.horizontalCenter: parent.horizontalCenter
                width: 26; height: 26; radius: 13
                color: "#1d1130"
                border { width: node.dev.key === map.picked ? 4 : 2; color: map.ink(node.dev) }
                Text {
                    anchors.centerIn: parent
                    text: !node.dev.ok ? "!" : map.icons[node.dev.kind] || "·"
                    color: map.ink(node.dev); font { pixelSize: 10; bold: true }
                }
            }
            Text {
                anchors { top: pad.bottom; topMargin: 2; horizontalCenter: parent.horizontalCenter }
                width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: node.dev.role === "me" ? "this PC" : node.dev.label || ""
                textFormat: Text.PlainText
                color: "#d8c9f0"; font.pixelSize: 10
            }
            MouseArea { anchors.fill: parent; onClicked: map.pick(node.dev.key || "") }
        }
    }
}
