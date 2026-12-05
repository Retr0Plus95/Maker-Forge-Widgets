// The words of the song, sung along: the line of this moment stays in the middle. Click a line to go there.
import QtQuick

Rectangle {
    id: card
    property var m: ({})                  // the player
    property var words: ({})              // {key, synced, lines, missing, offline}
    property bool rest: false
    property int small: 11
    signal seek(int percent)
    readonly property bool mine: !!m.running && words.key === (m.artist + "\n" + m.title)
    readonly property var lines: mine ? words.lines || [] : []
    property real from: 0                 // the position that was told, and when
    property real at: 0
    property real pos: 0
    readonly property int line: {
        if (!words.synced) return -1
        let i = -1
        for (let k = 0; k < lines.length && lines[k].t <= pos + 0.25; k++) i = k
        return i
    }
    onMChanged: { from = m.pos || 0; at = Date.now(); pos = from }
    Timer { interval: 250; repeat: true; running: card.visible && !card.rest && !!card.m.playing && card.lines.length > 0 && !!card.words.synced
            onTriggered: card.pos = card.from + (Date.now() - card.at) / 1000 }
    radius: 10
    border.color: "#8a6a2c"
    gradient: Gradient {                  // the radio's bakelite
        GradientStop { position: 0; color: "#472470" }
        GradientStop { position: 1; color: "#1f0e36" }
    }
    clip: true
    Text {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 9 }
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: "#ff9f1c"
        font.bold: true
        font.pixelSize: card.small
        text: card.m.running ? "♪ " + card.m.title : "♪ Lyrics"
    }
    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom; margins: 9; topMargin: 4 }
        clip: true
        model: card.lines.length
        spacing: 4
        currentIndex: card.line
        highlightFollowsCurrentItem: false
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: if (currentIndex >= 0 && !moving) positionViewAtIndex(currentIndex, ListView.Center)
        delegate: Text {
            required property int index
            readonly property var one: card.lines[index] || ({})
            readonly property bool now: index === card.line
            width: list.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            text: one.text || "♪"
            color: now ? "#ffcf7a" : card.words.synced && index < card.line ? "#8d78ab" : "#d6c8ea"
            font.bold: now
            font.pixelSize: card.small + (now ? 4 : 1)
            MouseArea { anchors.fill: parent; enabled: !!card.words.synced && card.m.length > 0; cursorShape: Qt.PointingHandCursor
                        onClicked: card.seek(Math.max(0, Math.min(100, Math.round(100 * one.t / card.m.length)))) }
        }
    }
    Text {
        anchors.centerIn: parent
        width: parent.width - 24
        visible: !card.lines.length
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: "#b7a6cf"
        font.pixelSize: card.small
        text: !card.m.running ? "Spotify isn't playing" : !card.mine ? "looking for the words…" : card.words.offline ? "lrclib.net can't be reached"
              : card.words.instrumental ? "♪ instrumental ♪" : "no lyrics found for this song"
    }
}
