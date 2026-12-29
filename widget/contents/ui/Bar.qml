// The bar itself. It fits any size: tiles wrap into rows, and each shows as much as its own size allows.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: bar
    required property BarData sensors
    required property TodoStore todo
    required property var config
    signal popOut(string key, real x, real y, real w, real h)
    function pop(key, item, x, y) {
        const p = item.mapToItem(null, x, y)          // the desktop fills its window: the same as a place on that screen
        popOut(key, p.x, p.y, item.width, item.height)
        change(key, { on: false })
    }
    function ago(t) { const s = Math.max(0, Date.now() / 1000 - t); return s < 3600 ? Math.floor(s / 60) + "m" : s < 86400 ? Math.floor(s / 3600) + "h" : Math.floor(s / 86400) + "d" }
    property bool arranging: false             // tiles can be dragged, resized, hidden and added
    property bool framed: true
    property bool allOpen: false               // the list of every sensor
    property int picking: -1                   // the free slot a sensor is being picked for
    readonly property QtObject pal: QtObject { // AiKonsole's colours, on a light or dark Plasma theme
        readonly property color bg: "#1f1e1d"
        readonly property color card: "#2a2826"
        readonly property color line: "#3a3734"
        readonly property color fg: "#ece6df"
        readonly property color dim: "#a39d94"
        readonly property color accent: "#d97757"
        readonly property color gold: "#f0c674"
        readonly property color green: "#8fbf7f"
        readonly property color red: "#e06c5f"
    }

    readonly property var d: sensors.now
    readonly property bool ready: !!d.cpu
    readonly property real gu: Kirigami.Units.gridUnit
    readonly property var hues: ({ now: "#ff9f5a", cpu: "#ff7a59", cores: "#ffb347", gpu: "#7ddf8a", mem: "#ffd75e", fans: "#4fd6e0", temps: "#ff6b7d",
                                   net: "#5aa9ff", disk: "#b48cff", ai: "#ff8fc7", system: "#4be0b0", projects: "#e07bff", screens: "#ffe27a",
                                   todo: "#ffcf7a", slot: "#9ad0c2" })
    readonly property color blue: "#6ea0d2"
    readonly property color violet: "#b79bd6"
    readonly property int small: Kirigami.Theme.smallFont.pixelSize
    readonly property var tileParts: ({ cpu: cpuTile, cores: coresTile, gpu: gpuTile, mem: memTile, fans: fansTile, temps: tempsTile,
                                    net: netTile, disk: diskTile, ai: aiTile, now: nowTile, system: systemTile,
                                    projects: projectsTile, screens: screensTile, lan: lanTile, cats: catsTile, radio: radioTile, tv: tvTile, tv2: tv2Tile, tv3: tv3Tile, tv4: tv4Tile, lyrics: lyricsTile })
    readonly property bool hasTodo: "@MFW_TODO@" !== ""      // the to-do tile needs AiKonsole
    readonly property var parts: hasTodo ? Object.assign({ todo: todoTile }, tileParts) : tileParts
    // two rows of small ones, the televisions below
    readonly property string first: "now:1x1,cpu:1x1,cores:1x1,gpu:1x1,mem:1x1,fans:1x1,net:1x1,disk:1x1,ai:1x1,system:1x1,projects:1x1,"
                                    + "screens:1x1,cats:1x1,slot0:1x1,tv:3x3,tv2:3x3,temps:1x3,-lyrics:2x2,-tv3:3x3,-tv4:3x3,lan:4x4,-todo:3x3,-radio:4x1"
    property bool lyricsTileOn: false          // the song's words are asked for while somebody shows them
    Binding { target: bar.sensors; property: "lyricsOn"; value: bar.lyricsTileOn || area.sung }
    Binding { target: bar.sensors; property: "queueOn"; value: area.deck }
    property string tvShows: ""                // the first television's channel and whether a set shows the printer
    property bool printer1: false
    property bool printer2: false
    property bool printer3: false
    property bool printer4: false
    Binding { target: bar.sensors; property: "printerOn"; value: bar.printer1 || bar.printer2 || bar.printer3 || bar.printer4 }
    readonly property int fine: 4              // steps in a cell: tiles are sized and laid in quarters of one
    readonly property bool single: !!config.only && !!parts[config.only]      // one tile as a widget of its own
    property var trial: null                   // the layout while a tile is being dragged or resized
    // the layout: [{key, w, h, on}] in order. Tiles that are new in an update come last, shown.
    readonly property var layout: {
        if (trial) return trial
        if (single) return [{ key: config.only, w: 1, h: 1, on: true, x: 0, y: 0 }]
        const out = [], f = /(^|,)fine:/.test(config.layout) ? 1 : fine      // a layout from before the quarters: whole cells
        for (const part of (config.layout || first).split(",")) {
            const x = part.match(/^(-?)(\w+):(\d+)x(\d+)(?:@(\d+)\.(\d+))?$/)      // @column.row: where you put it
            if (x && (parts[x[2]] || /^slot\d+$/.test(x[2])) && !out.some(o => o.key === x[2]))
                out.push({ key: x[2], w: Math.max(1, Math.min(24 * fine, +x[3] * f)), h: Math.max(1, Math.min(12 * fine, +x[4] * f)), on: !x[1],
                           x: x[5] === undefined ? -1 : Math.min(30 * fine, +x[5] * f), y: x[6] === undefined ? -1 : Math.min(60 * fine, +x[6] * f) })
        }
        for (const k of Object.keys(parts))
            if (!out.some(o => o.key === k)) out.push({ key: k, w: fine, h: fine, x: -1, y: -1, on: !["todo", "radio", "tv3", "tv4", "lyrics"].includes(k) })      // those have places of their own
        return out
    }
    function save(list, first_) {              // with the place each one has now, so nothing moves by itself afterwards
        const at = place(list, system.cols, first_).at
        trial = null
        config.layout = "fine:" + fine + "x" + fine + "," + list.map(o => {
            const p = at[o.key]
            return (o.on ? "" : "-") + o.key + ":" + o.w + "x" + o.h + (p ? "@" + p.x + "." + p.y : o.x >= 0 ? "@" + o.x + "." + o.y : "")
        }).join(",")
    }
    readonly property var keys: layout.map(o => o.key).sort()      // a fixed order: moving a tile never rebuilds it
    readonly property bool noGpu: ready && !d.gpu      // a property of its own: only a change of it lays the tiles out again, not every reading
    function has(k) { return !(k === "gpu" && noGpu) }
    // Where each tile goes: where you put it; gaps stay. The one in your hand goes first, and what it lies on moves to
    // the nearest free place. Tiles without a place take the first free one.
    function place(list, cols, first_) {
        const used = {}, at = {}
        let rows = 1
        function free(x, y, w, h) {
            for (let j = 0; j < h; j++)
                for (let i = 0; i < w; i++)
                    if (used[(x + i) + "," + (y + j)]) return false
            return true
        }
        function put(o, x, y, w) {
            for (let j = 0; j < o.h; j++)
                for (let i = 0; i < w; i++) used[(x + i) + "," + (y + j)] = true
            at[o.key] = { x: x, y: y, w: w, h: o.h }
            rows = Math.max(rows, y + o.h)
        }
        const shown = list.filter(o => o.on && has(o.key)), set = shown.filter(o => o.x >= 0)
        set.sort((a, b) => (b.key === first_) - (a.key === first_))
        const pushed = []
        for (const o of set) {
            const w = Math.min(o.w, cols), x = Math.min(o.x, cols - w)
            if (free(x, o.y, w, o.h)) put(o, x, o.y, w)
            else pushed.push(o)
        }
        for (const o of pushed) {
            const w = Math.min(o.w, cols)
            let best = null, cost = 1e9
            for (let y = 0; y < 90 * fine; y++) {
                if (1.5 * Math.abs(y - o.y) >= cost) continue
                for (let x = 0; x + w <= cols; x++) {
                    const c = Math.abs(x - o.x) + 1.5 * Math.abs(y - o.y)
                    if (c < cost && free(x, y, w, o.h)) { cost = c; best = [x, y] }
                }
            }
            put(o, best[0], best[1], w)
        }
        for (const o of shown.filter(q => q.x < 0)) {
            const w = Math.min(o.w, cols)
            let done = false
            for (let y = 0; !done; y++)
                for (let x = 0; !done && x + w <= cols; x++)
                    if (free(x, y, w, o.h)) { put(o, x, y, w); done = true }
        }
        return { at: at, rows: rows }
    }
    function change(key, what) { save(layout.map(o => o.key === key ? Object.assign({}, o, what) : o)) }
    function addSlot() {
        let i = 0
        while (layout.some(o => o.key === "slot" + i)) i += 1
        save(layout.concat([{ key: "slot" + i, w: fine, h: fine, on: true, x: -1, y: -1 }]))
    }
    readonly property var names: ({ cpu: "CPU", cores: "Cores", gpu: "GPU", mem: "Memory", fans: "Fans", temps: "Heat", net: "Network", disk: "Drives",
                                    ai: "AI", now: "Clock", system: "System", projects: "Projects", screens: "Monitors", todo: "To-do", lan: "Home network", cats: "Cat room",
                                    radio: "Spotify", tv: "Television", tv2: "Television 2", tv3: "Television 3", tv4: "Television 4", lyrics: "Lyrics" })
    readonly property var pins: {              // what each free slot shows: a sensor's id, or ""
        const a = (config.pins || "").split("|")
        while (a.length < 24) a.push("")
        return a
    }
    onPinsChanged: sensors.pins = pins
    Component.onCompleted: sensors.pins = pins
    function pin(i, id) {
        const a = pins.slice()
        a[i] = id
        config.pins = a.join("|")
        picking = -1
        allOpen = false
    }
    function sensor(id) { return ready && id ? d.all.find(x => x.id === id) || null : null }
    function show(s) {                         // a reading with its unit
        if (!s) return "–"
        if (s.unit === "B") return size(s.value)
        if (s.unit === "B/s") return size(s.value, true)
        const v = s.unit === "V" ? s.value.toFixed(2) : Math.abs(s.value) < 10 && s.value % 1 ? s.value.toFixed(1) : Math.round(s.value)
        return v + (s.unit === "%" || s.unit === "°" || !s.unit ? s.unit : " " + s.unit)
    }
    property real clock: 0                     // one clock for every fan: they all turn in the same picture
    Timer {
        interval: 42; repeat: true
        running: bar.fansTurn && bar.visible && (bar.d.fans || []).length > 0 && bar.fansLively
        onTriggered: bar.clock = Date.now()
    }
    // the fans turn for 30 s after it starts and after the mouse last moved over the bar; still otherwise. A mouse that
    // only lies there doesn't count: it kept the whole monitor redrawn 24 times a second
    property bool fansLively: true
    Timer { id: fanNap; interval: 30000; running: true; onTriggered: bar.fansLively = false }
    HoverHandler {
        id: barHover
        property point was: Qt.point(-1, -1)      // Qt tells of the same place again after each picture
        onPointChanged: {
            const p = point.position
            if (!hovered || (p.x === was.x && p.y === was.y)) return
            was = Qt.point(p.x, p.y)
            bar.fansLively = true
            fanNap.restart()
        }
    }
    readonly property bool fansTurn: config.fanMotion !== 2 && !sensors.locked

    function size(n, per) {                    // 1536 → "1.5 KB"
        const u = ["B", "KB", "MB", "GB", "TB"]
        let i = 0
        n = n || 0
        while (n >= 1024 && i < 4) { n /= 1024; i += 1 }
        return (i === 0 || n >= 100 ? Math.round(n) : n.toFixed(1)) + " " + u[i] + (per ? "/s" : "")
    }
    function heat(v, warm, hot, base) { return v >= hot ? pal.red : v >= warm ? pal.gold : base }
    readonly property var guard: d.heat || ({ level: "ok", items: [], held: false, said: "" })
    readonly property string heatLevel: guard.level
    property real hushed: 0                    // "OK": quiet for ten minutes, unless it gets worse
    property string hushedAt: ""
    readonly property bool warns: ready && sensors.fresh && (heatLevel !== "ok" || guard.held)
                                  && !(sensors.tick >= 0 && hushedAt === heatLevel && Date.now() < hushed)
    // the cats your level brought, then the neighbours (four at most)
    readonly property string herdOf: JSON.stringify(d.cats || [])
    readonly property var herd: {
        const all = JSON.parse(herdOf).concat([["snow", "Snow"], ["misty", "Misty"], ["cream", "Biscuit"], ["socks", "Socks"], ["cocoa", "Cocoa"], ["sable", "Sable"]]
                                              .map(c => ({ kind: c[0], name: c[1] })))
        const out = []
        for (let i = 0; i < Math.min(config.catCount, 4); i++)      // four at most: each one costs redraws out.push(Object.assign({}, all[i % all.length], { kitten: i >= all.length }))
        return out
    }
    function hotness(t) {                      // a temperature against its own limit
        const top = t.high || 95
        return heat(t.value, top * 0.8, top * 0.92, pal.green)
    }
    function span(s) {
        const m = Math.floor((s || 0) / 60), h = Math.floor(m / 60), dd = Math.floor(h / 24)
        return dd ? dd + " d " + h % 24 + " h" : h ? h + " h " + m % 60 + " min" : m + " min"
    }

    // ------------------------------------------------------------ parts
    component Label: Text {                    // plain: names of programs, drives and models are data, never markup
        textFormat: Text.PlainText
        color: bar.pal.dim
        font.pixelSize: bar.small
        elide: Text.ElideRight
    }

    component Tool: Rectangle {                // a small button: icon or word
        id: tool
        property string icon: ""
        property string word: ""
        property string tip: ""
        property color tint: bar.pal.fg
        signal clicked()
        implicitHeight: 22
        implicitWidth: Math.max(24, toolRow.implicitWidth + 10)
        radius: 6
        color: toolMouse.containsMouse ? "#4a4440" : bar.pal.line
        Row {
            id: toolRow
            anchors.centerIn: parent
            spacing: 4
            Kirigami.Icon {
                visible: tool.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                source: tool.icon
                isMask: true
                color: tool.tint
            }
            Text {
                visible: tool.word !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: tool.word
                color: tool.tint
                font.pixelSize: bar.small
            }
        }
        MouseArea {
            id: toolMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tool.clicked()
        }
        PlasmaComponents.ToolTip.text: tip
        PlasmaComponents.ToolTip.visible: tip !== "" && toolMouse.containsMouse
    }

    component Meter: Rectangle {
        id: meter
        property real part: 0
        property color tint: bar.pal.accent
        implicitHeight: 6
        radius: 3
        color: bar.pal.line
        Rectangle {
            height: parent.height
            radius: 3
            width: parent.width * Math.max(0, Math.min(1, meter.part || 0))
            color: meter.tint
        }
    }

    component Graph: Canvas {                  // one or two lines, two minutes back
        id: graph
        property var a: []
        property var b: []
        property color ca: bar.pal.accent
        property color cb: bar.pal.gold
        property real least: 1024              // …but never zoomed in further than this
        property real most: 0                   // 0: as high as the highest value
        readonly property int tick: bar.sensors.tick
        onTickChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        function line(c, list, color, max, fill) {
            if (list.length < 2)
                return
            const step = width / (bar.sensors.keep - 1), x0 = width - (list.length - 1) * step
            c.beginPath()
            for (let i = 0; i < list.length; i++) {
                const y = height - 1 - (height - 3) * Math.min(1, list[i] / max)
                if (i) c.lineTo(x0 + i * step, y); else c.moveTo(x0, y)
            }
            c.strokeStyle = color
            c.lineWidth = 1.5
            c.stroke()
            if (fill) {
                c.lineTo(width, height); c.lineTo(x0, height); c.closePath()
                c.fillStyle = Qt.rgba(color.r, color.g, color.b, 0.16)
                c.fill()
            }
        }
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.strokeStyle = Qt.rgba(1, 1, 1, 0.06)
            c.lineWidth = 1
            for (let k = 1; k < 4; k++) {
                c.beginPath(); c.moveTo(0, Math.round(height * k / 4) + 0.5); c.lineTo(width, Math.round(height * k / 4) + 0.5); c.stroke()
            }
            const max = most || Math.max(least, ...a, ...b) * 1.1
            line(c, a, ca, max, true)
            line(c, b, cb, max, false)
        }
    }

    component Tile: Rectangle {
        id: tile
        property string title: ""
        property string value: ""
        property color hue: bar.pal.dim
        property color tint: hue
        property string note: ""
        default property alias content: inside.data
        property alias tools: toolsRow.data
        readonly property bool tall: height > bar.gu * 6.5
        radius: 10
        color: empty ? "transparent" : bar.pal.card
        border.color: bar.pal.line
        clip: true
        property bool empty: false
        property bool bare: false
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: tile.bare ? 2 : 8
            spacing: tile.bare ? 0 : 4
            RowLayout {
                visible: !tile.bare
                Layout.fillWidth: true
                spacing: 6
                Label { text: tile.title; color: tile.hue; font.bold: true; Layout.preferredWidth: Math.max(0, Math.min(implicitWidth, tile.width - 34 - big.implicitWidth - toolsRow.width)) }
                Text {
                    id: big
                    text: tile.value
                    color: tile.tint
                    font.bold: true
                    font.pixelSize: bar.small + 6
                }
                Label { Layout.fillWidth: true; text: tile.tall ? "" : tile.note; horizontalAlignment: Text.AlignRight }
                Row { id: toolsRow; spacing: 4 }
            }
            Text {                             // the second most important numbers: a line of their own when there is room
                Layout.fillWidth: true
                visible: tile.tall && tile.note !== ""
                text: tile.note
                color: bar.pal.fg
                elide: Text.ElideRight
                font.bold: true
                font.pixelSize: bar.small + 1
            }
            ColumnLayout {
                id: inside
                Layout.minimumWidth: 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 4
            }
        }
    }

    component Slider: Item {                   // drag, click or wheel
        id: slider
        property string icon: ""
        property real value: 0
        property string tip: ""
        property bool off: false
        property real drag: -1
        signal picked(int v)
        signal iconClicked()
        implicitWidth: bar.gu * 6; implicitHeight: 22
        RowLayout {
            anchors.fill: parent
            spacing: 5
            Tool { icon: slider.icon; tip: slider.tip; tint: slider.off ? bar.pal.red : bar.pal.fg; onClicked: slider.iconClicked() }
            Item {
                Layout.fillWidth: true
                implicitHeight: 22
                Meter {
                    id: track
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
                    part: (slider.drag >= 0 ? slider.drag : slider.value) / 100
                    tint: slider.off ? bar.pal.dim : bar.pal.accent
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function at(x) { return Math.max(0, Math.min(100, Math.round(100 * x / width))) }
                    onPressed: (m) => slider.drag = at(m.x)
                    onPositionChanged: (m) => { if (pressed) slider.drag = at(m.x) }
                    onReleased: { slider.picked(slider.drag); settle.restart() }
                    onWheel: (w) => {
                        slider.drag = Math.max(0, Math.min(100, (slider.drag >= 0 ? slider.drag : slider.value) + (w.angleDelta.y > 0 ? 5 : -5)))
                        wheelDone.restart()
                    }
                }
                Timer { id: wheelDone; interval: 250; onTriggered: { slider.picked(slider.drag); settle.restart() } }
                Timer { id: settle; interval: 2500; onTriggered: slider.drag = -1 }
            }
            Label { text: Math.round(slider.drag >= 0 ? slider.drag : slider.value) + "%"; Layout.preferredWidth: bar.gu * 2 }
        }
    }

    // ------------------------------------------------------------ the tiles
    Component {
        id: cpuTile
        Tile {
            title: "CPU"
            value: bar.ready ? Math.round(bar.d.cpu.util) + "%" : "…"
            tint: bar.heat(bar.ready ? bar.d.cpu.util : 0, 75, 90, bar.pal.accent)
            note: bar.ready ? (bar.d.cpu.temp ? Math.round(bar.d.cpu.temp) + "°" : "")
                              + (bar.d.cpu.mhz ? "  " + (bar.d.cpu.mhz / 1000).toFixed(2) + " GHz" : "")
                              + (bar.d.cpu.volt ? "  " + bar.d.cpu.volt.toFixed(2) + " V" : "")
                              + (bar.d.cpu.watts ? "  " + Math.round(bar.d.cpu.watts) + " W" : "") : ""
            tools: Tool { icon: "view-list-details"; tip: "The programs using the processor most"; onClicked: bar.sensors.showTop("cpu") }
            Row {                              // every core
                id: cores
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 3
                Repeater {
                    model: bar.ready ? bar.d.cpu.cores.length : 0
                    Item {
                        required property int index
                        readonly property real v: bar.ready ? (bar.d.cpu.cores[index] || {}).util || 0 : 0
                        width: (cores.width - 3 * (bar.d.cpu.cores.length - 1)) / bar.d.cpu.cores.length
                        height: cores.height
                        Rectangle { anchors.fill: parent; radius: 3; color: bar.pal.line; opacity: 0.45 }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: Math.max(2, parent.height * parent.v / 100)
                            radius: 3
                            color: bar.heat(parent.v, 75, 90, bar.pal.accent)
                        }
                        HoverHandler { id: coreHover }
                        PlasmaComponents.ToolTip.text: "Thread " + (index + 1) + ": " + Math.round(v) + "%"
                        PlasmaComponents.ToolTip.visible: coreHover.hovered
                    }
                }
            }
            Graph { visible: parent && parent.height > bar.gu * 5; Layout.fillWidth: true; Layout.preferredHeight: bar.gu * 2.2
                    a: bar.sensors.hist.cpu; most: 100 }
            RowLayout {
                Layout.fillWidth: true
                visible: parent && parent.height > bar.gu * 3
                Rectangle {                    // lit while the processor runs above its base clock
                    readonly property var b: bar.ready ? bar.d.cpu.boost : ({})
                    visible: b.on !== null && b.on !== undefined
                    implicitWidth: boostText.implicitWidth + 10
                    implicitHeight: boostText.implicitHeight + 2
                    radius: height / 2
                    color: b.boosting ? Qt.rgba(0.94, 0.78, 0.45, 0.22) : bar.pal.line
                    Text { id: boostText; anchors.centerIn: parent; font.pixelSize: bar.small
                           text: parent.b.on ? "boost" : "boost off"; color: parent.b.boosting ? bar.pal.gold : bar.pal.dim }
                    HoverHandler { id: boostHover }
                    PlasmaComponents.ToolTip.text: "Base " + ((b.base || 0) / 1000).toFixed(1) + " GHz, up to " + ((b.max || 0) / 1000).toFixed(1)
                                                   + " GHz, fastest now " + ((b.now || 0) / 1000).toFixed(2) + " GHz · " + (b.governor || "")
                    PlasmaComponents.ToolTip.visible: boostHover.hovered
                }
                Label {
                    Layout.fillWidth: true
                    visible: bar.ready && bar.d.cpu.slowed > 0
                    color: bar.pal.red
                    text: bar.ready ? "slowed by heat ×" + bar.d.cpu.slowed : ""
                }
                Item { Layout.fillWidth: true }
            }
            Label {
                Layout.fillWidth: true
                visible: parent && parent.height > bar.gu * 4
                text: bar.ready ? "load " + bar.d.cpu.load.join("  ") + "   up " + bar.span(bar.d.uptime) : ""
            }
        }
    }
    Component {
        id: gpuTile
        Tile {
            readonly property var g: bar.d.gpu || ({})
            title: "GPU"
            value: bar.d.gpu ? g.util + "%" : "–"
            tint: bar.heat(g.util || 0, 101, 101, bar.pal.green)
            note: bar.d.gpu ? g.temp + "°  " + Math.round(g.watts || 0) + "/" + Math.round(g.watts_max || 0) + " W" : ""
            tools: Tool { icon: "edit-clear-all"; tip: "Free the graphics memory: put the local models away (they load again when needed)"
                          onClicked: bar.sensors.act("free") }
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6
                Graph { Layout.fillWidth: true; Layout.fillHeight: true; a: bar.sensors.hist.gpu; ca: bar.pal.green; most: 100 }
            }
            Meter {
                Layout.fillWidth: true
                part: g.vram_total ? g.vram_used / g.vram_total : 0
                tint: bar.heat(100 * part, 85, 95, bar.pal.green)
            }
            Label {
                Layout.fillWidth: true
                text: g.vram_total ? (g.vram_used / 1073741824).toFixed(1) + " of " + bar.size(g.vram_total) : ""
            }
            Label {
                Layout.fillWidth: true
                visible: parent && parent.height > bar.gu * 7
                color: g.slowed ? bar.pal.gold : bar.pal.dim
                text: g.slowed ? "held back: " + g.slowed : (g.mhz || 0) + " of " + (g.mhz_max || 0) + " MHz  P" + g.pstate
            }
        }
    }
    Component {
        id: memTile
        Tile {
            readonly property var m: bar.d.mem || ({})
            readonly property real part: m.total ? m.used / m.total : 0
            title: "RAM"
            value: m.total ? Math.round(100 * part) + "%" : "…"
            tint: bar.heat(100 * part, 80, 92, bar.pal.gold)
            tools: Tool { icon: "view-list-details"; tip: "The programs using the most memory"; onClicked: bar.sensors.showTop("mem") }
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Canvas {                       // the ring
                    id: ring
                    readonly property real side: Math.min(parent.width, parent.height)
                    anchors.centerIn: parent
                    width: side; height: side
                    visible: side > 34
                    readonly property int tick: bar.sensors.tick
                    onTickChanged: requestPaint()
                    onSideChanged: requestPaint()
                    onPaint: {
                        const c = getContext("2d"), w = Math.max(4, side / 11), r = side / 2 - w
                        if (r <= 0) return
                        c.reset()
                        c.lineWidth = w
                        c.lineCap = "round"
                        c.strokeStyle = bar.pal.line
                        c.beginPath(); c.arc(side / 2, side / 2, r, 0, 2 * Math.PI); c.stroke()
                        c.strokeStyle = tint
                        c.beginPath(); c.arc(side / 2, side / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * part); c.stroke()
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: ring.side > 62
                        text: m.total ? (m.used / 1073741824).toFixed(1) : ""
                        color: bar.pal.fg
                        font.bold: true
                        font.pixelSize: ring.side / 5
                    }
                }
            }
            Label { Layout.fillWidth: true; text: m.total ? bar.size(m.used) + " of " + bar.size(m.total) : "" }
            Label {
                Layout.fillWidth: true
                visible: parent && parent.height > bar.gu * 4
                text: m.total ? "cache " + bar.size(m.cache) + "   swap " + bar.size(m.swap_used) : ""
            }
        }
    }
    Component {
        id: coresTile
        Tile {
            id: coreTile
            readonly property var list: bar.ready ? bar.d.cpu.cores : []
            title: "Cores"
            Grid {                             // one cell a thread: load, clock, its core's temperature
                id: coreGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                columns: {                     // as many as fit, in full rows
                    const n = Math.max(1, coreTile.list.length), most = Math.max(1, Math.min(n, Math.floor((width + 3) / (bar.gu * 2.8))))
                    for (let c = most; c > 1; c--) if (n % c === 0) return c
                    return most
                }
                readonly property int lines: Math.max(1, Math.ceil(coreTile.list.length / columns))
                spacing: 3
                Repeater {
                    model: coreTile.list.length
                    Rectangle {
                        id: cell
                        required property int index
                        readonly property var c: coreTile.list[index] || ({})
                        width: (coreGrid.width - 3 * (coreGrid.columns - 1)) / coreGrid.columns
                        height: (coreGrid.height - 3 * (coreGrid.lines - 1)) / coreGrid.lines
                        radius: 4
                        color: "#332f2c"
                        clip: true
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: parent.height * (cell.c.util || 0) / 100
                            color: Qt.hsva(0.36 * (1 - Math.min(100, cell.c.util || 0) / 100), 0.75, 0.95, 1)      // calm green … busy red
                            opacity: 0.55
                        }
                        Column {
                            anchors.centerIn: parent
                            Text { anchors.horizontalCenter: parent.horizontalCenter; color: bar.pal.fg; font.bold: true
                                   font.pixelSize: bar.small; text: Math.round(cell.c.util || 0) + "%" }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: bar.small - 1; color: bar.pal.dim
                                   visible: cell.height > bar.gu * 1.9 && !!cell.c.mhz; text: (cell.c.mhz / 1000).toFixed(2) + " G" }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: bar.small - 1
                                   visible: cell.height > bar.gu * 2.7 && !!cell.c.temp; text: Math.round(cell.c.temp || 0) + "°"
                                   color: bar.hotness({ value: cell.c.temp || 0, high: bar.d.cpu ? bar.d.cpu.temp_high : 100 }) }
                        }
                        HoverHandler { id: cellHover }
                        PlasmaComponents.ToolTip.text: "Thread " + (index + 1) + ", core " + ((cell.c.core || 0) + 1) + ": " + Math.round(cell.c.util || 0)
                                                       + "%, " + (cell.c.mhz || "–") + " MHz, " + (cell.c.temp || "–") + "°, slowed by heat "
                                                       + (cell.c.slowed || 0) + " times"
                        PlasmaComponents.ToolTip.visible: cellHover.hovered
                    }
                }
            }
        }
    }
    Component {
        id: fansTile
        Tile {
            id: cool
            readonly property var fans: bar.d.fans || []
            title: "Fans"
            tools: Tool { icon: "view-list-tree"; tip: "Every sensor"; onClicked: { bar.sensors.topBy = ""; bar.picking = -1; bar.allOpen = !bar.allOpen } }
            Grid {
                id: fanFlow
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6
                readonly property int n: Math.max(1, cool.fans.length)
                // as many a row as makes them biggest
                columns: {
                    let best = 1, big = 0
                    for (let k = 1; k <= n; k++) {
                        const side = Math.min((width - 6 * (k - 1)) / k, height / Math.ceil(n / k) - bar.gu * 1.1)
                        if (side > big) { big = side; best = k }
                    }
                    return best
                }
                readonly property real side: Math.max(20, Math.min(110, (width - 6 * (columns - 1)) / columns, height / Math.ceil(n / columns) - bar.gu * 1.1))
                Repeater {
                    model: cool.fans.length
                    Column {
                        id: one
                        required property int index
                        readonly property var f: cool.fans[index] || ({})
                        readonly property bool known: f.rpm !== null && f.rpm !== undefined
                        Fan {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: fanFlow.side; height: fanFlow.side
                            rpm: one.known ? one.f.rpm : (one.f.pct || 0) * 22      // only a share is known: about right
                            scale10: bar.config.fanMotion === 1 ? 0.1 : 1
                            rim: bar.pal.line
                            moving: bar.fansTurn
                            now: bar.clock
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: bar.pal.fg
                            font.pixelSize: bar.small
                            text: one.known ? one.f.rpm + (fanFlow.side > 70 ? " rpm" : "") : one.f.pct + "%"
                        }
                        HoverHandler { id: fanHover }
                        PlasmaComponents.ToolTip.text: (f.name || "") + (f.pct !== null && f.pct !== undefined ? ": " + f.pct + "%" : "")
                        PlasmaComponents.ToolTip.visible: fanHover.hovered
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                visible: !!bar.d.missing && cool.height > bar.gu * 8
                text: bar.d.missing ? "ⓘ more sensors…" : ""
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { bar.sensors.topBy = ""; bar.picking = -1; bar.allOpen = true } }
            }
        }
    }
    Component {
        id: tempsTile
        Tile {
            id: heatTile
            readonly property var list: (bar.d.temps || []).map(t => ({ name: t.name, value: t.value, high: t.high, unit: "°" }))
                                        .concat((bar.d.volts || []).map(v => ({ name: v.name, value: v.value, high: null, unit: "V" })))
            title: "Heat" + (bar.d.volts && bar.d.volts.length ? " and volts" : "")
            Flickable {                        // every one; scrolls when there are more than fit
                id: heatFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentHeight: heatRows.implicitHeight
                Grid {
                    id: heatRows
                    width: heatFlick.width
                    columns: Math.max(1, Math.floor(width / (bar.gu * 7.5)))
                    columnSpacing: 8
                    rowSpacing: 2
                    Repeater {
                        model: heatTile.list.length
                        Item {
                            id: heatRow
                            required property int index
                            readonly property var t: heatTile.list[index] || ({ name: "", value: 0 })
                            width: (heatRows.width - 8 * (heatRows.columns - 1)) / heatRows.columns
                            height: bar.small + 8
                            RowLayout {
                                width: parent.width
                                Label { Layout.fillWidth: true; text: heatRow.t.name }
                                Text { font.pixelSize: bar.small; font.bold: true
                                       color: heatRow.t.unit === "V" ? bar.blue : bar.hotness(heatRow.t)
                                       text: heatRow.t.unit === "V" ? heatRow.t.value.toFixed(2) + " V" : Math.round(heatRow.t.value) + "°" }
                            }
                            Meter { anchors.bottom: parent.bottom; width: parent.width; implicitHeight: 2; visible: heatRow.t.unit !== "V"
                                    part: heatRow.t.value / (heatRow.t.high || 100); tint: bar.hotness(heatRow.t) }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: screensTile
        Tile {
            id: scr
            readonly property var list: bar.d.screens || []
            title: "Monitors"
            tools: Tool { icon: "preferences-desktop-display"; tip: "Screen settings"; onClicked: bar.sensors.act("open display") }
            Repeater {
                model: scr.list.length
                ColumnLayout {
                    required property int index
                    readonly property var one: scr.list[index] || ({})
                    Layout.fillWidth: true
                    spacing: 1
                    Label { Layout.fillWidth: true; text: one.label || ""; color: bar.pal.fg; elide: Text.ElideLeft }
                    Slider { Layout.fillWidth: true; icon: "brightness-high"; value: one.pct || 0; tip: "Dark or bright"
                             onPicked: (v) => bar.sensors.act("brightness " + v + " " + one.id)
                             onIconClicked: bar.sensors.act("brightness " + (one.pct > 50 ? 20 : 80) + " " + one.id) }
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
    Component {
        id: lanTile
        Tile {
            title: ""
            bare: true
            NetPanel { Layout.fillWidth: true; Layout.fillHeight: true; rest: bar.sensors.locked }
        }
    }
    Component {
        id: catsTile
        Tile {
            title: ""
            bare: true
            Image { Layout.fillWidth: true; Layout.fillHeight: true; source: Qt.resolvedUrl("../images/catroom.jpg"); fillMode: Image.Stretch
                    sourceSize: Qt.size(470, 435) }
        }
    }
    Component {
        id: todoTile
        Tile {
            title: ""
            bare: true
            TodoCard { Layout.fillWidth: true; Layout.fillHeight: true; store: bar.todo; framed: false }
        }
    }
    Component {
        id: radioTile
        Radio { m: bar.d.media || ({ running: false }); rest: bar.sensors.locked; small: bar.small
                onDo_: (what) => bar.sensors.act("media " + what) }
    }
    Component {
        id: tvTile
        Tv {
            roof: bar.single ? 14 : 0
            id: telly
            players: (bar.d.tv || []).concat(bar.d.mtv || [])
            onAir: !!bar.d.onair
            rest: bar.sensors.locked
            config: bar.config
            small: bar.small
            onDo_: (what) => bar.sensors.act("tv " + what)
            readonly property string shows: m.dest || ""
            onShowsChanged: bar.tvShows = shows
            Binding { target: bar; property: "printer1"; value: telly.lit && telly.printer; restoreMode: Binding.RestoreNone }
            Component.onDestruction: { bar.tvShows = ""; bar.printer1 = false }
        }
    }
    Component {
        id: tv2Tile
        Tv {
            roof: bar.single ? 14 : 0
            id: telly2
            set: "tv2"
            shell: "#2f8079"
            avoid: bar.tvShows
            players: (bar.d.tv || []).concat(bar.d.mtv || [])
            onAir: !!bar.d.onair
            rest: bar.sensors.locked
            config: bar.config
            small: bar.small
            onDo_: (what) => bar.sensors.act("tv " + what)
            Binding { target: bar; property: "printer2"; value: telly2.lit && telly2.printer; restoreMode: Binding.RestoreNone }
            Component.onDestruction: bar.printer2 = false
        }
    }
    Component {
        id: tv3Tile
        Tv {
            roof: bar.single ? 14 : 0
            id: telly3
            set: "tv3"
            shell: "#7a4aa8"
            avoid: bar.tvShows
            players: (bar.d.tv || []).concat(bar.d.mtv || [])
            onAir: !!bar.d.onair
            rest: bar.sensors.locked
            config: bar.config
            small: bar.small
            onDo_: (what) => bar.sensors.act("tv " + what)
            Binding { target: bar; property: "printer3"; value: telly3.lit && telly3.printer; restoreMode: Binding.RestoreNone }
            Component.onDestruction: bar.printer3 = false
        }
    }
    Component {
        id: tv4Tile
        Tv {
            roof: bar.single ? 14 : 0
            id: telly4
            set: "tv4"
            shell: "#b8892e"
            avoid: bar.tvShows
            players: (bar.d.tv || []).concat(bar.d.mtv || [])
            onAir: !!bar.d.onair
            rest: bar.sensors.locked
            config: bar.config
            small: bar.small
            onDo_: (what) => bar.sensors.act("tv " + what)
            Binding { target: bar; property: "printer4"; value: telly4.lit && telly4.printer; restoreMode: Binding.RestoreNone }
            Component.onDestruction: bar.printer4 = false
        }
    }
    Component {
        id: lyricsTile
        Lyrics {
            m: bar.d.media || ({})
            words: bar.d.lyrics || ({})
            rest: bar.sensors.locked
            small: bar.small
            onSeek: (p) => bar.sensors.act("media seek " + p)
            Component.onCompleted: bar.lyricsTileOn = true
            Component.onDestruction: bar.lyricsTileOn = false
        }
    }
    Component {
        id: slotTile
        Tile {
            id: slot
            property int at: 0
            readonly property string id_: bar.pins[at] || ""
            readonly property var s: bar.sensor(id_)
            title: s ? s.name : id_ ? "not there now" : ""
            empty: id_ === ""
            tools: Tool { visible: slot.id_ !== ""; icon: "edit-delete-remove"; tip: "Empty this slot"; onClicked: bar.pin(slot.at, "") }
            Text {
                visible: slot.id_ !== ""
                color: slot.s && slot.s.unit === "°" ? bar.hotness(slot.s) : bar.pal.gold
                font.bold: true
                font.pixelSize: bar.small + 8
                text: bar.show(slot.s)
            }
            Graph { visible: slot.id_ !== ""; Layout.fillWidth: true; Layout.fillHeight: true; a: bar.sensors.pinHist[slot.id_] || []
                    ca: bar.pal.gold; most: slot.s && slot.s.high ? slot.s.high : 0; least: 1 }
            Text {
                visible: slot.id_ === ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "+"
                color: plus.containsMouse ? bar.pal.accent : bar.pal.line
                font.pixelSize: Math.max(20, Math.min(slot.height, slot.width) * 0.3)
                MouseArea {
                    id: plus
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { bar.sensors.topBy = ""; bar.picking = slot.at; bar.allOpen = true }
                }
                PlasmaComponents.ToolTip.text: "Put any sensor here"
                PlasmaComponents.ToolTip.visible: plus.containsMouse
            }
        }
    }
    Component {
        id: netTile
        Tile {
            readonly property var n: bar.d.net || ({})
            title: "Network"
            tools: Tool { icon: "network-connect"; tip: "Network settings"; onClicked: bar.sensors.act("open network") }
            Graph { Layout.fillWidth: true; Layout.fillHeight: true; a: bar.sensors.hist.down; b: bar.sensors.hist.up
                    ca: bar.blue; cb: bar.pal.accent }
            Label { Layout.fillWidth: true; color: bar.blue; font.bold: true; font.pixelSize: bar.small + 1; text: "↓ " + bar.size(n.down, true) }
            Label { Layout.fillWidth: true; color: bar.pal.accent; font.bold: true; font.pixelSize: bar.small + 1; text: "↑ " + bar.size(n.up, true) }
        }
    }
    Component {
        id: diskTile
        Tile {
            readonly property var k: bar.d.disk || ({})
            title: "Drives"
            tools: [Tool { icon: "folder"; tip: "Files"; onClicked: bar.sensors.act("open files") },
                    Tool { icon: "drive-harddisk"; tip: "AiKonsole's Drives page"; onClicked: bar.sensors.act("open drives") }]
            Graph { Layout.fillWidth: true; Layout.fillHeight: true; a: bar.sensors.hist.write; b: bar.sensors.hist.read
                    ca: bar.violet; cb: bar.pal.gold }
            Label { Layout.fillWidth: true; color: bar.violet; font.bold: true; text: "✎ " + bar.size(k.write, true) }
            Label { Layout.fillWidth: true; color: bar.pal.gold; font.bold: true; text: "⏵ " + bar.size(k.read, true) }
            Repeater {
                model: (bar.d.places || []).length
                ColumnLayout {
                    required property int index
                    readonly property var p: bar.d.places[index] || ({})
                    Layout.fillWidth: true
                    spacing: 2
                    visible: index < 2 || bar.height > bar.gu * 22
                    Meter { Layout.fillWidth: true; part: p.total ? p.used / p.total : 0; tint: bar.heat(100 * part, 80, 92, bar.violet) }
                    Label { Layout.fillWidth: true; text: (p.name || "") + ": " + bar.size(p.free) + " free" }
                }
            }
        }
    }
    Component {
        id: aiTile
        Tile {
            id: ai
            readonly property var c: bar.d.claude || ({})
            title: "AI"
            note: bar.d.mode_name || ""
            tools: [Tool { icon: bar.d.paused ? "media-playback-start" : "media-playback-pause"
                           tip: bar.d.paused ? "Local work is stopped (" + bar.d.paused + "): let it start again" : "Stop all local work"
                           tint: bar.d.paused ? bar.pal.gold : bar.pal.fg
                           onClicked: bar.sensors.act(bar.d.paused ? "go" : "stop") },
                    Tool { icon: "exchange-positions"; tip: "How much Claude is used: " + (bar.d.mode_name || "") + ". Click for the next way"
                           onClicked: bar.sensors.act("mode") }]
            Repeater {
                model: [["session", "Claude, 5 hours"], ["week", "Claude, this week"]]
                ColumnLayout {
                    required property var modelData
                    readonly property var u: ai.c[modelData[0]]
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        Label { Layout.fillWidth: true; text: modelData[1] }
                        Label { text: u ? Math.round(100 * u.used) + "%" : "–"; color: bar.pal.fg }
                    }
                    Meter { Layout.fillWidth: true; part: u ? u.used : 0; tint: bar.heat(100 * part, 75, 90, bar.pal.accent) }
                    HoverHandler { id: useHover }
                    PlasmaComponents.ToolTip.text: u && u.resets ? "Resets " + u.resets : ""
                    PlasmaComponents.ToolTip.visible: useHover.hovered && !!u && !!u.resets
                }
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                text: (bar.d.models || []).length ? bar.d.models.map(m => m.name + " " + bar.size(m.vram) + (m.ram ? " + " + bar.size(m.ram) + " RAM" : "")).join(", ")
                                                  : "no local model loaded"
            }
            Repeater {                         // which Claude chats wait for you
                model: bar.d.needs || []
                Label { required property string modelData; Layout.fillWidth: true; text: modelData
                        color: modelData.startsWith("⚙") ? bar.pal.dim : bar.pal.accent }
            }
            Item { Layout.fillHeight: true }
        }
    }
    Component {
        id: nowTile
        Tile {
            id: now
            title: "Now"
            property date time: new Date()
            Timer { interval: 1000 * (60 - new Date().getSeconds()) + 50; repeat: true; running: true; triggeredOnStart: true
                    onTriggered: { now.time = new Date(); interval = 1000 * (60 - now.time.getSeconds()) + 50 } }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: Qt.formatTime(now.time, "HH:mm")
                color: bar.pal.accent
                font.family: "monospace"
                font.bold: true
                font.pixelSize: Math.max(18, Math.min(now.height * 0.28, now.width * 0.24))
            }
            Label { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; color: bar.pal.fg
                    text: Qt.formatDate(now.time, now.width > bar.gu * 10 ? "dddd d MMMM" : "ddd d MMM") }
            Item { Layout.fillHeight: true }
            Repeater {
                model: bar.d.reminders || []
                Label { required property var modelData; Layout.fillWidth: true
                        color: modelData.at * 1000 < Date.now() ? bar.pal.red : bar.pal.dim
                        text: "⏰ " + Qt.formatDateTime(new Date(modelData.at * 1000), "ddd HH:mm") + " " + modelData.text }
            }
            Label { Layout.fillWidth: true; visible: !!bar.d.today; color: bar.pal.fg
                    text: bar.d.today && bar.d.today.left ? "☑ " + bar.d.today.left + " to do: " + bar.d.today.next : "☑ nothing left to do" }
        }
    }
    Component {
        id: systemTile
        Tile {
            id: sys
            readonly property var h: bar.d.health || ({})
            readonly property var rows: [
                { ok: h.updates === 0, text: h.updates === null || h.updates === undefined ? "updates: not known" : h.updates ? h.updates + " updates wait" : "up to date" },
                { ok: !h.restart, text: h.restart ? "restart: " + h.restart : "no restart needed" },
                { ok: !(h.crashed || []).length, text: (h.crashed || []).length ? "stopped by itself: " + h.crashed.join(", ") : "services run" },
                { ok: !(bar.d.cpu && bar.d.cpu.slowed), text: bar.d.cpu && bar.d.cpu.slowed ? "the CPU was slowed by heat" : "never slowed by heat" },
                { ok: !((bar.d.pressure || {}).memory > 5), text: (bar.d.pressure || {}).memory > 5 ? "memory is tight" : "memory is fine" }]
            title: "System"
            tools: Tool { icon: "utilities-system-monitor"; tip: "System Monitor"; onClicked: bar.sensors.act("open monitor") }
            Repeater {
                model: sys.rows
                RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 6
                    Rectangle { implicitWidth: 8; implicitHeight: 8; radius: 4; color: modelData.ok ? bar.pal.green : bar.pal.accent }
                    Label { Layout.fillWidth: true; text: modelData.text; color: modelData.ok ? bar.pal.dim : bar.pal.fg }
                }
            }
            Label { Layout.fillWidth: true; visible: sys.height > bar.gu * 9; text: "up " + bar.span(bar.d.uptime) }
            Item { Layout.fillHeight: true }
        }
    }
    Component {
        id: projectsTile
        Tile {
            id: proj
            readonly property var list: bar.d.projects || []
            title: "Projects"
            tools: Tool { icon: "utilities-terminal"; tip: "Open AiKonsole"; onClicked: bar.sensors.act("open console") }
            Flickable {
                id: projFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentHeight: projRows.implicitHeight
                Column {
                    id: projRows
                    width: projFlick.width
                    spacing: 3
                    Repeater {
                        model: proj.list
                        RowLayout {
                            id: projRow
                            required property var modelData
                            width: projRows.width
                            TapHandler { onTapped: if (/^[\w.-]+$/.test(projRow.modelData.name)) bar.sensors.act("project " + projRow.modelData.name) }
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            Label { Layout.fillWidth: true; text: modelData.name; color: bar.pal.fg }
                            Label { text: modelData.saved ? bar.ago(modelData.saved) : "" }
                            Label { text: (modelData.changed ? "✎" + modelData.changed : "") + (modelData.ahead ? " ↑" + modelData.ahead : "")
                                          + (modelData.behind ? " ↓" + modelData.behind : ""); color: bar.pal.accent }
                        }
                    }
                    Label { visible: !proj.list.length; text: bar.d.projects ? "all saved and pushed" : "looking…" }
                }
            }
        }
    }

    // ------------------------------------------------------------ the bar
    Rectangle {
        anchors.fill: parent
        visible: bar.framed && !bar.single
        radius: 14
        color: Qt.rgba(0.12, 0.118, 0.114, 0.94)
        border.color: bar.pal.line
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: bar.single ? 0 : 8
        readonly property bool row: bar.config.showRadio && !bar.single
        property int radioPx: bar.config.radioH       // 0: by itself. Dragged while arranging, then kept
        property int sungPx: bar.config.lyricsH
        readonly property real dialH: !row ? 0 : radioPx > 0 ? Math.max(58, Math.min(height * 0.4, radioPx)) : Math.max(58, Math.min(bar.gu * 5, height * 0.24))
        readonly property bool sung: row && bar.config.showLyrics && !!(bar.d.media && bar.d.media.running)      // three lines of the song
        readonly property real sungH: !sung ? 0 : sungPx > 0 ? Math.max(40, Math.min(height * 0.4, sungPx)) : bar.small * 1.75 * 3 + 6
        readonly property real radioH: dialH + sungH
        // both rows as one receiver, with the queue and the playlists, where there is room
        readonly property bool deck: sung && width >= 700 && radioH >= 140
        readonly property bool strip: bar.config.showControls && !bar.single
        readonly property real stripH: strip ? 30 : 0

        Item {                                 // the readings
            id: system
            x: 0; y: 0
            width: area.width
            height: area.height - area.stripH - area.radioH
            readonly property int cols: bar.single ? 1 : bar.fine * (bar.config.columns > 0 ? bar.config.columns : Math.max(1, Math.floor((width + 6) / (bar.gu * 7.6 + 6))))
            readonly property var plan: bar.place(bar.layout, cols, held || sized)
            readonly property int rows: bar.single ? 1 : held || sized ? steady : Math.max(plan.rows, bar.config.rows * bar.fine) + (bar.arranging ? bar.fine : 0)      // arranging: one more row to drop into
            property int steady: 1                                  // the rows don't change under your hand
            property string sized: ""
            property var base: []                                   // the layout before the drag
            readonly property real cw: (width + 6) / cols          // a cell and its gap
            readonly property real gap: bar.single ? 0 : bar.config.showCats ? Math.max(18, Math.round(bar.config.catSize * 0.4)) : 6     // above each row: where the cats walk
            readonly property real ch: height / rows
            property string held: ""                                // the tile in your hand
            function grab() {                                    // from where everything is now
                const at = plan.at
                steady = rows
                base = bar.layout.map(o => at[o.key] ? Object.assign({}, o, { x: at[o.key].x, y: at[o.key].y }) : o)
            }
            function dragTo(x, y) {                                 // the held tile's corner is over this cell
                const o = base.find(q => q.key === held), w = Math.min(o.w, cols)
                const cx = Math.max(0, Math.min(cols - w, Math.round(x / cw))), cy = Math.max(0, Math.min(Math.max(0, steady - o.h), Math.round((y - gap) / ch)))
                bar.trial = base.map(q => q.key === held ? Object.assign({}, q, { x: cx, y: cy }) : q)
            }
            Rectangle {                                             // where it will lie
                readonly property var p: system.plan.at[system.held] || null
                visible: system.held !== "" && !!p
                x: p ? p.x * system.cw : 0; y: p ? p.y * system.ch + system.gap : 0
                width: p ? p.w * system.cw - 6 : 0; height: p ? p.h * system.ch - system.gap : 0
                radius: 10; color: "transparent"; border.color: bar.pal.accent; border.width: 2
            }
            Repeater {                                              // the cells, while arranging
                model: bar.arranging ? system.cols / bar.fine * Math.floor(system.rows / bar.fine) : 0
                Rectangle {
                    required property int index
                    readonly property int across: system.cols / bar.fine
                    x: (index % across) * system.cw * bar.fine; y: Math.floor(index / across) * system.ch * bar.fine + system.gap
                    width: system.cw * bar.fine - 6; height: system.ch * bar.fine - system.gap
                    radius: 10; color: "transparent"; border.color: bar.pal.line
                }
            }
            Repeater {
                model: bar.keys
                Item {
                    id: cell
                    required property string modelData
                    readonly property var spot: system.plan.at[modelData] || null
                    readonly property bool held: system.held === modelData
                    property bool out: false                        // dragged off the bar
                    property real hx: 0
                    property real hy: 0
                    visible: !!spot
                    z: held ? 5 : 0
                    opacity: held ? 0.85 : 1
                    x: Math.round(held ? hx : spot ? spot.x * system.cw : 0)      // whole pixels: sharp
                    y: Math.round(held ? hy : spot ? spot.y * system.ch + system.gap : 0)
                    width: Math.round(spot ? spot.w * system.cw - 6 : 10)
                    height: Math.round(spot ? spot.h * system.ch - system.gap : 10)
                    Loader {
                        anchors.fill: parent
                        active: !!cell.spot
                        sourceComponent: bar.parts[cell.modelData] || slotTile
                        onLoaded: {
                            const slot = cell.modelData.startsWith("slot")
                            if (slot) item.at = parseInt(cell.modelData.slice(4))
                            if ("hue" in item) item.hue = bar.hues[slot ? "slot" : cell.modelData] || bar.pal.dim
                        }
                    }
                    Rectangle {                                     // arranging: take it, size it, put it away
                        anchors.fill: parent
                        visible: bar.arranging
                        radius: 10
                        color: Qt.rgba(0.08, 0.07, 0.07, 0.6)
                        border.color: cell.held ? bar.pal.accent : bar.pal.gold
                        border.width: 2
                        Text {
                            anchors.centerIn: parent
                            horizontalAlignment: Text.AlignHCenter
                            color: bar.pal.fg
                            font.bold: true
                            text: cell.out ? "Let go: its own widget" : (bar.names[cell.modelData] || "Slot") + (cell.spot ? "\n" + cell.spot.w / bar.fine + " × " + cell.spot.h / bar.fine : "")
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            property real gx: 0
                            property real gy: 0
                            onPressed: (e) => { gx = e.x; gy = e.y; cell.hx = cell.x; cell.hy = cell.y; system.grab(); system.held = cell.modelData }
                            onPositionChanged: (e) => {
                                const p = mapToItem(system, e.x, e.y)
                                cell.hx = p.x - gx; cell.hy = p.y - gy
                                const b = mapToItem(bar, e.x, e.y)
                                cell.out = !!bar.names[cell.modelData] && framed_(b)
                                if (cell.out) bar.trial = null
                                else system.dragTo(cell.hx, cell.hy)
                            }
                            preventStealing: true
                            function framed_(p) { return bar.framed && (p.x < -20 || p.y < -20 || p.x > bar.width + 20 || p.y > bar.height + 20) }
                            onReleased: (e) => {
                                const out = cell.out
                                cell.out = false
                                if (out) bar.pop(cell.modelData, cell, 0, 0)      // where it is in your hand
                                if (out) bar.trial = null
                                else if (bar.trial) bar.save(bar.trial, cell.modelData)
                                system.held = ""
                            }
                            onCanceled: { system.held = ""; cell.out = false; bar.trial = null }
                        }
                        Tool { anchors { right: parent.right; top: parent.top; margins: 4 } icon: "window-close"; tip: "Hide this tile (+ along the bottom brings it back)"
                               onClicked: bar.change(cell.modelData, { on: false }) }
                        Rectangle {                                 // the corner: drag to any size, in quarters of a cell
                            anchors { right: parent.right; bottom: parent.bottom; margins: 3 }
                            width: 20; height: 20; radius: 6
                            color: bar.pal.accent
                            Text { anchors.centerIn: parent; text: "◢"; color: bar.pal.bg; font.pixelSize: 12 }
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -6
                                cursorShape: Qt.SizeFDiagCursor
                                preventStealing: true
                                property int w0: 1
                                property int h0: 1
                                property point p0
                                onPressed: (e) => { p0 = mapToItem(system, e.x, e.y); w0 = cell.spot.w; h0 = cell.spot.h; system.grab(); system.sized = cell.modelData }
                                onPositionChanged: (e) => {
                                    const p = mapToItem(system, e.x, e.y)
                                    const w = Math.max(2, Math.min(system.cols - cell.spot.x, w0 + Math.round((p.x - p0.x) / system.cw)))
                                    const h = Math.max(2, Math.min(12 * bar.fine, h0 + Math.round((p.y - p0.y) / system.ch)))
                                    if (cell.spot && (w !== cell.spot.w || h !== cell.spot.h))
                                        bar.trial = system.base.map(o => o.key === cell.modelData ? Object.assign({}, o, { w: w, h: h }) : o)
                                }
                                onReleased: { if (bar.trial) bar.save(bar.trial, cell.modelData); system.sized = "" }
                                onCanceled: { system.sized = ""; bar.trial = null }
                            }
                        }
                    }
                }
            }

            // where the cats can stand: the tiles' top edges (neighbours make one ledge), the cat room's shelves, the floor
            // the empty places: each as big a rectangle as fits, shown as a cat room
            readonly property var rooms: {
                const used = {}, out = []
                for (const k in plan.at) { const p = plan.at[k]; for (let i = 0; i < p.w; i++) for (let j = 0; j < p.h; j++) used[(p.x + i) + "," + (p.y + j)] = true }
                for (let y = 0; y < rows; y++)
                    for (let x = 0; x < cols; x++) {
                        if (used[x + "," + y]) continue
                        let w = 1, h = 1
                        while (x + w < cols && !used[(x + w) + "," + y]) w++
                        for (; y + h < rows; h++) {
                            let ok = true
                            for (let i = 0; ok && i < w; i++) if (used[(x + i) + "," + (y + h)]) ok = false
                            if (!ok) break
                        }
                        for (let i = 0; i < w; i++) for (let j = 0; j < h; j++) used[(x + i) + "," + (y + j)] = true
                        if (w * cw > 70 && h * ch - gap > 40)         // a sliver between two tiles is no room
                            out.push({ x: x * cw, y: y * ch + gap, w: w * cw - 6, h: h * ch - gap })
                    }
                return out
            }
            readonly property bool roomy: bar.config.showCats && !bar.arranging && !bar.single
            Repeater {
                model: system.roomy ? system.rooms.length : 0
                Rectangle {
                    required property int index
                    readonly property var r: system.rooms[index] || ({ x: 0, y: 0, w: 0, h: 0 })
                    x: r.x; y: r.y; width: r.w; height: r.h
                    radius: 10
                    color: "#1a1513"
                    border.color: "#5a3a26"
                    Image { anchors { fill: parent; margins: 1 } source: Qt.resolvedUrl("../images/catwide.jpg"); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                }
            }
            // the ledges above the boxes: a neon edge in the box's colour, and now and then something standing there
            Repeater {
                model: system.roomy ? bar.keys : []
                Item {
                    id: edge
                    required property string modelData
                    required property int index
                    readonly property var spot: system.plan.at[modelData] || null
                    readonly property color hue: bar.hues[modelData.startsWith("slot") ? "slot" : modelData] || "#ff9f5a"
                    readonly property bool flat_: !!spot && !modelData.startsWith("tv")      // a television has its antenna there
                    visible: flat_
                    x: spot ? spot.x * system.cw : 0
                    y: spot ? spot.y * system.ch + system.gap - 4 : 0
                    width: spot ? spot.w * system.cw - 6 : 0
                    height: 4
                    Rectangle { x: 5; width: parent.width - 10; height: 3; radius: 1.5; color: "#4a3424" }
                    Rectangle { x: 5; width: parent.width - 10; height: 1; color: edge.hue; opacity: 0.9 }
                    Rectangle { x: 5; y: -3; width: parent.width - 10; height: 3; color: edge.hue; opacity: 0.12 }
                    Text {
                        readonly property string what: ["🪴", "", "🏮", "", "📦", "", "🌿", ""][(edge.index * 5 + 2) % 8]
                        visible: what !== ""
                        text: what
                        font.pixelSize: 12
                        x: 10 + (edge.index * 37) % Math.max(1, parent.width - 34)
                        y: -height + 2
                    }
                }
            }
            readonly property var ledges: {
                const out = [{ x0: 0, x1: width, y: height }], rows_ = {}
                function wall(shelves, x, y, w, h) { for (const s of shelves) out.push({ x0: x + s[0] * w, x1: x + s[1] * w, y: y + s[2] * h }) }
                for (const k in plan.at) {
                    const p = plan.at[k], x = p.x * cw, y = p.y * ch + gap, w = p.w * cw - 6, h = p.h * ch - gap
                    if (!k.startsWith("tv")) (rows_[p.y] = rows_[p.y] || []).push([p.x, p.x + p.w])
                    else out.push({ x0: x + 8, x1: x + w - 8, y: y + 1 })      // on the set
                    if (k === "cats")
                        wall([[0.03, 0.22, 0.27], [0.30, 0.45, 0.435], [0.66, 0.93, 0.265], [0.36, 0.65, 0.79], [0.02, 0.98, 0.98]], x + 2, y + 2, w - 4, h - 4)
                }
                for (const r of rooms) {                            // the picture is cropped to fill: its shelves move with it
                    const k = Math.max(r.w / 1024, r.h / 384), ox = r.x + (r.w - 1024 * k) / 2, oy = r.y + (r.h - 384 * k) / 2
                    for (const q of [[361, 660, 101], [362, 454, 164], [667, 741, 164], [714, 898, 108], [72, 340, 256], [354, 668, 255], [680, 990, 254], [0, 1024, 366]]) {
                        const a = Math.max(r.x, ox + q[0] * k), b = Math.min(r.x + r.w, ox + q[1] * k), y = oy + q[2] * k
                        if (b - a > 34 && y > r.y + 20 && y <= r.y + r.h) out.push({ x0: a, x1: b, y: y })
                    }
                }
                for (const r in rows_) {
                    let run = null
                    for (const [a, b] of rows_[r].sort((m, n) => m[0] - n[0])) {
                        if (run && run[1] === a) run[1] = b
                        else { run = [a, b]; out.push({ run: run, y: r * ch + gap - 3 }) }
                    }
                }
                return out.map(o => o.run ? { x0: o.run[0] * cw, x1: o.run[1] * cw - 6, y: o.y } : o)
            }
            Cats {
                id: cats
                anchors.fill: parent
                z: 4
                visible: bar.config.showCats && !bar.arranging && !bar.single
                kinds: bar.herd
                size: bar.config.catSize
                alarm: bar.ready && bar.heatLevel === "critical"
                ledges: visible ? system.ledges : []
                rest: bar.sensors.locked
                still: bar.config.fanMotion === 2
                Connections { target: bar.todo; function onCheer() { cats.cheer() } }
            }

            // too hot: what it is, what was done, what you can do. Over the tiles, under the lists
            Rectangle {
                id: hotBox
                visible: bar.warns && !bar.single
                z: 9
                anchors.horizontalCenter: parent.horizontalCenter
                y: 6
                width: Math.min(parent.width - 24, hotRow.implicitWidth + 24)
                height: hotRow.implicitHeight + 14
                radius: 9
                readonly property bool bad: bar.heatLevel === "hot" || bar.heatLevel === "critical"
                readonly property color tint: bad ? bar.pal.red : bar.pal.gold
                color: bad ? "#f03a1512" : "#f0332a14"
                border.color: tint
                border.width: bar.heatLevel === "critical" && bar.sensors.tick % 2 ? 3 : 1      // blinks with the readings, not with the screen
                MouseArea { anchors.fill: parent; hoverEnabled: true }
                RowLayout {
                    id: hotRow
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, hotBox.parent.width - 48)
                    spacing: 8
                    Text { text: "🌡"; font.pixelSize: bar.small * 1.5 }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Label {
                            Layout.fillWidth: true
                            color: hotBox.tint
                            font.bold: true
                            text: bar.guard.items.length ? (bar.heatLevel === "critical" ? "Too hot: " : bar.heatLevel === "hot" ? "Hot: " : "Getting warm: ")
                                  + bar.guard.items.map(i => i.name + " " + i.value + "° (limit " + i.limit + "°)").join(", ") : "Cooling down"
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            text: bar.guard.held ? bar.guard.said
                                  : bar.heatLevel === "hot" && bar.guard.items.some(i => i.chip !== "fan" && i.chip !== "drivetemp" && i.chip !== "nvme") ? "Local work nobody waits for holds until it cools." : ""
                        }
                    }
                    Tool { word: "Biggest programs"; visible: bar.heatLevel !== "ok"; onClicked: bar.sensors.showTop("cpu") }
                    Tool { word: "Free the graphics card"; visible: bar.guard.items.some(i => i.chip === "nvidia"); onClicked: bar.sensors.act("free") }
                    Tool { word: "Stop local work"; visible: !bar.guard.held && hotBox.bad; onClicked: bar.sensors.act("stop") }
                    Tool { word: "OK"; tip: "Quiet for ten minutes, unless it gets worse"
                           onClicked: { bar.hushedAt = bar.heatLevel; bar.hushed = Date.now() + 600000 } }
                }
            }
            // a list over the tiles: the biggest programs, or every sensor
            Rectangle {
                anchors.fill: parent
                z: 10
                visible: bar.sensors.topBy !== "" || bar.allOpen
                radius: 10
                color: bar.pal.bg
                border.color: bar.pal.accent
                MouseArea { anchors.fill: parent; hoverEnabled: true }     // nothing under it reacts
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            color: bar.pal.fg
                            font.bold: true
                            text: bar.sensors.topBy === "cpu" ? "Using the processor most" : bar.sensors.topBy === "mem"
                                  ? "Using the most memory" : bar.picking >= 0 ? "Pick a sensor for the slot" : "Every sensor"
                        }
                        Tool { visible: bar.sensors.topBy !== ""; icon: "utilities-system-monitor"; tip: "System Monitor"
                               onClicked: bar.sensors.act("open monitor") }
                        Tool { icon: "window-close"; tip: "Close this list"; onClicked: { bar.sensors.topBy = ""; bar.allOpen = false; bar.picking = -1 } }
                    }
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: bar.sensors.topBy !== ""
                        clip: true
                        spacing: 3
                        model: bar.sensors.topRows
                        delegate: RowLayout {
                            id: prog
                            required property var modelData
                            width: ListView.view.width
                            spacing: 10
                            Text { Layout.preferredWidth: bar.gu * 9; elide: Text.ElideRight; color: bar.pal.fg
                                   font.pixelSize: bar.small + 1; textFormat: Text.PlainText
                                   text: prog.modelData.name + (prog.modelData.n > 1 ? " ×" + prog.modelData.n : "") }
                            Meter {
                                Layout.fillWidth: true
                                part: bar.sensors.topBy === "mem" ? prog.modelData.mem / ((bar.d.mem || {}).total || 1) : prog.modelData.cpu / 100
                                tint: bar.sensors.topBy === "mem" ? bar.pal.gold : bar.pal.accent
                            }
                            Label { Layout.preferredWidth: bar.gu * 3; text: prog.modelData.cpu + "%"; horizontalAlignment: Text.AlignRight }
                            Label { Layout.preferredWidth: bar.gu * 4; text: bar.size(prog.modelData.mem); horizontalAlignment: Text.AlignRight }
                            Item {             // asks first; the desktop's own programs have no button
                                Layout.preferredWidth: bar.gu * 5
                                implicitHeight: 22
                                property bool sure: false
                                Tool {
                                    anchors.right: parent.right
                                    visible: !prog.modelData.keep
                                    word: parent.sure ? "Close it?" : "✕"
                                    tint: parent.sure ? bar.pal.red : bar.pal.dim
                                    tip: "Ask " + prog.modelData.name + " to close"
                                    onClicked: {
                                        if (parent.sure) {
                                            bar.sensors.act("quit " + prog.modelData.pid + " " + prog.modelData.start)
                                            parent.sure = false
                                        } else {
                                            parent.sure = true
                                        }
                                    }
                                }
                            }
                        }
                        Label { anchors.centerIn: parent; visible: bar.sensors.topRows.length === 0; text: "looking…" }
                    }
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: bar.sensors.topBy === "" && bar.allOpen
                        clip: true
                        contentHeight: everything.implicitHeight
                        Flow {
                            id: everything
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: !bar.allOpen || !bar.ready ? 0 : bar.d.all.length
                                Rectangle {
                                    id: reading
                                    required property int index
                                    readonly property var s: bar.d.all[index] || null
                                    width: Math.max(bar.gu * 7, entry.implicitWidth + 16)
                                    height: entry.implicitHeight + 8
                                    radius: 6
                                    color: pickMouse.containsMouse ? bar.pal.line : bar.pal.card
                                    border.color: bar.picking >= 0 ? bar.pal.accent : "transparent"
                                    Column {
                                        id: entry
                                        x: 8; y: 4
                                        Label { text: reading.s ? reading.s.name : "" }
                                        Text { color: bar.pal.fg; font.pixelSize: bar.small + 1
                                               text: bar.show(reading.s) + (reading.s && reading.s.high && reading.s.unit === "°" ? "  (limit " + Math.round(reading.s.high) + "°)" : "") }
                                    }
                                    MouseArea { id: pickMouse; anchors.fill: parent; hoverEnabled: true; enabled: bar.picking >= 0
                                                cursorShape: Qt.PointingHandCursor; onClicked: bar.pin(bar.picking, reading.s.id) }
                                }
                            }
                            Repeater {
                                model: bar.allOpen && bar.ready && bar.picking < 0 ? bar.facts() : []
                                Label { required property var modelData; text: modelData; color: bar.pal.dim }
                            }
                            TextEdit {         // selectable: you copy and run it, it needs your password
                                width: parent.width
                                visible: !!bar.d.missing
                                readOnly: true
                                selectByMouse: true
                                wrapMode: Text.Wrap
                                color: bar.pal.gold
                                font.pixelSize: bar.small + 1
                                text: bar.d.missing ? "Not shown yet: " + bar.d.missing.what.join("; ") + ". To load the driver, in a terminal:  "
                                                      + bar.d.missing.command : ""
                            }
                        }
                    }
                }
            }
        }

        Radio {
            visible: area.row && !area.deck
            x: 0
            y: system.height + area.sungH + 6
            width: area.width
            height: area.dialH - 6
            m: bar.d.media || ({ running: false })
            rest: bar.sensors.locked
            small: bar.small
            onDo_: (what) => bar.sensors.act("media " + what)
        }

        Loader {                               // the song's words, over the radio
            active: area.sung && !area.deck
            x: 0
            y: system.height + 6
            width: area.width
            height: area.sungH - 6
            sourceComponent: LyricsRow {
                m: bar.d.media || ({})
                words: bar.d.lyrics || ({})
                rest: bar.sensors.locked
                small: bar.small
                onSeek: (p) => bar.sensors.act("media seek " + p)
            }
        }

        Loader {                               // one receiver for both rows
            active: area.deck
            x: 0
            y: system.height + 6
            width: area.width
            height: area.radioH - 6
            sourceComponent: Deck {
                m: bar.d.media || ({ running: false })
                words: bar.d.lyrics || ({})
                spot: bar.d.spot || ({})
                rest: bar.sensors.locked
                small: bar.small
                onDo_: (what) => bar.sensors.act("media " + what)
            }
        }

        component Grip: Rectangle {            // arranging: drag a row's upper edge
            id: grip
            property real tall: 0
            signal sized(real h)
            signal done()
            visible: bar.arranging
            z: 6
            width: 80; height: 10; radius: 5
            x: (area.width - width) / 2
            color: bar.pal.accent
            MouseArea {
                anchors { fill: parent; margins: -5 }
                cursorShape: Qt.SizeVerCursor
                preventStealing: true
                property real y0: 0
                property real h0: 0
                onPressed: (e) => { y0 = mapToItem(area, e.x, e.y).y; h0 = grip.tall }
                onPositionChanged: (e) => grip.sized(Math.round(h0 + y0 - mapToItem(area, e.x, e.y).y))
                onReleased: grip.done()
                onCanceled: grip.done()
            }
        }
        Grip {
            visible: bar.arranging && area.sung
            y: system.height + 1
            tall: area.sungH
            onSized: (h) => area.sungPx = Math.max(40, h)
            onDone: { bar.config.lyricsH = area.sungPx; area.sungPx = Qt.binding(() => bar.config.lyricsH) }
        }
        Grip {
            visible: bar.arranging && area.row
            y: system.height + area.sungH + 1
            tall: area.dialH
            onSized: (h) => area.radioPx = Math.max(58, h)
            onDone: { bar.config.radioH = area.radioPx; area.radioPx = Qt.binding(() => bar.config.radioH) }
        }

        RowLayout {                            // the control strip
            visible: area.strip
            x: 0
            y: system.height + area.radioH + 6
            width: system.width
            height: area.stripH - 6
            spacing: 8
            Slider {
                visible: !!bar.d.volume
                Layout.fillWidth: true
                Layout.maximumWidth: bar.gu * 11
                Layout.minimumWidth: bar.gu * 6
                icon: off ? "audio-volume-muted" : "audio-volume-high"
                value: bar.d.volume ? bar.d.volume.pct : 0
                off: !!bar.d.volume && bar.d.volume.muted
                tip: "Sound on or off"
                onPicked: (v) => bar.sensors.act("volume " + v)
                onIconClicked: bar.sensors.act("volume mute")
            }
            Slider {
                visible: bar.d.brightness !== null && bar.d.brightness !== undefined
                Layout.fillWidth: true
                Layout.maximumWidth: bar.gu * 11
                Layout.minimumWidth: bar.gu * 6
                icon: "brightness-high"
                value: bar.d.brightness || 0
                tip: "Screen settings"
                onPicked: (v) => bar.sensors.act("brightness " + v)
                onIconClicked: bar.sensors.act("open display")
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                color: bar.sensors.said ? bar.pal.gold : bar.pal.dim
                visible: !bar.arranging
                text: bar.sensors.said || (bar.ready && bar.sensors.fresh ? "" : "starting the readings…")
            }
            Flow {                             // arranging: what is put away, and one more slot
                Layout.fillWidth: true
                Layout.maximumHeight: 24
                clip: true
                visible: bar.arranging
                spacing: 4
                Repeater {
                    model: bar.arranging ? bar.layout.filter(o => !o.on) : []
                    Tool { required property var modelData; word: "+ " + (bar.names[modelData.key] || "Slot"); onClicked: bar.change(modelData.key, { on: true }) }
                }
                Tool { word: "+ free slot"; onClicked: bar.addSlot() }
            }
            Tool { icon: bar.arranging ? "dialog-ok" : "configure"; tint: bar.arranging ? bar.pal.green : bar.pal.fg
                   tip: bar.arranging ? "Done" : "Arrange: drag tiles, drag a corner to resize, drag one off the bar for a widget of its own"; onClicked: bar.arranging = !bar.arranging }
            Tool { icon: "utilities-system-monitor"; tip: "System Monitor"; onClicked: bar.sensors.act("open monitor") }
            Tool { icon: "system-lock-screen"; tip: "Lock the screen"; onClicked: bar.sensors.act("lock") }
            Tool { icon: "utilities-terminal"; tint: bar.pal.accent; tip: "Open AiKonsole"; onClicked: bar.sensors.act("open console") }
        }

    }

    function facts() {
        const x = bar.d, g = x.gpu, b = x.cpu.boost, out = [x.cpu.name + ", " + (b.governor || ""), "up " + span(x.uptime)]
        if (g) out.push(g.name + ", PCIe " + g.link[0] + ".0 ×" + g.link[1] + (g.slowed ? ", held back: " + g.slowed : ""))
        out.push("received " + size(x.net.down_all) + ", sent " + size(x.net.up_all))
        for (const p of x.places || []) out.push(p.name + " " + size(p.used) + " of " + size(p.total))
        return out
    }
}
