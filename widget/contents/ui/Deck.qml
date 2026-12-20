// Spotify as one walnut receiver: the cover, the words, the dial with its knobs, and the queue and playlists behind piano keys.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Rectangle {
    id: deck
    property var m: ({ running: false })
    property var words: ({})
    property var spot: ({})
    property bool rest: false
    property int small: 11
    property string tab: "queue"
    property real sleepAt: 0              // when the music stops by itself
    property int sleepFor: 0              // minutes: 0, 15, 30, 60
    property int sleepLeft: 0
    signal do_(string what)
    readonly property bool playing: !!m.playing
    readonly property bool mine: !!spot.heart && !!m.uri && spot.heart.uri === m.uri      // known for this song
    readonly property bool loved: mine && !!spot.heart.on
    readonly property bool on: !!m.running && !!m.title
    readonly property color amber: "#ff9f1c"
    readonly property color gold: "#d4a54a"
    function clock(s) { s = Math.floor(s || 0); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0") }
    function sleep(d) {
        const all = [0, 15, 30, 60]
        sleepFor = all[(all.indexOf(sleepFor) + d + 4) % 4]
        sleepLeft = sleepFor
        sleepAt = sleepFor ? Date.now() + sleepFor * 60000 : 0
    }
    Timer {
        interval: 5000; repeat: true; running: deck.sleepAt > 0
        onTriggered: {
            deck.sleepLeft = Math.max(0, Math.ceil((deck.sleepAt - Date.now()) / 60000))
            if (Date.now() < deck.sleepAt) return
            deck.sleepAt = 0; deck.sleepFor = 0
            if (deck.playing) deck.do_("play")
        }
    }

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
        property string glyph: ""
        property color ink: "#2a1a08"
        property bool lit: false
        property bool usable: deck.on
        property real side: 28
        signal clicked()
        implicitWidth: side; implicitHeight: side
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        radius: width / 2
        opacity: usable ? 1 : 0.45
        border.color: lit ? deck.amber : "#5a3e14"
        border.width: lit ? 2 : 1
        gradient: Gradient {
            GradientStop { position: 0; color: knobMouse.containsMouse ? "#ffedc4" : "#f2d08a" }
            GradientStop { position: 1; color: "#8a6426" }
        }
        Text { anchors.centerIn: parent; visible: knob.glyph !== ""; text: knob.glyph; color: knob.ink; font.pixelSize: knob.side * 0.62 }
        Kirigami.Icon { visible: knob.glyph === ""; anchors.centerIn: parent; width: parent.width * 0.5; height: width; source: knob.icon; isMask: true; color: "#2a1a08" }
        MouseArea { id: knobMouse; anchors.fill: parent; hoverEnabled: true; enabled: knob.usable; cursorShape: Qt.PointingHandCursor; onClicked: knob.clicked() }
        PlasmaComponents.ToolTip.text: tip
        PlasmaComponents.ToolTip.visible: tip !== "" && knobMouse.containsMouse
    }
    component Cheek: Rectangle {          // the walnut ends, with their screws
        id: cheek
        width: 14
        radius: 8
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#6b4023" }
            GradientStop { position: 0.4; color: "#8a5630" }
            GradientStop { position: 0.7; color: "#6f4426" }
            GradientStop { position: 1; color: "#3c2211" }
        }
        Repeater {
            model: 3                      // the grain
            Rectangle { required property int index; x: 3 + index * 4; y: 6; width: 1; height: cheek.height - 12; color: "#2a1508"; opacity: 0.35 }
        }
        Repeater {
            model: 2
            Rectangle { required property int index; x: 3; y: index ? cheek.height - 14 : 6; width: 8; height: 8; radius: 4; color: "#d4a54a"; border.color: "#5a3e14"
                        Rectangle { anchors.centerIn: parent; width: 6; height: 1; color: "#3a2408"; rotation: parent.index ? -20 : 40 } }
        }
    }
    component Lamp: Row {                 // a jewel lamp and what it stands for
        id: lamp
        property bool lit: false
        property color jewel: "#ff4d3a"
        property string text: ""
        spacing: 3
        Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; border.color: "#8a6a2c"
                    color: lamp.lit ? lamp.jewel : Qt.darker(lamp.jewel, 3.4)
                    Rectangle { x: 2; y: 1; width: 3; height: 2; radius: 1; color: "#fff"; opacity: lamp.lit ? 0.8 : 0.2 } }
        Text { anchors.verticalCenter: parent.verticalCenter; text: lamp.text; color: deck.gold; opacity: lamp.lit ? 1 : 0.55; font.pixelSize: 8; font.bold: true; font.letterSpacing: 0.8 }
    }

    Cheek { x: 0; height: parent.height }
    Cheek { anchors.right: parent.right; height: parent.height }

    RowLayout {
        anchors { fill: parent; leftMargin: 22; rightMargin: 22; topMargin: 8; bottomMargin: 8 }
        spacing: 12

        Rectangle {                            // cover
            Layout.fillHeight: true
            Layout.preferredWidth: height
            color: "#1a0c2c"
            border.color: deck.gold
            border.width: 2
            radius: 4
            clip: true
            Image { anchors.fill: parent; anchors.margins: 2; fillMode: Image.PreserveAspectCrop; asynchronous: true
                    source: deck.on ? deck.m.art || "" : ""; sourceSize: Qt.size(360, 360) }
            Kirigami.Icon { anchors.centerIn: parent; width: parent.width * 0.5; height: width; visible: !(deck.on && deck.m.art); source: "media-optical-audio"; opacity: 0.4 }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: deck.do_("open") }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 3
            RowLayout {                        // the song, and the transport
                Layout.fillWidth: true
                spacing: 8
                Column {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 60
                    Text { width: parent.width; textFormat: Text.PlainText; elide: Text.ElideRight; color: "#f0e6ff"; font.bold: true; font.pixelSize: deck.small + 3
                           text: deck.on ? deck.m.title : "Nothing playing" }
                    Text { width: parent.width; textFormat: Text.PlainText; elide: Text.ElideRight; color: deck.spot.note ? deck.amber : "#b7a6cf"; font.pixelSize: deck.small - 1
                           text: deck.spot.note ? deck.spot.note : deck.on ? deck.m.artist + (deck.m.album ? "  ·  " + deck.m.album : "") : "" }
                }
                Row {
                    spacing: 5
                    Layout.preferredHeight: 38
                    Knob { side: 22; icon: "media-playlist-shuffle"; lit: !!deck.m.shuffle; tip: deck.m.shuffle ? "Shuffle is on" : "Shuffle is off"; onClicked: deck.do_("shuffle") }
                    Knob { icon: "media-skip-backward"; tip: "Previous"; onClicked: deck.do_("previous") }
                    Knob { side: 38; usable: true; icon: deck.playing ? "media-playback-pause" : "media-playback-start"; lit: deck.playing
                           tip: !deck.m.running ? "Start Spotify" : deck.playing ? "Pause" : "Play"; onClicked: deck.do_(deck.m.running ? "play" : "open") }
                    Knob { icon: "media-skip-forward"; tip: "Next"; onClicked: deck.do_("next") }
                    Knob { side: 22; icon: deck.m.repeat === "Track" ? "media-playlist-repeat-song" : "media-playlist-repeat"; lit: !!deck.m.repeat && deck.m.repeat !== "None"
                           tip: deck.m.repeat === "Track" ? "Repeats this song" : deck.m.repeat === "Playlist" ? "Repeats the list" : "Repeat is off"; onClicked: deck.do_("repeat") }
                    Knob { side: 28; glyph: deck.loved ? "♥" : "♡"; ink: deck.loved ? "#c0182c" : "#2a1a08"; lit: deck.loved; usable: deck.on && deck.mine
                           tip: deck.spot.may === false ? "Log in once more, in a terminal: backend/mfw_spotify.py login" : deck.loved ? "In your songs: click takes it out" : "Save to your songs"
                           onClicked: deck.do_("heart " + deck.m.uri + (deck.loved ? " off" : " on")) }
                }
            }
            RowLayout {                        // the words, the VU meter and the lamps
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 6
                    color: "#150b1e"
                    border.color: "#5b3a86"
                    LyricsRow { anchors { fill: parent; margins: 2 } m: deck.m; words: deck.words; rest: deck.rest; small: deck.small; onSeek: (p) => deck.do_("seek " + p) }
                }
                ColumnLayout {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 78
                    Layout.maximumWidth: 78
                    spacing: 3
                    Rectangle {                // VU meter: it only sways
                        id: vu
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.maximumHeight: 50
                        radius: 4
                        color: deck.playing ? "#f3e2b8" : "#6f6248"
                        border.color: "#8a6a2c"
                        border.width: 2
                        clip: true
                        property real at: -50
                        Rectangle { x: 6; y: 6; width: parent.width * 0.55; height: 2; color: "#3a2410" }
                        Rectangle { anchors { right: parent.right; top: parent.top; margins: 6 } width: parent.width * 0.26; height: 3; color: "#c0302c" }
                        Text { x: 6; anchors.bottom: parent.bottom; anchors.bottomMargin: 2; text: "VU"; color: "#5a3a1a"; font.pixelSize: 8; font.bold: true }
                        Rectangle { width: 2; height: parent.height * 0.82; x: parent.width / 2 - 1; anchors.bottom: parent.bottom; color: "#241408"; transformOrigin: Item.Bottom; rotation: vu.at; antialiasing: true }
                        Timer { interval: 200; repeat: true; running: deck.playing && !deck.rest && vu.visible
                                onTriggered: vu.at += (-28 + Math.random() * 58 - vu.at) * 0.4
                                onRunningChanged: if (!running) vu.at = -50 }
                    }
                    Lamp { lit: deck.playing; text: "ON AIR" }
                    Lamp { lit: deck.on; jewel: "#4dff9a"; text: "STEREO" }
                }
            }
            RowLayout {                        // the dial and the knobs
                Layout.fillWidth: true
                Layout.preferredHeight: 50
                Layout.maximumHeight: 50
                spacing: 6
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 5
                        border.color: "#8a6a2c"
                        color: deck.playing ? "#ffcf7a" : "#3b2a24"
                        clip: true
                        Repeater {
                            model: 21
                            Item {
                                required property int index
                                x: parent.width * (0.04 + 0.92 * index / 20)
                                height: parent.height
                                Rectangle { y: 2; width: 1; height: parent.height * (index % 4 ? 0.2 : 0.36); color: deck.playing ? "#241408" : "#5a4030" }
                                Text { visible: index % 4 === 0; anchors.horizontalCenter: parent.left; y: parent.height * 0.4; text: 88 + index; font.family: "monospace"; font.pixelSize: 10
                                       color: deck.playing ? "#241408" : "#6a5040" }
                            }
                        }
                        Rectangle { width: 2; height: parent.height; color: "#c0302c"
                                    x: parent.width * (0.04 + 0.92 * ((deck.on ? deck.m.station : 88) - 88) / 20) - 1
                                    Behavior on x { NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } } }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Text { text: deck.clock(deck.m.pos); color: "#b7a6cf"; font.pixelSize: deck.small - 2 }
                        Item {
                            Layout.fillWidth: true
                            implicitHeight: 12
                            Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: "#5a3a86"
                                        Rectangle { height: 4; radius: 2; color: deck.amber; width: deck.m.length ? parent.width * Math.min(1, deck.m.pos / deck.m.length) : 0 } }
                            MouseArea { anchors.fill: parent; enabled: deck.m.length > 0; cursorShape: Qt.PointingHandCursor
                                        onClicked: (e) => deck.do_("seek " + Math.max(0, Math.min(100, Math.round(100 * e.x / width)))) }
                        }
                        Text { text: deck.clock(deck.m.length); color: "#b7a6cf"; font.pixelSize: deck.small - 2 }
                    }
                }
                Rotary { side: 36; label: "TUNING"; usable: deck.on && deck.m.length > 0; value: deck.m.length ? deck.m.pos / deck.m.length : 0
                         tip: "Turn: through the song"; onChosen: (v) => deck.do_("seek " + Math.round(100 * v)) }
                Rotary { side: 36; label: "VOLUME"; usable: deck.on && deck.m.volume !== null; value: (deck.m.volume || 0) / 100
                         tip: "Spotify's volume " + Math.round(100 * shown) + "%"; onChosen: (v) => deck.do_("volume " + Math.round(100 * v)) }
                Rotary { side: 36; steps: true; lit: deck.sleepAt > 0; label: deck.sleepAt > 0 ? deck.sleepLeft + " MIN" : "SLEEP"; value: [0, 15, 30, 60].indexOf(deck.sleepFor) / 3
                         tip: deck.sleepAt > 0 ? "Pauses in " + deck.sleepLeft + " min" : "Sleep timer: 15, 30 or 60 minutes"; onTurned: (d) => deck.sleep(d); onClicked: deck.sleep(1) }
            }
        }

        ColumnLayout {                         // the list, behind piano keys
            Layout.fillHeight: true
            Layout.preferredWidth: Math.max(190, deck.width * 0.29)
            Layout.maximumWidth: Math.max(190, deck.width * 0.29)
            spacing: 0
            Row {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: [["queue", "NEXT"], ["lists", "PLAYLISTS"], ["found", "SEARCH"]]
                    Rectangle {
                        id: key
                        required property var modelData
                        readonly property bool down: deck.tab === modelData[0]
                        width: (parent.width - 4) / 3; height: 24
                        radius: 3
                        border.color: "#5a3e14"
                        gradient: Gradient {
                            GradientStop { position: 0; color: key.down ? "#c9bb9c" : "#fbf3dd" }
                            GradientStop { position: 1; color: key.down ? "#a8986f" : "#d8c9a4" }
                        }
                        Rectangle { x: 7; anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; radius: 3; color: key.down ? "#ff4d3a" : "#5a3a30" }
                        Text { anchors.centerIn: parent; anchors.verticalCenterOffset: key.down ? 1 : 0; text: key.modelData[1]; color: "#2a1a08"; font.pixelSize: 9; font.bold: true; font.letterSpacing: 0.5 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { deck.tab = key.modelData[0]; if (deck.tab === "found") ask.forceActiveFocus() } }
                    }
                }
            }
            Rectangle {                        // what to look for
                visible: deck.tab === "found"
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                Layout.topMargin: 2
                radius: 4
                color: "#f3e2b8"
                border.color: ask.activeFocus ? deck.amber : "#8a6a2c"
                border.width: ask.activeFocus ? 2 : 1
                TextInput {
                    id: ask
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    maximumLength: 100
                    selectByMouse: true
                    color: "#2a1a08"
                    font.pixelSize: deck.small
                    onAccepted: if (text.trim()) deck.do_("find " + Qt.btoa(encodeURIComponent(text.trim())))      // base64: nothing of it means anything to a shell
                    Keys.onEscapePressed: { text = ""; focus = false }
                }
                Text { anchors { fill: parent; leftMargin: 8 } verticalAlignment: Text.AlignVCenter; visible: !ask.text && !ask.activeFocus
                       text: "search Spotify…"; color: "#8a6a3c"; font.pixelSize: deck.small }
            }
            SongList { Layout.fillWidth: true; Layout.fillHeight: true; what: deck.tab; spot: deck.spot; small: deck.small; onDo_: (w) => deck.do_(w) }
        }
    }
}
