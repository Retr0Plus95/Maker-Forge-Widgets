// The cats on the bar: they walk along the tiles' top edges and the cat room's shelves, and jump between them.
// Steps of a Timer, not animations: a 240 Hz screen would redraw the whole bar for those.
import QtQuick

Item {
    id: cats
    property var kinds: []                // [{kind, name}], the ones your level has brought
    property var ledges: []               // [{x0, x1, y}], y is where the feet stand
    property bool rest: false
    property bool still: false            // no motion at all
    property real size: 56
    property bool alarm: false            // something is too hot: the cats are up
    readonly property var wide: ledges.filter(o => o.x1 - o.x0 > size * 0.8)
    property int beat: 0                  // one clock for all of them: the bar is drawn once a step, not once a cat
    signal cheer()
    // awake for 30 s after the mouse moved over the bar or something happened (a quest, a click, the start) and while
    // something is too hot; asleep otherwise: no steps, so Plasma doesn't redraw the bar 14 times a second all day
    property bool lively: true
    property bool airborne: false         // a cat mid-jump finishes it before they settle
    readonly property bool awake: lively || alarm
    function wake() { lively = true; nap.restart() }
    onCheer: wake()
    Timer { id: nap; interval: 30000; running: true; onTriggered: cats.lively = false }
    HoverHandler {
        id: hover
        property point was: Qt.point(-1, -1)
        onPointChanged: {
            const p = point.position
            if (!hovered || (p.x === was.x && p.y === was.y)) return
            was = Qt.point(p.x, p.y)
            cats.wake()
        }
    }
    Timer {
        interval: 70; repeat: true
        running: cats.visible && cats.kinds.length > 0 && !cats.rest && !cats.still && (cats.awake || cats.airborne)
        onTriggered: {
            cats.beat += 1
            let up = false
            for (let i = 0; i < herd.count; i++) { const c = herd.itemAt(i); if (c) { c.due(); up = up || !!c.hop } }
            cats.airborne = up
            if (!cats.awake && !up) for (let i = 0; i < herd.count; i++) { const c = herd.itemAt(i); if (c) c.settle() }
        }
    }

    // the ledges a cat at x, on ledge l, can jump to
    function reach(x, l) {
        return wide.filter(o => o !== l && Math.abs(o.y - l.y) <= 230 && Math.abs(o.y - l.y) > 2
                                  && x > o.x0 - 150 && x < o.x1 + 150)
    }
    function under(x, y) {                // the nearest ledge at or below a place
        let best = null
        for (const o of wide)
            if (x >= o.x0 - size / 2 && x <= o.x1 + size / 2 && o.y >= y - 4 && (!best || o.y < best.y)) best = o
        return best
    }
    Repeater {
        id: herd
        model: cats.kinds.length
        Item {
            id: cat
            required property int index
            readonly property var who: cats.kinds[index] || ({ kind: "blob", name: "" })
            readonly property real big: cats.size * (who.kitten ? 0.64 : 1)
            property real fx: -1          // feet, middle
            property real fy: 0
            property int dir: index % 2 ? -1 : 1
            property string mode: "sit"
            property int stay: 5 + index * 7
            property int tick: index * 3
            property string frame: "s0"
            property var on: null         // the ledge it stands on
            property var hop: null        // {x0, y0, x1, y1, to, n, i}
            width: big; height: big
            x: Math.round(fx - width / 2); y: Math.round(fy - height * 0.94)
            visible: fx >= 0 && cats.wide.length > 0
            Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("../images/critters/" + cat.who.kind + "-" + cat.frame + ".svg")
                sourceSize: Qt.size(32, 32)
                smooth: false
                mirror: cat.dir < 0
            }
            function land() {             // start, and after tiles moved: onto something that is there
                const all = cats.wide
                if (!all.length) { on = null; return }
                if (fx < 0 || cats.beat < 20) { on = all[(index * 5 + 1) % all.length]; fx = on.x0 + (on.x1 - on.x0) * (0.2 + (index * 37 % 60) / 100) }
                else on = cats.under(fx, fy) || all[index % all.length]
                fx = Math.max(on.x0 + width / 2, Math.min(on.x1 - width / 2, fx))
                fy = on.y
                hop = null
            }
            Connections { target: cats; function onLedgesChanged() { if (!cat.hop || !cats.ledges.some(o => o.x0 === cat.hop.to.x0 && o.y === cat.hop.to.y)) cat.land() } function onCheer() { cat.happy() } }
            Component.onCompleted: land()
            function happy() { if (!hop) { mode = "happy"; stay = 10 } }
            function settle() { if (!hop) { if (mode === "sleep") frame = "6"; else { mode = "sit"; frame = "s0" } } }
            function jump() {
                const there = on ? cats.reach(fx, on) : []
                if (!there.length) { mode = "walk"; stay = 20; return }
                const to = there[Math.floor(Math.random() * there.length)]
                const half = width / 2
                const tx = Math.max(to.x0 + half, Math.min(to.x1 - half, fx + (Math.random() - 0.5) * 120))
                dir = tx >= fx ? 1 : -1
                hop = { x0: fx, y0: fy, x1: tx, y1: to.y, to: to, n: 9 + Math.round(Math.abs(to.y - fy) / 40), i: -3 }
            }
            function pick() {
                const hour = new Date().getHours(), r = Math.random()
                if (cats.alarm) { if (r < 0.5) jump(); else { mode = "walk"; stay = 10 + Math.random() * 20 } }
                else if (hour >= 23 || hour < 6) { mode = "sleep"; stay = 60 }
                else if (r < 0.40) { mode = "walk"; stay = 15 + Math.random() * 40; if (Math.random() < 0.4) dir = -dir }
                else if (r < 0.62) jump()
                else if (r < 0.78) { mode = "sit"; stay = 15 + Math.random() * 30 }
                else if (r < 0.86) { mode = "wash"; stay = 14 }
                else if (r < 0.92) { mode = "stretch"; stay = 8 }
                else { mode = "sleep"; stay = 40 + Math.random() * 60 }
            }
            function step() {
                tick += 1
                if (hop) {
                    const h = hop
                    h.i += 1
                    if (h.i <= 0) { frame = "s5"; return }
                    const t = h.i / h.n, up = 22 + Math.max(0, h.y0 - h.y1) * 0.15
                    fx = h.x0 + (h.x1 - h.x0) * t
                    fy = h.y0 + (h.y1 - h.y0) * t - 4 * up * t * (1 - t)
                    frame = t < 0.55 ? "s6" : "s7"
                    if (h.i >= h.n) { on = h.to; fx = h.x1; fy = on.y; hop = null; mode = "land"; stay = 3 }
                    return
                }
                stay -= 1
                if (stay <= 0) { pick(); if (hop) return }
                if (mode === "walk" && on) {
                    frame = "s" + (1 + tick % 4)
                    fx += dir * big * 0.075
                    const half = width / 2
                    if (fx < on.x0 + half || fx > on.x1 - half) {
                        fx = Math.max(on.x0 + half, Math.min(on.x1 - half, fx))
                        if (Math.random() < 0.5) jump(); else dir = -dir
                    }
                } else if (mode === "land") frame = "s5"
                else if (mode === "sleep") frame = tick % 40 === 0 ? "13" : "6"
                else if (mode === "happy") frame = "14"
                else if (mode === "wash") frame = tick % 4 < 2 ? "s9" : "s8"
                else if (mode === "stretch") frame = stay > 4 ? "12" : "11"
                else frame = tick % 23 === 0 ? "s0" : "s8"
            }
            function due() {
                if (!visible) return
                const every = hop ? 1 : mode === "sleep" || mode === "sit" ? 6 : 2
                if (cats.beat % every === 0) step()
            }
            MouseArea { anchors { fill: parent; margins: parent.width * 0.18 } cursorShape: Qt.PointingHandCursor; onClicked: { cats.wake(); cat.happy() } }
        }
    }
}
