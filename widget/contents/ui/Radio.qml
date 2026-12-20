// Spotify as the tabletop radio of retr0plus.se: each song its own station on the amber dial, dark when nothing plays.
// The VU needle only sways (the desktop doesn't tell how loud a song is).
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Rectangle {
    id: radio
    property var m: ({ running: false })
    property bool rest: false
    property int small: 11
    signal do_(string what)
    readonly property bool playing: !!m.playing
    readonly property bool tall: height > 112      // half the width, twice the height: the dial gets its own line
    readonly property bool on: !!m.running && !!m.title
    readonly property color amber: "#ff9f1c"
    readonly property color gold: "#d4a54a"
    readonly property color silk: "#f0e6ff"
    readonly property color silkDim: "#b7a6cf"
    function clock(s) { s = Math.floor(s || 0); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }

    radius: 10
    border.color: "#8a6a2c"
    border.width: 1
    gradient: Gradient {
        GradientStop { position: 0; color: "#4a2470" }
        GradientStop { position: 1; color: "#221036" }
    }

    component Knob: Rectangle {
        id: knob
        property string icon: ""
        property string tip: ""
        property bool lit: false
        property bool usable: radio.on
        property real side: 30
        signal clicked()
        implicitWidth: side; implicitHeight: side
        radius: width / 2
        opacity: usable ? 1 : 0.45
        border.color: lit ? radio.amber : "#5a3e14"
        border.width: lit ? 2 : 1
        gradient: Gradient {
            GradientStop { position: 0; color: knobMouse.containsMouse ? "#ffedc4" : "#f2d08a" }
            GradientStop { position: 1; color: "#8a6426" }
        }
        Kirigami.Icon { anchors.centerIn: parent; width: parent.width * 0.5; height: width; source: knob.icon; isMask: true; color: "#2a1a08" }
        MouseArea { id: knobMouse; anchors.fill: parent; hoverEnabled: true; enabled: knob.usable
                    cursorShape: Qt.PointingHandCursor; onClicked: knob.clicked() }
        PlasmaComponents.ToolTip.text: tip
        PlasmaComponents.ToolTip.visible: tip !== "" && knobMouse.containsMouse
    }

    Component { id: dialPart
        Rectangle {                            // the dial
            radius: 6
            border.color: "#8a6a2c"
            color: radio.playing ? "#ffcf7a" : "#3b2a24"
            clip: true
            Repeater {                         // 88 to 108, a line each MHz, a number each four
                model: 21
                Item {
                    required property int index
                    x: parent.width * (0.05 + 0.9 * index / 20)
                    height: parent.height
                    Rectangle { y: 3; width: 1; height: parent.height * (index % 4 ? 0.16 : 0.3); color: radio.playing ? "#241408" : "#5a4030" }
                    Text { visible: index % 4 === 0; anchors.horizontalCenter: parent.left; y: parent.height * 0.36
                           text: 88 + index; font.family: "monospace"; font.pixelSize: radio.small - 1
                           color: radio.playing ? "#241408" : "#6a5040" }
                }
            }
            Text { x: 6; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; text: "FM"; font.family: "monospace"; font.bold: true
                   font.pixelSize: radio.small - 1; color: radio.playing ? "#5a3a1a" : "#5a4030" }
            Text { anchors.right: parent.right; anchors.rightMargin: 6; anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                   text: radio.on ? radio.m.station.toFixed(1) + " MHz" : "--.-"; font.family: "monospace"; font.bold: true
                   font.pixelSize: radio.small; color: radio.playing ? "#8a2c10" : "#6a5040" }
            Rectangle {                        // the needle tunes to the song
                width: 2; height: parent.height
                color: "#c0302c"
                x: parent.width * (0.05 + 0.9 * ((radio.on ? radio.m.station : 88) - 88) / 20) - 1
                Behavior on x { NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } }
            }
        }
    }
    Component { id: vuPart
        Rectangle {                            // VU meter
            id: vu
            implicitHeight: Math.min(52, radio.tall ? radio.height * 0.36 : radio.height - 14)
            implicitWidth: implicitHeight * 1.7
            radius: 5
            color: radio.playing ? "#f3e2b8" : "#6f6248"
            border.color: "#8a6a2c"
            border.width: 2
            clip: true
            property real at: -50
            Rectangle { anchors { right: parent.right; top: parent.top; margins: 6 } width: parent.width * 0.26; height: 3; color: "#c0302c" }
            Rectangle { anchors { left: parent.left; top: parent.top; margins: 6 } width: parent.width * 0.55; height: 2; y: 6; color: "#3a2410" }
            Rectangle {
                width: 2; height: parent.height * 0.82
                x: parent.width / 2 - 1
                anchors.bottom: parent.bottom
                color: "#241408"
                transformOrigin: Item.Bottom
                rotation: vu.at
            }
            Timer { interval: 200; repeat: true; running: radio.playing && !radio.rest && vu.visible
                    onTriggered: vu.at += (-28 + Math.random() * 58 - vu.at) * 0.4
                    onRunningChanged: if (!running) vu.at = -50 }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: radio.tall ? 8 : 0
        spacing: 4
        RowLayout {
            visible: radio.tall
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8
            Loader { active: radio.tall; sourceComponent: dialPart; Layout.fillWidth: true; Layout.fillHeight: true }
            Loader { active: radio.tall; sourceComponent: vuPart; Layout.alignment: Qt.AlignVCenter }
        }
    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.maximumHeight: radio.tall ? 64 : 1000
        Layout.margins: 4
        Layout.leftMargin: radio.tall ? 2 : 10
        Layout.rightMargin: radio.tall ? 2 : 10
        spacing: 10

        Loader { visible: active; active: !radio.tall && radio.width > 620; sourceComponent: dialPart
                 Layout.fillHeight: true; Layout.preferredWidth: Math.min(radio.width * 0.24, 320) }

        Rectangle {                            // cover
            Layout.fillHeight: true
            Layout.preferredWidth: height
            color: "#1a0c2c"
            border.color: "#8a6a2c"
            radius: 4
            clip: true
            Image { anchors.fill: parent; anchors.margins: 1; fillMode: Image.PreserveAspectCrop; asynchronous: true
                    source: radio.on ? radio.m.art || "" : ""; sourceSize: Qt.size(160, 160) }
            Kirigami.Icon { anchors.centerIn: parent; width: parent.width * 0.5; height: width; visible: !(radio.on && radio.m.art)
                            source: "media-optical-audio"; opacity: 0.4 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: radio.do_("open") }
        }

        ColumnLayout {                         // song, artist, where in it (click to seek)
            Layout.fillWidth: true
            Layout.minimumWidth: 90
            spacing: 1
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: radio.on ? radio.m.title : radio.m.running ? "Nothing playing" : "Spotify is off"
                color: radio.silk
                font.bold: true
                font.pixelSize: radio.small + 3
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: radio.on ? radio.m.artist + (radio.m.album ? "  ·  " + radio.m.album : "") : "Press the knob to switch it on"
                color: radio.silkDim
                font.pixelSize: radio.small
                elide: Text.ElideRight
            }
            RowLayout {
                Layout.fillWidth: true
                visible: radio.on && (radio.tall || radio.height > 50)
                spacing: 6
                Text { text: radio.clock(radio.m.pos); color: radio.silkDim; font.pixelSize: radio.small - 1 }
                Item {
                    Layout.fillWidth: true
                    implicitHeight: 12
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width; height: 4; radius: 2
                        color: "#5a3a86"
                        Rectangle { height: 4; radius: 2; color: radio.amber
                                    width: radio.m.length ? parent.width * Math.min(1, radio.m.pos / radio.m.length) : 0 }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: (e) => radio.do_("seek " + Math.max(0, Math.min(100, Math.round(100 * e.x / width)))) }
                }
                Text { text: radio.clock(radio.m.length); color: radio.silkDim; font.pixelSize: radio.small - 1 }
            }
        }

        Loader { visible: active; active: !radio.tall && radio.width > 820; sourceComponent: vuPart; Layout.alignment: Qt.AlignVCenter }

        Row {                                  // the controls
            Layout.alignment: Qt.AlignVCenter
            spacing: 6
            Knob { anchors.verticalCenter: parent.verticalCenter; side: 24; visible: radio.width > 520; icon: "media-playlist-shuffle"; lit: !!radio.m.shuffle
                   tip: radio.m.shuffle ? "Shuffle is on" : "Shuffle is off"; onClicked: radio.do_("shuffle") }
            Knob { anchors.verticalCenter: parent.verticalCenter; icon: "media-skip-backward"; tip: "Previous"; onClicked: radio.do_("previous") }
            Knob { side: 38; usable: true; icon: radio.playing ? "media-playback-pause" : "media-playback-start"; lit: radio.playing
                   tip: !radio.m.running ? "Start Spotify" : radio.playing ? "Pause" : "Play"
                   onClicked: radio.do_(radio.m.running ? "play" : "open") }
            Knob { anchors.verticalCenter: parent.verticalCenter; icon: "media-skip-forward"; tip: "Next"; onClicked: radio.do_("next") }
            Knob { anchors.verticalCenter: parent.verticalCenter; side: 24; visible: radio.width > 520
                   icon: radio.m.repeat === "Track" ? "media-playlist-repeat-song" : "media-playlist-repeat"
                   lit: !!radio.m.repeat && radio.m.repeat !== "None"
                   tip: radio.m.repeat === "Track" ? "Repeats this song" : radio.m.repeat === "Playlist" ? "Repeats the list" : "Repeat is off"
                   onClicked: radio.do_("repeat") }
        }

        Item {                                 // Spotify's own volume: wheel or drag
            id: vol
            visible: radio.on && radio.m.volume !== null && radio.width > 460
            Layout.preferredWidth: radio.width > 700 ? 80 : 54
            implicitHeight: 20
            property real drag: -1
            readonly property real v: drag >= 0 ? drag : radio.m.volume || 0
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: 5; radius: 3
                color: "#5a3a86"
                Rectangle { width: parent.width * vol.v / 100; height: parent.height; radius: 3; color: radio.gold }
            }
            MouseArea {
                id: volMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                function at(x) { return Math.max(0, Math.min(100, Math.round(100 * x / width))) }
                onPressed: (e) => vol.drag = at(e.x)
                onPositionChanged: (e) => { if (pressed) vol.drag = at(e.x) }
                onReleased: volSend.restart()
                onWheel: (w) => { vol.drag = Math.max(0, Math.min(100, vol.v + (w.angleDelta.y > 0 ? 5 : -5))); volSend.restart() }
            }
            Timer { id: volSend; interval: 200; onTriggered: { radio.do_("volume " + Math.round(vol.drag)); volDone.restart() } }
            Timer { id: volDone; interval: 2500; onTriggered: vol.drag = -1 }
            PlasmaComponents.ToolTip.text: "Spotify's volume " + Math.round(v) + "%"
            PlasmaComponents.ToolTip.visible: volMouse.containsMouse
        }
    }
    }
}
