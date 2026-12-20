// Is there a music video in Spotify's window? Spotify doesn't say, so its picture is looked at once a second, small.
// A video moves and has Spotify's even, dark panel around it. A cover stands still. A looping clip moves too, but it fills
// the whole panel to its edge: cut to a television's shape it is a piece of nothing, so it counts as no video.
import QtQuick

Canvas {
    id: eye
    property Item source: null                 // the window's picture
    property size full: Qt.size(0, 0)          // the window in pixels
    property bool on: false
    readonly property int part: 8              // one dot for 8 by 8 pixels
    property var before: null
    property var held: null
    property string url: ""
    signal saw(string what)                    // "video", "still" or "clip"
    width: 480; height: 270                    // room for a 4K window

    function look() {
        if (!source || full.width < 900 || full.height < 420) { saw("still"); return }
        source.grabToImage(g => { held = g; url = String(g.url); loadImage(url); if (isImageLoaded(url)) requestPaint() },
                           Qt.size(Math.round(full.width / part), Math.round(full.height / part)))
    }
    function even(c, x, y, w, h) {             // one colour, but for a few dots (a scroll bar)
        const d = c.getImageData(x, y, w, h).data, l = []
        for (let i = 0; i < d.length; i += 4) l.push((d[i] + d[i + 1] + d[i + 2]) / 3)
        const mid = l.slice().sort((a, b) => a - b)[Math.floor(l.length / 2)]
        return l.filter(v => Math.abs(v - mid) <= 6).length >= l.length * 0.8
    }
    onImageLoaded: requestPaint()
    onPaint: {
        if (!url || !isImageLoaded(url)) return
        const c = getContext("2d"), w = Math.round(full.width / part), h = Math.round(full.height / part), dot = v => Math.floor(v / part)
        c.drawImage(url, 0, 0, w, h)
        unloadImage(url); url = ""; held = null
        // the panel's edge: right of the video, and the line between its title and the video
        const framed = even(c, dot(full.width - 16), dot(172), 1, 25) && even(c, dot(full.width - 400), dot(156), 45, 1)
        const d = c.getImageData(dot(full.width - 408), dot(172), 47, 25).data, now = []
        for (let i = 0; i < d.length; i += 4) now.push((d[i] + d[i + 1] + d[i + 2]) / 3)
        const moved = before && before.length === now.length && now.reduce((s, v, i) => s + Math.abs(v - before[i]), 0) / now.length > 0.6
        if (before) saw(!framed ? "clip" : moved ? "video" : "still")
        before = now
    }
    onOnChanged: before = null
    Timer { interval: 1000; repeat: true; running: eye.on; onTriggered: eye.look() }
}
