// Two big lines: the one being sung and the next. They roll on with the song.
import QtQuick

Item {
    id: row
    property var m: ({})                  // the player
    property var words: ({})              // {key, synced, lines, missing, offline}
    property bool rest: false
    property int small: 11
    signal seek(int percent)
    readonly property bool mine: !!m.running && words.key === (m.artist + "\n" + m.title)
    readonly property var lines: mine ? words.lines || [] : []
    readonly property bool synced: mine && !!words.synced
    property real from: 0                 // the position that was told, and when
    property real at: 0
    property real pos: 0
    readonly property int line: {
        if (synced) {
            let i = -1
            for (let k = 0; k < lines.length && lines[k].t <= pos + 0.25; k++) i = k
            return i
        }
        // no times known: as far into the words as into the song
        return lines.length && m.length > 0 ? Math.min(lines.length - 1, Math.floor(lines.length * pos / m.length)) : 0
    }
    readonly property real lineH: height / 2
    onMChanged: { from = m.pos || 0; at = Date.now(); pos = from }
    Timer { interval: 250; repeat: true; running: row.visible && !row.rest && !!row.m.playing && row.lines.length > 0
            onTriggered: row.pos = row.from + (Date.now() - row.at) / 1000 }
    clip: true
    Item {
        anchors { fill: parent; margins: 1 }
        clip: true
        Item {
            id: roll
            objectName: "roll"
            width: parent.width
            property int shown: row.line          // rolls when the line changes; a new song starts in place
            // ten steps of a timer: an animation would draw the monitor at its own rate, 240 times a second
            readonly property real goal: -row.lineH * shown
            property real start: 0
            property real last: 0
            property int step: 10
            y: step >= 10 ? goal : start + (goal - start) * (1 - Math.pow(1 - step / 10, 3))
            onGoalChanged: {
                if (row.visible && !row.rest) { start = last; step = 0 }
                last = goal
            }
            Timer { interval: 35; repeat: true; running: roll.step < 10; onTriggered: roll.step += 1 }
            Repeater {
                model: row.lines.length
                Item {
                    id: one
                    required property int index
                    readonly property var l: row.lines[index] || ({})
                    readonly property bool now: index === row.line
                    y: index * row.lineH
                    width: roll.width
                    height: row.lineH
                    visible: Math.abs(index - row.line) <= 3      // the rest isn't drawn
                    Text {
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        text: one.l.text || "♪"
                        color: one.now ? "#ffcf7a" : "#b7a6cf"
                        opacity: one.now ? 1 : 0.55
                        font.bold: one.now
                        fontSizeMode: Text.HorizontalFit      // a long line gets smaller before it is cut
                        minimumPixelSize: Math.max(9, row.small - 1)
                        font.pixelSize: Math.max(9, Math.min(row.small * (one.now ? 2.4 : 1.7), row.lineH * (one.now ? 0.74 : 0.56)))
                    }
                    MouseArea { anchors.fill: parent; enabled: row.synced && row.m.length > 0; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: row.seek(Math.max(0, Math.min(100, Math.round(100 * one.l.t / row.m.length)))) }
                }
            }
        }
    }
    Text {
        anchors.centerIn: parent
        width: parent.width - 24
        visible: !row.lines.length
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: "#b7a6cf"
        font.pixelSize: row.small
        text: !row.mine ? "♪ looking for the words…" : row.words.offline ? "♪ lrclib.net can't be reached"
              : row.words.instrumental ? "♪ instrumental ♪" : "♪ no lyrics found for this song"
    }
}
