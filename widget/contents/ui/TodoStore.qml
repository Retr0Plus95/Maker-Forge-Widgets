// The to-do list's state and its link to forge_todo.py, shared by the to-do widget and the AiKonsole bar.
import QtQuick
import org.kde.plasma.plasma5support as P5Support

Item {
    id: store
    visible: false
    property bool onDesktop: true    // the owner says: a card on the desktop, or a panel's popup
    property bool active: true       // false: nobody shows the list, so nothing is read
    property bool expanded: false    // …and whether that popup is open
    readonly property string cli: "python3 '@MFW_TODO@'"     // AiKonsole's forge_todo.py, or empty: then no to-do tile
    // AiKonsole's palette: the card looks the same on a light or dark Plasma theme
    property color bg: "#1f1e1d"
    property color card: "#2a2826"
    property color line: "#3a3734"
    property color fg: "#ece6df"
    property color dim: "#a39d94"
    property color accent: "#d97757"
    property color gold: "#f0c674"
    property color green: "#8fbf7f"
    property color red: "#e06c5f"

    property var openTasks: []
    property var doneTasks: []
    property int leftCount: 0
    property int doneCount: 0
    property var fun: ({})           // forge_rewards.view(): xp, level, streak, shields, week, badges, unseen …
    property string dayLabel: ""
    property string weekday: ""
    property string errorText: ""
    property string lastJson: ""
    property bool blinkOn: true      // arcade blink, twice a second: a looping animation would redraw at the screen's rate
    Timer { interval: 500; repeat: true; running: store.atRisk; onTriggered: store.blinkOn = !store.blinkOn }
    property string statusText: ""    // what the AI side is doing (away, bug scan, a report waiting…)
    property string statusKind: "idle"
    property string usageText: ""
    property string editing: ""      // id of the task being edited
    property bool showDone: false
    property bool showTrophies: false
    property int cmdSent: 0          // number of the last command sent
    property int cmdShown: 0         // number of the command whose answer is on screen
    property var order: ({})         // slot → number: a few names take turns
    property var cats: []            // the yard's cats (more join as you level up); replaced only when they change
    property string catKey: ""
    property int hour: new Date().getHours()
    signal cheer()                   // a task was ticked or something earned: every cat hops

    readonly property int streak: fun.streak || 0
    readonly property bool atRisk: !!fun.at_risk
    readonly property var news: fun.unseen || []

    function quote(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'" }
    function run(args) {
        cmdSent += 1
        const slot = cmdSent % 8              // few names: see BarData.qml
        order[slot] = cmdSent
        exec.connectSource(cli + " " + args + " #" + slot)
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source)
            const n = store.order[source.split("#").pop()] || 0
            if (n < store.cmdShown)
                return                      // an older answer arriving late: keep the newer one
            store.cmdShown = n
            const out = (data["stdout"] || "").trim()
            if (!out) {
                store.errorText = (data["stderr"] || "forge_todo.py did not answer").trim().split("\n").pop()
                return
            }
            try {
                const d = JSON.parse(out)
                const st = d.status || {}
                store.statusText = st.text || ""
                store.statusKind = st.kind || "idle"
                store.usageText = st.usage || ""
                delete d.status
                const key = JSON.stringify(d)
                if (key === store.lastJson)
                    return                  // nothing changed: don't rebuild the list
                store.lastJson = key
                if (d.done > store.doneCount || ((d.fun || {}).unseen || []).length > store.news.length)
                    store.cheer()
                const ck = ((d.fun || {}).cats || []).map(c => c.kind).join(",")
                if (ck !== store.catKey) {
                    store.catKey = ck
                    store.cats = (d.fun || {}).cats || []
                }
                store.hour = new Date().getHours()
                store.openTasks = d.tasks.filter(t => !t.done)
                store.doneTasks = d.tasks.filter(t => t.done)
                store.leftCount = d.left
                store.doneCount = d.done
                store.fun = d.fun || {}
                store.weekday = d.weekday
                store.dayLabel = d.pretty_date
                store.errorText = d.error || ""
            } catch (e) {
                store.errorText = "Could not read the task list"
            }
        }
    }

    // the console may change the list at any time: look again every few seconds
    Timer {
        interval: store.expanded ? 2500 : 20000      // each look starts a program: rarely unless you use it
        running: store.active && store.editing === ""; repeat: true; triggeredOnStart: true
        onTriggered: store.run("list")
    }
}
