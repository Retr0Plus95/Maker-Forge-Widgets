// The home network tile: the map, the picked device and what happened. mfw_net.py does all the looking (or hands it
// to Kira's network watchdog when Kira is installed: then this is its quick view); this only shows what it says. Names come from devices on the network: plain text everywhere. Light: one look every 30 s
// while the tile is seen and the screen is open, nothing at all otherwise.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.plasma5support as P5Support

Item {
    id: root
    property bool rest: false                // screen locked: no looking, no moving
    readonly property string cli: "python3 '@MFW_NET@'"
    property var now: ({ devices: [], findings: [], events: [], why: "", home: true, swept: 0 })
    property string picked: ""
    property bool busy: false
    property string said: ""
    property int sent: 0
    property bool hideAway: false            // improvement 8: only who is here now
    property bool naming: false
    property bool showLog: false
    readonly property int count: now.devices.filter(d => d.here).length
    readonly property int away: now.devices.length - count
    readonly property int fresh: now.devices.filter(d => !d.ok).length
    readonly property int worst: now.findings.reduce((m, f) => Math.max(m, f.level), 0)
    readonly property var dev: now.devices.find(d => d.key === picked) || null
    // Kira's safety score (her 7c.29): the number, and below only the three fixes worth most. Without her: the findings, as before
    readonly property var score: now.score && now.score.now !== undefined ? now.score : null
    readonly property string headline: now.why ? now.why : (score ? "safety " + score.now + " · " : "") + (fresh ? fresh + (fresh === 1 ? " new device" : " new devices")
                                       : count + " here" + (away ? " · " + away + " away" : "")
                                         + " · " + (now.findings.length ? now.findings.length + " to look at" : "all calm"))
    readonly property var icons: ({ router: "⌂", me: "★", phone: "▯", computer: "▭", tv: "▣", printer: "⎙", camera: "◉",
                                    console: "◈", speaker: "♪", iot: "✦", unknown: "·" })

    function run(args) {
        sent += 1
        if (args !== "look") {
            busy = true
            said = ""
        }
        exec.connectSource(cli + " " + args + " #" + args.split(" ")[0] + sent % 4)      // few names: see BarData.qml
    }
    function act(verb, extra) {              // only a MAC address (and base64) ever reaches the command line
        if (/^[0-9a-f]{2}(:[0-9a-f]{2}){5}$/.test(picked))
            run(verb + " " + picked + (extra !== undefined ? " " + extra : ""))
    }
    function ago(t) {
        const s = Math.round(Date.now() / 1000 - t)
        return !t ? "never" : s < 90 ? "just now" : s < 5400 ? Math.round(s / 60) + " min ago"
             : s < 129600 ? Math.round(s / 3600) + " h ago" : Qt.formatDateTime(new Date(t * 1000), "d MMM")
    }
    function b64(text) {                     // UTF-8, then base64: names reach the program as letters and digits only
        const bytes = unescape(encodeURIComponent(text))
        return Qt.btoa(bytes) || "''"
    }
    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source)
            if (source.split("#").pop().startsWith("look")) {
                try { root.now = JSON.parse(data["stdout"]) } catch (e) { root.said = "no answer from mfw_net.py" }
                return
            }
            root.busy = false
            root.said = data["exit code"] ? (data["stderr"] || "").trim().slice(0, 160) : (data["stdout"] || "").trim().slice(0, 80)
            root.run("look")
        }
    }
    Timer { interval: 30000; repeat: true; running: root.visible && !root.rest; triggeredOnStart: true; onTriggered: root.run("look") }
    Timer { id: clearSaid; interval: 6000; onTriggered: root.said = "" }
    onSaidChanged: if (said) clearSaid.restart()

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: "#140b24"
        border { width: 1; color: root.worst >= 3 ? "#ff3c38" : "#4a3570" }

        ColumnLayout {
            anchors { fill: parent; margins: 10 }
            spacing: 5
            RowLayout {
                Text { text: "NETWORK"; color: "#e0b341"; font { bold: true; pixelSize: 12; letterSpacing: 2 } }
                Text {
                    Layout.fillWidth: true
                    text: root.headline; textFormat: Text.PlainText; elide: Text.ElideRight
                    color: root.fresh ? "#ff8a80" : "#d8c9f0"; font.pixelSize: 11
                }
                PlasmaComponents.ToolButton {             // 8: hide who is away
                    visible: root.away > 0
                    icon.name: root.hideAway ? "view-hidden" : "view-visible"
                    checkable: true; checked: root.hideAway
                    onToggled: root.hideAway = checked
                    PlasmaComponents.ToolTip { text: root.hideAway ? "Show devices that are away" : "Only show who is here now" }
                }
                PlasmaComponents.ToolButton {             // 10: the log
                    icon.name: "view-history"
                    checkable: true; checked: root.showLog
                    onToggled: root.showLog = checked
                    PlasmaComponents.ToolTip { text: "What happened lately" }
                }
                PlasmaComponents.ToolButton {             // with Kira: her Network watch page (map, checks, tools, settings)
                    visible: !!root.now.kira
                    icon.name: "network-workgroup"
                    onClicked: Qt.openUrlExternally(root.now.kira)
                    PlasmaComponents.ToolTip { text: "Open Network watch in Kira: checks, tools, uptime, settings" }
                }
                PlasmaComponents.Button {
                    text: root.busy ? "Busy…" : root.now.home ? "Scan" : "This is my network"
                    enabled: !root.busy
                    onClicked: root.run(root.now.home ? "scan" : "home")
                }
            }
            Text {                                   // with Kira: the internet's health and lockdown, in one line
                visible: !!root.now.internet
                Layout.fillWidth: true
                text: root.now.internet ? "internet: " + root.now.internet.said + (root.now.locked ? "  ·  LOCKDOWN on" : "") : ""
                textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 11
                color: !root.now.internet ? "#b8a6d6" : root.now.internet.state === "bad" ? "#ff8a80"
                       : root.now.internet.state === "warn" ? "#ffb55c" : "#8fd18f"
            }
            NetMap {
                visible: !root.showLog
                Layout.fillWidth: true
                Layout.fillHeight: true
                devices: root.hideAway ? root.now.devices.filter(d => d.here || d.role === "router") : root.now.devices
                picked: root.picked
                icons: root.icons
                live: !root.now.why && root.visible && !root.rest
                onPick: key => { root.picked = root.picked === key ? "" : key; root.naming = false }
            }
            ListView {                               // 10: the last events
                visible: root.showLog
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.now.events
                delegate: Text {
                    required property var modelData
                    width: ListView.view.width
                    text: Qt.formatDateTime(new Date(modelData.t * 1000), "d MMM hh:mm") + "  " + modelData.text
                    textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 11
                    color: modelData.kind === "new" ? "#ff8a80" : modelData.kind === "port" ? "#ffb55c" : "#b8a6d6"
                }
                Text { visible: !root.now.events.length; text: "nothing has happened yet"; color: "#7d6a9e"; font.pixelSize: 11 }
            }
            ColumnLayout {                           // the picked device
                visible: !!root.dev
                spacing: 2
                RowLayout {
                    Text {
                        Layout.fillWidth: true
                        visible: !root.naming
                        text: root.dev ? (root.icons[root.dev.kind] || "·") + " " + root.dev.label + "  ·  " + root.dev.ip
                                         + (root.dev.random ? "  ·  private address" : "") : ""
                        textFormat: Text.PlainText; elide: Text.ElideRight; color: "#ffd88a"; font.pixelSize: 12
                    }
                    QQC2.TextField {                 // 1: name it
                        id: nameField
                        visible: root.naming
                        Layout.fillWidth: true
                        maximumLength: 40
                        placeholderText: "a name for it (empty: forget the name)"
                        onAccepted: { root.act("name64", root.b64(text.trim())); root.naming = false }
                        Keys.onEscapePressed: root.naming = false
                    }
                    PlasmaComponents.ToolButton {
                        icon.name: root.naming ? "dialog-ok" : "edit-rename"
                        enabled: !root.busy
                        onClicked: {
                            if (root.naming) { nameField.accepted(); return }
                            nameField.text = root.dev && root.dev.name ? root.dev.name : ""
                            root.naming = true
                            nameField.forceActiveFocus()
                        }
                        PlasmaComponents.ToolTip { text: "Name this device" }
                    }
                    PlasmaComponents.Button { visible: !!root.dev && !root.dev.ok; text: "I know it"; enabled: !root.busy; onClicked: root.act("ok") }
                    PlasmaComponents.Button {        // 9: its web page
                        visible: !!root.dev && !!root.dev.web
                        text: "Open"
                        onClicked: Qt.openUrlExternally(root.dev.web)
                    }
                    PlasmaComponents.Button {        // 10: look at just this one
                        visible: !!root.dev && root.dev.here && root.dev.role !== "me"
                        text: "Scan"; enabled: !root.busy; onClicked: root.act("scan")
                    }
                    PlasmaComponents.Button {        // 6: wake it
                        visible: !!root.dev && !root.dev.here
                        text: "Wake"; enabled: !root.busy; onClicked: root.act("wake")
                    }
                    PlasmaComponents.Button { visible: !!root.dev && !root.dev.here; text: "Forget"; enabled: !root.busy; onClicked: root.act("forget") }
                }
                RowLayout {                          // 3, 4, 5: seen, the last 24 hours, how quickly it answers
                    spacing: 8
                    Text {
                        text: root.dev ? (root.dev.here ? "here now" : "last seen " + root.ago(root.dev.last))
                                         + " · first " + root.ago(root.dev.first)
                                         + (root.dev.here && root.dev.ms ? " · " + root.dev.ms + " ms" : "") : ""
                        textFormat: Text.PlainText
                        color: root.dev && root.dev.ms > 50 ? "#ffb55c" : "#b8a6d6"; font.pixelSize: 11
                    }
                    Row {
                        spacing: 1
                        Repeater {
                            model: root.dev ? root.dev.day || [] : []
                            Rectangle {
                                required property var modelData
                                width: 4; height: 10; radius: 1
                                color: modelData ? "#e0b341" : "#2e2147"
                            }
                        }
                        PlasmaComponents.ToolTip { text: "The last 24 hours: gold when it was here" }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    readonly property var ports: root.dev ? Object.keys(root.dev.ports || {}) : []
                    text: ports.length ? "open: " + ports.map(p => p + " " + root.dev.ports[p]).join(", ")
                                       : root.dev && root.dev.scanned ? "no open ports found" : "not scanned yet"
                    textFormat: Text.PlainText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight
                    color: "#b8a6d6"; font.pixelSize: 11
                }
            }
            Repeater {                               // security, worst first; or what the last button said
                model: root.said ? [{ level: 1, text: root.said }]
                       : (root.dev ? root.now.findings.filter(f => f.key === root.picked) : root.score ? root.score.top : root.now.findings).slice(0, 3)
                Text {
                    required property var modelData
                    Layout.fillWidth: true
                    text: (modelData.level >= 3 ? "● " : "○ ") + modelData.text + (modelData.do && !root.dev ? "  → " + modelData.do : "")
                    textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 11
                    color: modelData.level >= 3 ? "#ff8a80" : modelData.level === 2 ? "#ffb55c" : "#b8a6d6"
                }
            }
        }
    }
}
