// A boxed television: the browser's playing tab, VLC, mpv … Its knobs are that player's. Spotify is a channel you turn to
// ("mtv"): the corner of its window where it shows a music video, else waves and bars that move with the sound (Viz.qml), with
// the song's name as on old music television.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

Rectangle {
    id: tv
    property var players: []
    property bool rest: false
    property var config
    property int small: 11
    property string picked: config && config[set + "Mtv"] ? "mtv" : ""      // the channel you turned to; else what plays
    signal do_(string what)
    property string avoid: ""                  // what the other television shows
    property string set: "tv"                  // whose settings: tv or tv2
    property color shell: "#c4623f"            // its plastic
    readonly property var playing: players.find(p => p.dest === picked) || players.find(p => p.dest !== avoid && !p.extra) || ({})
    property string turned: ""                 // a window you turned to, like a camera
    // Nothing on (or the printer, which you didn't turn to): the first television shows Stremio while it is open.
    // It is a player for the desktop only while a video plays; its own pages are worth seeing too.
    readonly property var stremio: set === "tv" && (!playing.dest || (playing.dest === "printer" && picked !== "printer") || (!playing.playing && sameApp(playing, "com.stremio.stremio"))) ? cams.find(c => c.app.includes("stremio")) || null : null
    readonly property string pin: turned || (stremio ? stremio.id : "")
    readonly property var m: (pin && cam && !browser(cam.app) && players.find(p => sameApp(p, cam.app))) || playing
    readonly property var cams: film.item ? film.item.list : []
    readonly property var cam: pin ? cams.find(c => c.id === pin) || null : null
    readonly property bool there: !!m.dest && (!pin || (!!cam && (sameApp(m, cam.app) && !browser(cam.app))) || (!!cam && !!m.title && cam.title.toLowerCase().includes(m.title.slice(0, 40).toLowerCase())))
    readonly property string title: there ? m.title + (m.artist ? "  ·  " + m.artist : "") : pin ? (cam ? cam.title : "that window is closed") : "Nothing on"
    readonly property bool printer: m.dest === "printer" && !pin
    readonly property bool mtv: m.dest === "mtv" && !pin
    readonly property string viewKey: set + (mtv ? "MtvView" : "View")
    readonly property int channels: players.length + cams.length
    readonly property bool canTurn: channels > 1 || players.some(p => p.extra)
    readonly property bool power: config[set + "On"]
    readonly property bool lit: power && (there || !!pin)
    readonly property bool picture: lit && !!film.item && film.item.showing
    readonly property bool resting: lit && !!film.item && film.item.covered     // a game or film fills a screen: no mirror
    readonly property color silk: "#f0e6ff"
    readonly property color silkDim: "#b7a6cf"
    property bool anyTab: false
    function browser(app) { return /firefox|librewolf|chrom|brave|vivaldi|opera|edge|zen|floorp|waterfox|falkon/i.test(app || "") }
    function sameApp(p, app) { const e = (p.entry || "").toLowerCase().replace(/\.desktop$/, ""); return e.length > 2 && !!app && (app.includes(e) || e.includes(app.replace(/\.desktop$/, ""))) }
    function tell(what) { if (there) do_(m.dest + " " + what) }
    function clock(s) { s = Math.floor(s || 0); const h = Math.floor(s / 3600)
                        return (h ? h + ":" + String(Math.floor(s / 60) % 60).padStart(2, "0") : Math.floor(s / 60)) + ":" + String(s % 60).padStart(2, "0") }
    function turn() {
        if (!power) { config[set + "On"] = true; return }      // a set that is off: the first turn switches it on
        const all = players.map(p => ["player", p.dest]).concat(cams.map(c => ["window", c.id]))
        if (!all.length) { turned = ""; return }
        const next = all[(all.findIndex(a => a[1] === (pin || m.dest)) + 1) % all.length]
        turned = next[0] === "window" ? next[1] : ""
        if (next[0] === "player") picked = next[1] === "mtv" && mtv ? "" : next[1]      // the only channel: turning leaves it
        config[set + "Mtv"] = picked === "mtv" && !turned
    }
    // The music channel frames the video itself: one turn of the wheel by accident left Spotify's panel in the picture for good
    // (2026-12-20). By hand only when you said "always Spotify's picture".
    readonly property bool byHand: lit && !waves && (!mtv || show === "picture")
    function view(z, x, y) { config[viewKey] = z <= 1 ? "" : [z.toFixed(3), x.toFixed(3), y.toFixed(3)].join(",") }
    // Spotify's videos play at the top of the panel on its window's right side: look there until you choose another place
    readonly property var eye: { const a = (config[viewKey] || "").split(",").map(Number); return a.length === 3 && a[0] >= 1 && a[0] <= 8 ? a : mtv ? [4.7, 0.886, 0.265] : [1, 0.5, 0.5] }

    // Is it a video? Spotify doesn't say. So the picture is looked at once a second, 16 by 9 dots: a cover stands still.
    readonly property string show: mtv ? config[set + "MtvShow"] || "" : ""      // "": by itself; "waves" or "picture": you said
    readonly property bool sings: mtv && lit && !!m.playing && !resting && !rest && visible
    property int motion: 0
    property bool moves: false
    readonly property bool waves: sings && (show === "waves" || (show === "" && !(picture && moves)))
    function saw(moved) { motion = Math.max(0, Math.min(8, motion + (moved ? 2 : -1))); if (motion >= 4) moves = true; else if (motion === 0) moves = false }
    onTitleChanged: motion = Math.min(motion, 3)      // the next song has to show a video of its own
    onPictureChanged: if (!picture) { motion = 0; moves = false }

    readonly property real k: Math.max(1, Math.min(1.35, height / 270))           // a big set has big knobs
    property real roof: 0                      // room of its own for the antenna; on the bar it stands in the gap above
    readonly property real ears: height > 190 ? 15 : 0
    readonly property real feet: height > 190 ? 7 : 0
    readonly property bool wide: height > 190 && width > height * 1.45 && width > 420      // its knobs beside the tube, not under it
    readonly property real side: wide ? 112 : 0
    readonly property real strip: wide ? 32 : height > 150 ? (k > 1.1 ? 80 : 66) * k : 30      // title, time and knobs
    readonly property real fill: config[set + "Whole"] ? 1 : 1.34      // an old set cuts the sides off a wide picture
    color: "transparent"

    Repeater {                                 // rabbit ears
        model: tv.ears > 0 ? [-58, 58] : []
        Rectangle {
            required property real modelData
            x: tv.width / 2 - 1.5; y: tv.roof - 26
            width: 3; height: 28
            radius: 1.5
            color: "#c9c2d6"
            transformOrigin: Item.Bottom
            rotation: modelData
            antialiasing: true
            Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: -3; width: 7; height: 7; radius: 3.5
                        color: tv.lit && tv.m.playing ? "#4dff9a" : "#ffcf7a" }
        }
    }
    Repeater {                                 // feet
        model: tv.feet > 0 ? [0.18, 0.82] : []
        Rectangle { required property real modelData; x: tv.width * modelData - 9; y: tv.height - tv.feet - 2; width: 18; height: tv.feet + 2; radius: 3; color: Qt.darker(tv.shell, 2.2) }
    }
    Rectangle {                                // the set
        id: box
        anchors { fill: parent; topMargin: tv.roof; bottomMargin: tv.feet }
        radius: 16
        border.color: Qt.darker(tv.shell, 1.7)
        border.width: 2
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(tv.shell, 1.25) }
            GradientStop { position: 0.1; color: tv.shell }
            GradientStop { position: 1; color: Qt.darker(tv.shell, 1.5) }
        }
    }

    component Knob: Rectangle {
        id: knob
        property string icon: ""
        property string tip: ""
        property bool usable: tv.there
        property bool lamp: false
        property real side: 26
        signal clicked()
        implicitWidth: side * tv.k; implicitHeight: side * tv.k
        radius: width / 2
        opacity: usable ? 1 : 0.4
        border.color: lamp ? "#ff9f1c" : "#5a3e14"
        border.width: lamp ? 2 : 1
        gradient: Gradient {
            GradientStop { position: 0; color: knobMouse.containsMouse ? "#ffedc4" : "#f2d08a" }
            GradientStop { position: 1; color: "#8a6426" }
        }
        Kirigami.Icon { anchors.centerIn: parent; width: parent.width * 0.52; height: width; source: knob.icon; isMask: true; color: "#2a160a" }
        MouseArea { id: knobMouse; anchors.fill: parent; hoverEnabled: true; enabled: knob.usable
                    cursorShape: Qt.PointingHandCursor; onClicked: knob.clicked() }
        PlasmaComponents.ToolTip.text: tip
        PlasmaComponents.ToolTip.visible: tip !== "" && knobMouse.containsMouse
    }

    Rectangle {                                // the bezel
        id: bezel
        x: 9
        y: tv.roof + 9
        width: parent.width - 18 - tv.side
        height: { const room = Math.max(40, tv.height - tv.roof - tv.feet - tv.strip - 13); return tv.wide || room < width * 0.86 ? room : Math.round(width * 0.86) }
        radius: 16
        color: "#120a1c"
        border.color: "#f3e6c8"
        border.width: 2

        Rectangle {                            // the tube
            id: tube
            anchors.fill: parent
            anchors.margins: 6
            radius: 10
            color: tv.lit ? "#0c1512" : "#0b0d0c"
            clip: true
            Canvas {                           // the 16 by 9 dots, behind the picture
                id: dots
                width: 16; height: 9
                property var before: null
                property var held: null
                property string url: ""
                function look() {
                    film.grabToImage(g => { held = g; url = String(g.url); loadImage(url); if (isImageLoaded(url)) requestPaint() }, Qt.size(16, 9))
                }
                onImageLoaded: requestPaint()
                onPaint: {
                    if (!url || !isImageLoaded(url)) return
                    const c = getContext("2d")
                    c.drawImage(url, 0, 0, 16, 9)
                    const d = c.getImageData(0, 0, 16, 9).data, now = []
                    for (let i = 0; i < d.length; i += 4) now.push((d[i] + d[i + 1] + d[i + 2]) / 3)
                    if (before) tv.saw(now.reduce((s, v, i) => s + Math.abs(v - before[i]), 0) / now.length > 0.6)
                    before = now
                    unloadImage(url); url = ""; held = null
                }
                Timer { interval: 1000; repeat: true; running: tv.sings && tv.picture && tv.show === ""; onTriggered: dots.look(); onRunningChanged: dots.before = null }
            }
            Image {                            // no live picture: the player's still one
                anchors.fill: parent
                visible: tv.lit && !tv.picture
                asynchronous: !tv.printer     // a new frame replaces the old one without a dark moment
                fillMode: Image.PreserveAspectCrop
                source: tv.lit && !tv.picture && (!tv.pin || tv.resting) ? tv.m.art || "" : ""
                sourceSize: Qt.size(480, 270)
                cache: false
            }
            Loader {                           // the live one; without Plasma's modules the still one stays
                id: film
                anchors.fill: parent
                active: tv.power && !tv.rest && tv.visible
                source: "TvScreen.qml"
                onLoaded: {
                    item.entry = Qt.binding(() => tv.m.entry || "")
                    item.title = Qt.binding(() => tv.m.title || "")
                    item.artist = Qt.binding(() => tv.m.artist || "")
                    item.site = Qt.binding(() => tv.m.site || "")
                    item.anyTab = Qt.binding(() => tv.anyTab)
                    item.live = Qt.binding(() => tv.lit && !tv.printer && !!tv.m.playing)
                    item.pinned = Qt.binding(() => tv.pin)
                    item.fill = Qt.binding(() => tv.fill)
                    item.corner = Qt.binding(() => tv.mtv && !(tv.byHand && tv.config[tv.viewKey]))
                    item.zoom = Qt.binding(() => tv.eye[0])
                    item.cx = Qt.binding(() => tv.eye[1])
                    item.cy = Qt.binding(() => tv.eye[2])
                }
            }
            Loader {                           // no video: the sound itself
                id: vizzy
                anchors.fill: parent
                active: tv.waves
                source: "Viz.qml"
                onLoaded: {
                    item.mode = Qt.binding(() => tv.config[tv.set + "Viz"] || 0)
                    item.hue = Qt.binding(() => ((tv.m.station || 88) - 88) / 20)
                    item.on = true
                }
            }
            Row {                              // a test card, and somebody watching it
                anchors.fill: parent
                visible: tv.power && !tv.lit
                opacity: 0.75
                Repeater { model: ["#d8d8d8", "#d8c84a", "#4ac8d8", "#4ab85a", "#c84ab8", "#c8483a", "#3a58c8"]
                           Rectangle { required property string modelData; width: tube.width / 7; height: tube.height; color: modelData } }
            }
            Image {
                visible: tv.power && !tv.lit
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                height: parent.height * 0.5; width: height
                source: Qt.resolvedUrl("../images/critters/" + (tv.set === "tv" ? "ember" : "gem") + "-0.svg")
                sourceSize: Qt.size(32, 32)
                smooth: false
            }
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: tv.there ? 0 : -parent.height * 0.2
                style: Text.Outline
                styleColor: "black"
                width: parent.width - 16
                visible: !tv.waves && (!tv.lit || (!tv.picture && ((tv.pin && !tv.resting) || !tv.m.art)))
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: !tv.power ? "" : tv.printer && tv.m.progress ? "TUNING…" : tv.resting ? "RESTING" : "NO SIGNAL"
                color: "#8fe0b0"
                font.family: "monospace"
                font.bold: true
                font.pixelSize: Math.max(10, parent.height * 0.12)
            }
            Image {                            // scan lines: one tiled picture
                anchors.fill: parent
                visible: tv.lit
                opacity: 0.16
                fillMode: Image.Tile
                source: Qt.resolvedUrl("../images/scan.svg")
                sourceSize: Qt.size(3, 3)
                smooth: false
            }
            Column {                           // whose song: at its start and its end, and while the mouse is here
                id: credits
                visible: tv.mtv && tv.lit && (tubeHover.hovered || !tv.m.playing || tv.m.pos < 14 || (tv.m.length > 0 && tv.m.length - tv.m.pos < 12))
                anchors { left: parent.left; bottom: parent.bottom; leftMargin: parent.width * 0.05; bottomMargin: parent.height * 0.09 }
                width: parent.width * 0.72
                readonly property real size: Math.max(9, Math.min(20, tube.height * 0.062))
                component Credit: Text { width: credits.width; textFormat: Text.PlainText; elide: Text.ElideRight; color: "white"; style: Text.Outline; styleColor: "#c0000000"
                                         font.pixelSize: credits.size; font.bold: true }
                Credit { text: tv.mtv ? tv.m.artist : "" }
                Credit { text: tv.mtv ? "“" + tv.m.title + "”" : "" }
                Credit { text: tv.mtv ? tv.m.album : ""; visible: text !== ""; font.bold: false; font.italic: true }
            }
            Rectangle {                        // the channel's mark; a click on it chooses what the channel shows
                z: 3
                visible: tv.mtv && tv.lit && parent.height > 110
                anchors { right: parent.right; top: parent.top; margins: parent.height * 0.06 }
                width: mark.implicitWidth + 10; height: mark.implicitHeight + 4; radius: 4; rotation: -5
                color: "#ffd21f"; opacity: 0.85; antialiasing: true
                Text { id: mark; anchors.centerIn: parent; text: "FORGE <b>TV</b>"; color: "#3a1250"; font.pixelSize: Math.max(9, tube.height * 0.05); font.letterSpacing: 1 }
                MouseArea { id: markMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: tv.config[tv.set + "MtvShow"] = { "": "waves", waves: "picture", picture: "" }[tv.show] }
                PlasmaComponents.ToolTip.visible: markMouse.containsMouse
                PlasmaComponents.ToolTip.text: tv.show === "waves" ? "Always waves. Click: always Spotify's picture" : tv.show === "picture" ? "Always Spotify's picture: wheel and drag frame it, double click resets. Click here: by itself"
                                               : "The video when there is one, else waves. Click: always waves"
            }
            HoverHandler { id: tubeHover }
            Rectangle {                        // glass
                anchors.fill: parent
                radius: 10
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.13) }
                    GradientStop { position: 0.32; color: Qt.rgba(1, 1, 1, 0.02) }
                    GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.18) }
                }
                border.color: "#050505"
                border.width: 3
            }
            MouseArea {                        // wheel: closer; drag: move about; double click: all of it
                anchors.fill: parent
                property real px: 0
                property real py: 0
                property var from: [1, 0.5, 0.5]
                enabled: tv.lit
                cursorShape: tv.waves ? Qt.PointingHandCursor : tv.byHand && tv.eye[0] > 1 ? Qt.SizeAllCursor : Qt.ArrowCursor
                onClicked: if (tv.waves) tv.config[tv.set + "Viz"] = ((tv.config[tv.set + "Viz"] || 0) + 1) % 4      // the next one
                onWheel: (w) => { if (!tv.byHand) return
                                  const z = Math.max(1, Math.min(8, tv.eye[0] * (w.angleDelta.y > 0 ? 1.15 : 1 / 1.15)))
                                  const f = tv.eye[0] <= 1 ? [w.x / width, w.y / height] : [tv.eye[1], tv.eye[2]]
                                  tv.view(z, f[0], f[1]) }
                onPressed: (e) => { px = e.x; py = e.y; from = tv.eye }
                onPositionChanged: (e) => { if (pressed && from[0] > 1 && tv.byHand)
                    tv.view(from[0], Math.max(0, Math.min(1, from[1] - (e.x - px) / width / from[0])), Math.max(0, Math.min(1, from[2] - (e.y - py) / height / from[0]))) }
                onDoubleClicked: if (tv.byHand) tv.view(1, 0.5, 0.5)
            }
            Text {                             // why the picture stands still
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 6 }
                visible: tv.lit && !tv.pin && !tv.picture && !tv.resting && !!tv.m.playing && !!film.item && film.item.browser && parent.height > 70
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: "The tab is in the back, where browsers draw nothing. Give it a window of its own, or click here to show the browser anyway"
                MouseArea { anchors.fill: parent; z: 5; cursorShape: Qt.PointingHandCursor; onClicked: tv.anyTab = true }
                color: "#d8f5e4"
                style: Text.Outline
                styleColor: "black"
                font.pixelSize: tv.small - 1
            }
        }
    }

    RowLayout {                                // below a wide tube: one line
        visible: tv.wide
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 14; bottomMargin: tv.feet + 4 }
        width: bezel.width - 8
        height: tv.strip - 6
        spacing: 8
        Text {
            Layout.preferredWidth: Math.min(implicitWidth, bezel.width * 0.5)
            textFormat: Text.PlainText
            text: (tv.turned ? "CAM " : "") + tv.title
            color: "#fff6e6"; font.bold: true; font.pixelSize: tv.small * Math.min(1.2, tv.k); elide: Text.ElideRight
            HoverHandler { id: wideHover }
            PlasmaComponents.ToolTip.text: tv.title
            PlasmaComponents.ToolTip.visible: wideHover.hovered && tv.lit
        }
        SeekLine { Layout.fillWidth: true; opacity: tv.there && (!tv.printer || !!tv.m.progress) ? 1 : 0 }
    }
    ColumnLayout {                             // beside a wide tube: its knobs and the speaker
        visible: tv.wide
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom; rightMargin: 12; topMargin: tv.roof + 12; bottomMargin: tv.feet + 10 }
        width: tv.side - 14
        spacing: 6
        Dials { Layout.alignment: Qt.AlignHCenter; tall: true }
        Speaker { Layout.fillWidth: true; Layout.fillHeight: true }
        Grid {
            Layout.alignment: Qt.AlignHCenter
            columns: 3; spacing: 5
            horizontalItemAlignment: Grid.AlignHCenter; verticalItemAlignment: Grid.AlignVCenter
            Knob { side: 21; usable: !!tv.m.seek; icon: "media-seek-backward"; tip: "10 seconds back"; onClicked: tv.tell("back") }
            Knob { side: 25; icon: tv.m.playing ? "media-playback-pause" : "media-playback-start"; lamp: !!tv.m.playing; tip: tv.m.playing ? "Pause" : "Play"; onClicked: tv.tell("play") }
            Knob { side: 21; usable: !!tv.m.seek; icon: "media-seek-forward"; tip: "10 seconds on"; onClicked: tv.tell("forward") }
            Knob { side: 21; usable: !!tv.m.previous; icon: "media-skip-backward"; tip: "Previous"; onClicked: tv.tell("previous") }
            Knob { side: 21; usable: !!tv.m.next; icon: "media-skip-forward"; tip: "Next"; onClicked: tv.tell("next") }
            Wide { side: 21 }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 10
            Power { side: 25 }
            Front { side: 25 }
        }
    }
    RowLayout {                                // under a narrow tube, where there is room: the same dials
        visible: !tv.wide && height > 46
        anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14 }
        y: bezel.y + bezel.height + 4
        height: tv.height - tv.feet - tv.strip - y - 2
        spacing: 10
        Dials { Layout.alignment: Qt.AlignVCenter }
        Speaker { Layout.fillWidth: true; Layout.fillHeight: true; Layout.topMargin: 6; Layout.bottomMargin: 8 }
        Wide { side: 20; Layout.alignment: Qt.AlignVCenter }
    }
    component SeekLine: RowLayout {            // where in it (click to seek)
            spacing: 5
            Text { visible: !tv.printer; text: tv.clock(tv.m.pos); color: "#fbe3c8"; font.pixelSize: (tv.small - 1) * Math.min(1.25, tv.k) }
            Item {
                Layout.fillWidth: true
                implicitHeight: 12
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2; color: Qt.darker(tv.shell, 2)
                            Rectangle { height: 4; radius: 2; color: "#ff9f1c"; width: parent.width * (tv.m.progress ? tv.m.progress / 100 : tv.m.length ? Math.min(1, tv.m.pos / tv.m.length) : 0) } }
                MouseArea { anchors.fill: parent; enabled: !!tv.m.seek && tv.m.length > 0; cursorShape: Qt.PointingHandCursor
                            onClicked: (e) => tv.tell("seek " + Math.max(0, Math.min(100, Math.round(100 * e.x / width)))) }
            }
            Text { text: tv.printer ? "" : tv.m.length ? tv.clock(tv.m.length) : "live"; color: "#fbe3c8"; font.pixelSize: (tv.small - 1) * Math.min(1.25, tv.k) }
        }
    component Dials: Grid {                    // channel and volume
        property bool tall: false
        columns: tall ? 1 : 2
        spacing: tall ? 6 : 10
        Rotary { side: tall ? Math.max(30, Math.min(64, tv.height * 0.15)) : 34; steps: true; label: "CHANNEL"; ink: "#fbe3c8"; usable: tv.canTurn
                 readonly property var ids: tv.players.map(p => p.dest).concat(tv.cams.map(c => c.id))
                 value: ids.length > 1 ? Math.max(0, ids.indexOf(tv.pin || tv.m.dest)) / (ids.length - 1) : 0
                 tip: "Next channel: " + tv.players.length + " players, " + tv.cams.length + " windows"; onTurned: tv.turn(); onClicked: tv.turn() }
        Rotary { side: tall ? Math.max(30, Math.min(64, tv.height * 0.15)) : 34; label: "VOLUME"; ink: "#fbe3c8"; usable: tv.there && !tv.printer && typeof tv.m.volume === "number"
                 value: (tv.m.volume || 0) / 100; tip: usable ? "Its volume " + Math.round(100 * shown) + "%" : "This one has no volume of its own"; onChosen: (v) => tv.tell("volume " + Math.round(100 * v)) }
    }
    component Speaker: Item {                  // cloth behind slats
        id: cloth
        clip: true
        Column { anchors.centerIn: parent; width: parent.width; spacing: 4
                 Repeater { model: Math.max(0, Math.floor(cloth.height / 6)); Rectangle { width: cloth.width; height: 2; radius: 1; color: Qt.darker(tv.shell, 2); opacity: 0.7 } } }
    }
    component Wide: Knob { usable: true; icon: "zoom-fit-best"; lamp: !tv.config[tv.set + "Whole"]; tip: lamp ? "The picture fills the tube (edges may be cut)" : "The whole picture"
                           onClicked: tv.config[tv.set + "Whole"] = !tv.config[tv.set + "Whole"] }
    component Power: Knob { usable: true; icon: "system-shutdown"; lamp: tv.power; tip: tv.power ? "Switch the television off" : "Switch it on"
                            onClicked: tv.config[tv.set + "On"] = !tv.config[tv.set + "On"] }
    component Front: Knob { icon: "window"; usable: tv.there || !!tv.cam; tip: tv.printer && !tv.pin ? "Open the Print page" : "Bring its window to the front"
                            onClicked: tv.pin && film.item ? film.item.bring(tv.pin) : tv.tell("raise") }
    ColumnLayout {                             // the strip below the tube
        visible: !tv.wide
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: tv.feet + 6 }
        height: tv.strip - 6
        spacing: 1
        Text {
            Layout.fillWidth: true
            visible: tv.strip > 40
            textFormat: Text.PlainText
            text: (tv.turned ? "CAM " : "") + tv.title
            color: "#fff6e6"
            font.bold: true
            font.pixelSize: tv.small * Math.min(1.2, tv.k)
            elide: Text.ElideRight
            HoverHandler { id: titleHover }
            PlasmaComponents.ToolTip.text: tv.title
            PlasmaComponents.ToolTip.visible: titleHover.hovered && tv.lit
        }
        SeekLine { Layout.fillWidth: true; visible: tv.strip > 40 && tv.there && (!tv.printer || !!tv.m.progress) }
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Knob { side: 22; visible: !!tv.m.previous; icon: "media-skip-backward"; tip: "Previous"; onClicked: tv.tell("previous") }
            Knob { side: 22; visible: !tv.printer; usable: !!tv.m.seek; icon: "media-seek-backward"; tip: "10 seconds back"; onClicked: tv.tell("back") }
            Knob { side: 28; visible: !tv.printer; icon: tv.m.playing ? "media-playback-pause" : "media-playback-start"; lamp: !!tv.m.playing
                   tip: tv.m.playing ? "Pause" : "Play"; onClicked: tv.tell("play") }
            Knob { side: 22; visible: !tv.printer; usable: !!tv.m.seek; icon: "media-seek-forward"; tip: "10 seconds on"; onClicked: tv.tell("forward") }
            Knob { side: 22; visible: !!tv.m.next; icon: "media-skip-forward"; tip: "Next"; onClicked: tv.tell("next") }
            Column { Layout.fillWidth: true; Layout.alignment: Qt.AlignVCenter; spacing: 3      // the speaker's slats
                     Repeater { model: 4; Rectangle { width: parent.width; height: 2; radius: 1; color: Qt.darker(tv.shell, 2); opacity: 0.7 } } }
            Knob { side: 22; usable: tv.canTurn; icon: "go-next"; tip: "Next channel: " + tv.players.length + " players, " + tv.cams.length + " windows"; onClicked: tv.turn() }
            Power { side: 22 }
            Front { side: 22 }
        }
    }
}
