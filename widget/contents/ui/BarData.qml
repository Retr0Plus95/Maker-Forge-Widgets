// The bar's readings: one small file that forge_bar.py's helper writes every 2 s. The helper ends by itself
// when no bar has looked for 20 s; a reading older than 8 s means it isn't running, and it is started.
import QtQuick
import org.kde.plasma.plasma5support as P5Support

Item {
    id: sensors
    visible: false
    readonly property string cli: "python3 '@MFW_BAR@'"
    readonly property int keep: 60             // two minutes of history
    property var now: ({})
    property bool fresh: false
    property bool pcLocked: false             // the PC is locked (the helper says so)
    property bool away: false                 // the widget has no screen: its monitor is off or unplugged
    readonly property bool locked: pcLocked || away     // everything that moves or streams rests on this
    property string said: ""                   // what the last button did, or why not
    property var hist: ({ cpu: [], gpu: [], mem: [], down: [], up: [], read: [], write: [], cput: [], gput: [] })
    property var pins: []                      // ids of the sensors in the free slots; their history is kept too
    property var pinHist: ({})
    property int tick: 0                       // goes up with each reading: the graphs redraw on it
    property var topRows: []
    property string topBy: ""                  // "cpu" or "mem" while the list is open
    // Plasma's data source keeps every name it was ever given, and its answer, until Plasma ends. A new name for each
    // look made every reading slower (2026-12-20: 0.6 s each after 90 minutes). So a few names take turns.
    property int sent: 0
    property real startedAt: 0
    signal answered(string cmd)

    property bool printerOn: false             // the television shows the printer: its pictures are fetched
    property bool lyricsOn: false              // a lyrics tile is shown: the song's words are asked for
    property bool queueOn: false               // the boxes beside the lyrics are shown: Spotify's queue and playlists are asked for
    readonly property string look: "sh -c 'cd \"${XDG_RUNTIME_DIR:-$HOME/.cache}/mfw-bar\" 2>/dev/null && touch beat"
                                   + (printerOn ? " watch-printer" : "") + (lyricsOn ? " watch-lyrics" : "") + (queueOn ? " watch-queue" : "") + " && cat now.json'"

    function see() {
        sent += 1
        exec.connectSource(look + " #look" + sent % 4)
    }
    function act(args) {
        sent += 1
        exec.connectSource(cli + " " + args + " #do" + sent % 8)
    }
    function showTop(by) {
        topBy = topBy === by ? "" : by
        topRows = []
        if (topBy)
            act("top " + topBy)
    }
    function push(list, v) {
        const a = list.concat([v || 0])
        return a.length > keep ? a.slice(a.length - keep) : a
    }
    function take(d) {
        now = d
        pcLocked = !!d.locked
        if (locked || !d.cpu)
            return
        hist = { cpu: push(hist.cpu, d.cpu.util), gpu: push(hist.gpu, d.gpu ? d.gpu.util : 0),
                 mem: push(hist.mem, d.mem.total ? 100 * d.mem.used / d.mem.total : 0),
                 down: push(hist.down, d.net.down), up: push(hist.up, d.net.up),
                 read: push(hist.read, d.disk.read), write: push(hist.write, d.disk.write),
                 cput: push(hist.cput, d.cpu.temp), gput: push(hist.gput, d.gpu ? d.gpu.temp : 0) }
        const h = {}
        for (const id of pins) {
            const s = id && d.all.find(x => x.id === id)
            if (s)
                h[id] = push(pinHist[id] || [], s.value)
        }
        pinHist = h
        tick += 1
    }
    function start() {
        if (Date.now() - startedAt < 10000)
            return
        startedAt = Date.now()
        exec.connectSource("setsid -f " + cli + " serve >/dev/null 2>&1 </dev/null #serve")
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source)
            const out = (data["stdout"] || "").trim()
            const tag = source.split("#").pop()
            if (tag.startsWith("serve"))
                return
            let d = null
            try { d = JSON.parse(out) } catch (e) { d = null }
            if (tag.startsWith("look")) {
                const old = !d || Date.now() / 1000 - d.t > 8
                sensors.fresh = !old
                if (old)
                    sensors.start()
                else if (d.t !== sensors.now.t)
                    sensors.take(d)
                return
            }
            if (Array.isArray(d)) {
                sensors.topRows = d
                return
            }
            sensors.said = d ? (d.said || d.error || "") : (data["stderr"] || "no answer").trim().split("\n").pop()
            saidTimer.restart()
            soon.restart()
        }
    }
    Timer { id: soon; interval: 500; onTriggered: sensors.see() }      // the helper has written by then
    Timer { id: saidTimer; interval: 6000; onTriggered: sensors.said = "" }
    Timer {
        interval: sensors.locked ? 6000 : 2000; repeat: true; running: true; triggeredOnStart: true
        onTriggered: sensors.see()
    }
    Timer {
        interval: 4000; repeat: true; running: sensors.topBy !== "" && !sensors.locked
        onTriggered: sensors.act("top " + sensors.topBy)
    }
}
