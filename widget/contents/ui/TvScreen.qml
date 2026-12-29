// The live picture: the player's own window, mirrored as the taskbar's previews are. It stays on this PC and is not kept.
// A browser's window is shown while its title names the playing video, channel or site (or it is picture-in-picture);
// so another tab of that same site in front is shown too. Otherwise only if you
// click "show the browser anyway". A tab in the back has no picture anywhere: browsers don't draw it.
import QtQuick
import org.kde.taskmanager as TaskManager
import org.kde.pipewire as PipeWire

Item {
    id: screen
    property string entry: ""            // the player's desktop entry
    property string title: ""
    property string artist: ""           // a channel: Twitch names its page after it, not after the stream
    property string site: ""             // "twitch", "youtube": their pages are named after themselves
    property string pinned: ""           // a window you turned to: shown whatever it plays, minimised too
    property var list: []                // [{id, title, app}] the windows to turn to
    property bool anyTab: false          // you said: show the browser as it is, whichever tab is in front
    property bool live: false
    property real zoom: 1
    property real fill: 1                // how much of the edges may go to fill the tube: 1 is none
    property real cx: 0.5                // the point of the window in the middle
    property real cy: 0.5
    // Spotify's window, framed on its video: where VideoEye found it, and until it has looked, where it mostly is
    property bool corner: false
    readonly property Item picture: stream
    readonly property size pictureSize: stream.streamSize
    property rect box: Qt.rect(0, 0, 0, 0)
    readonly property rect video: box.width > 0 ? box : Qt.rect(stream.streamSize.width - 24 - 389, 166, 387, 216)
    readonly property bool framed: corner && stream.streamSize.width > 700 && stream.streamSize.height > 420
    readonly property real cornerScale: { const a = width / video.width, b = height / video.height; return Math.min(Math.max(a, b), Math.min(a, b) * fill) }
    readonly property bool browser: /firefox|librewolf|chrom|brave|vivaldi|opera|edge|zen|floorp|waterfox|falkon/i.test(entry)
    property string window_: ""
    // A window fills a screen (a game, a film): the mirror rests and the still picture stands in. A mirror is a video
    // stream through KWin and PipeWire, paid for every frame by both; with a game up it only takes from the game.
    property bool covered: false
    property bool onAir: false           // OBS streams: the graphics card is for the stream, no window is mirrored
    readonly property bool streaming: (live || pinned !== "") && !covered && !onAir
    readonly property bool showing: streaming && window_ !== "" && request.nodeId > 0
    clip: true

    function score(appId, name) {        // a minimised window counts: KWin keeps drawing one that is mirrored
        if (!entry)
            return 0
        const id = (appId || "").toLowerCase(), e = entry.toLowerCase().replace(/\.desktop$/, "")
        if (!id.includes(e) && !e.includes(id.replace(/\.desktop$/, "") || "?"))
            return 0
        if (/^(picture[- ]in[- ]picture|bild[- ]i[- ]bild)$/i.test((name || "").trim()))
            return 3
        const head = title.trim().slice(0, 40).toLowerCase()
        if (head.length > 2 && (name || "").toLowerCase().includes(head))
            return 2
        const who = artist.trim().toLowerCase()
        if (who.length > 2 && (name || "").toLowerCase().includes(who))
            return 2
        if (site.length > 2 && (name || "").toLowerCase().includes(site))
            return 2
        return browser && !anyTab ? 0 : 1
    }
    function choose() {
        let best = 0, id = "", all = [], full = false
        for (let i = 0; i < windows.count; i++) {
            const w = windows.objectAt(i)
            if (!w || !w.id_) continue
            if (w.full) full = true
            if (w.shows) all.push({ id: w.id_, title: w.name_, app: w.app_, n: i })
            if (w.points > best) { best = w.points; id = w.id_ }
        }
        if (full !== covered) covered = full
        if (all.map(o => o.id + o.title).join() !== list.map(o => o.id + o.title).join()) list = all
        if (pinned) id = all.some(o => o.id === pinned) ? pinned : ""
        if (id !== window_) window_ = id
    }
    TaskManager.TasksModel { id: tasks; groupMode: TaskManager.TasksModel.GroupDisabled }
    Instantiator {
        id: windows
        model: tasks
        delegate: QtObject {
            required property var model
            readonly property string id_: model.IsWindow && model.WinIdList && model.WinIdList.length ? String(model.WinIdList[0]) : ""
            readonly property int points: id_ ? screen.score(model.AppId, model.display) : 0
            readonly property string name_: model.display || ""
            readonly property string app_: (model.AppId || "").toLowerCase()
            readonly property bool full: model.IsFullScreen === true && model.IsMinimized !== true
            onFullChanged: later.restart()
            readonly property bool shows: /firefox|librewolf|chrom|brave|vivaldi|opera|edge|zen|floorp|waterfox|falkon|mpv|vlc|haruna|obs|dragon|celluloid|smplayer|kodi|jellyfin|freetube|stremio/i.test(model.AppId || "")
            onName_Changed: later.restart()
            onPointsChanged: later.restart()
        }
        onObjectAdded: later.restart()
        onObjectRemoved: later.restart()
    }
    Timer { id: later; interval: 150; onTriggered: screen.choose() }
    onAnyTabChanged: later.restart()
    onTitleChanged: later.restart()
    onLiveChanged: { if (!live && !pinned) window_ = ""; later.restart() }
    onPinnedChanged: choose()
    function bring(id) {
        const o = list.find(w => w.id === id)
        if (o) tasks.requestActivate(tasks.makeModelIndex(o.n))
    }

    TaskManager.ScreencastingRequest { id: request; uuid: screen.streaming ? screen.window_ : "" }
    Item {                               // what is seen of the window: all the room there is, or just the video
    anchors.centerIn: parent
    width: screen.framed ? Math.min(screen.width, screen.video.width * screen.cornerScale) : screen.width
    height: screen.framed ? Math.min(screen.height, screen.video.height * screen.cornerScale) : screen.height
    clip: true
    PipeWire.PipeWireSourceItem {
        id: stream
        nodeId: request.nodeId
        visible: screen.showing
        readonly property real ratio: streamSize.height > 0 ? streamSize.width / streamSize.height : 16 / 9
        readonly property real fitW: Math.min(Math.max(screen.width, screen.height * ratio), Math.min(screen.width, screen.height * ratio) * screen.fill)
        width: screen.framed ? streamSize.width * screen.cornerScale : fitW * screen.zoom
        height: width / ratio
        x: screen.framed ? parent.width / 2 - (screen.video.x + screen.video.width / 2) * screen.cornerScale : width <= screen.width ? (screen.width - width) / 2 : Math.max(screen.width - width, Math.min(0, screen.width / 2 - screen.cx * width))
        y: screen.framed ? parent.height / 2 - (screen.video.y + screen.video.height / 2) * screen.cornerScale : height <= screen.height ? (screen.height - height) / 2 : Math.max(screen.height - height, Math.min(0, screen.height / 2 - screen.cy * height))
    }    }
}
