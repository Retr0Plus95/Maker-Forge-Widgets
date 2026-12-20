// On the deck: Spotify's queue, or your playlists (forge_spotify.py). A click plays it; the wheel scrolls.
import QtQuick
import org.kde.plasma.components as PlasmaComponents

Rectangle {
    id: box
    property string what: "queue"         // queue, lists or found
    property var spot: ({})               // {state, queue, lists}
    property int small: 11
    signal do_(string what)
    readonly property string text: JSON.stringify(spot[what] || [])      // each reading is a new object: only a change rebuilds the rows
    readonly property var items: JSON.parse(text)
    readonly property string state_: spot.state || ""
    readonly property string note: items.length ? "" : state_ === "login" ? "not connected\nclick to log in" : state_ === "locked" ? "wallet locked\nclick to open"
                                   : state_ === "offline" ? "Spotify can't be reached" : state_ === "busy" ? "Spotify says: later" : state_ === "refused" ? "Spotify refused (Premium?)"
                                   : state_ === "ok" ? (what === "queue" ? "nothing queued" : what === "lists" ? "no playlists" : spot.foundfor ? "nothing found" : "type a song or artist, then Enter\na click queues it, ▶ plays it now") : "…"
    radius: 10
    color: "#1c1026"
    border.color: "#5b3a86"
    clip: true
    ListView {
        id: list
        anchors { fill: parent; leftMargin: 4; rightMargin: 4; bottomMargin: 3; topMargin: 3 }
        clip: true
        model: box.items.length
        boundsBehavior: Flickable.StopAtBounds
        snapMode: ListView.SnapToItem
        onModelChanged: positionViewAtBeginning()
        readonly property real rowH: height > 20 ? height / Math.max(1, Math.round(height / Math.max(18, box.small * 1.9))) : 20      // whole rows: none is cut in half
        delegate: Rectangle {
            id: one
            required property int index
            readonly property var t: box.items[index] || ({})
            width: list.width; height: list.rowH
            radius: 5
            color: mouse.containsMouse ? "#3a2457" : "transparent"
            Rectangle {
                id: art
                x: 2
                anchors.verticalCenter: parent.verticalCenter
                width: list.rowH - 4; height: width
                radius: 3
                color: "#4a2470"
                Text { anchors.centerIn: parent; text: "♪"; color: "#b7a6cf"; font.pixelSize: parent.width * 0.6 }
                Image { anchors.fill: parent; source: one.t.art || ""; sourceSize: Qt.size(64, 64); asynchronous: true; fillMode: Image.PreserveAspectCrop }
            }
            Text {
                id: name
                anchors { left: art.right; leftMargin: 6; verticalCenter: parent.verticalCenter }
                width: Math.min(implicitWidth, one.width - x - (box.what === "found" ? 26 : 4))
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: one.t.title || ""
                color: mouse.containsMouse ? "#ffcf7a" : "#f0e6ff"
                font.pixelSize: Math.max(9, box.small - 1)
            }
            Text {
                anchors { left: name.right; leftMargin: 6; right: parent.right; rightMargin: box.what === "found" ? 24 : 4; verticalCenter: parent.verticalCenter }
                visible: width > 24
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: one.t.sub || ""
                color: "#b7a6cf"
                font.pixelSize: Math.max(8, box.small - 2)
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onWheel: (w) => list.contentY = Math.max(0, Math.min(Math.max(0, list.contentHeight - list.height), (Math.round(list.contentY / list.rowH) + (w.angleDelta.y > 0 ? -1 : 1)) * list.rowH))
                onClicked: if (/^spotify:[a-z]+:[A-Za-z0-9]+$/.test(one.t.uri || "")) box.do_(({ queue: "skip ", lists: "list ", found: "queue " })[box.what] + one.t.uri)
            }
            Text {                        // a found song: play it now
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                visible: box.what === "found"
                text: "▶"
                color: playMouse.containsMouse ? "#ff9f1c" : "#d4a54a"
                font.pixelSize: box.small + 1
                MouseArea { id: playMouse; anchors { fill: parent; margins: -5 } hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: if (/^spotify:track:[A-Za-z0-9]+$/.test(one.t.uri || "")) box.do_("track " + one.t.uri) }
            }
            PlasmaComponents.ToolTip.visible: mouse.containsMouse
            PlasmaComponents.ToolTip.delay: 700
            PlasmaComponents.ToolTip.text: (one.t.title || "") + (one.t.sub ? "  ·  " + one.t.sub : "")
        }
    }
    Text {
        anchors { fill: parent; margins: 6 }
        visible: box.note !== ""
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        text: box.note
        color: "#b7a6cf"
        font.pixelSize: Math.max(9, box.small - 1)
        MouseArea { anchors.fill: parent; enabled: box.state_ === "locked" || box.state_ === "login"; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: box.do_(box.state_ === "login" ? "login" : "unlock") }
    }
}
