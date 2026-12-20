// Where is the music video in Spotify's window, and is there one? Spotify doesn't say, so its picture is looked at once a
// second, small. The video (or the cover) stands at the top of the panel on the right with the panel's even colour around
// it: from a dot that is always inside it, the look goes out to all four sides until that colour begins. So any shape of
// video, any width of the panel and any size of the window is framed, and nothing has to be set by hand.
// A video moves. A cover stands still. A looping clip fills the panel to its edge, so there is no even colour beside it:
// cut to a television's shape it is a piece of nothing, and it counts as no video.
import QtQuick

Canvas {
    id: eye
    property Item source: null                 // the window's picture
    property size full: Qt.size(0, 0)          // the window in pixels
    property bool on: false
    property string song: ""                   // a new one may have another shape
    property rect box: Qt.rect(0, 0, 0, 0)     // what to show, in the window's pixels; empty: not known yet
    readonly property int part: 4              // one dot for 4 by 4 pixels
    property rect found: Qt.rect(0, 0, 0, 0)   // the same in dots, before black bars in the video itself are cut off
    property var maybe: null                   // another place, seen but not yet believed
    property int times: 0
    property var lit: null                     // [left, top, right, bottom]: where this video was ever bright
    property int looks: 0
    property var before: null
    property var held: null
    property string url: ""
    signal saw(string what)                    // "video", "still", "clip", "none", or "wait": nothing to compare with yet
    width: 960; height: 540                    // room for a 4K window
    opacity: 0                                 // it works, but it is not to be seen: a video flatter than the tube leaves room

    onOnChanged: before = null
    function anew() { maybe = null; times = 0; lit = null; looks = 0; fresh = 6; before = null }      // one song's picture against the next one's is no movement
    onSongChanged: anew()
    onFullChanged: { box = Qt.rect(0, 0, 0, 0); found = box; anew() }
    property int fresh: 6                      // looks left in which a new song may change the shape quickly

    function look() {
        if (!source || full.width < 700 || full.height < 420) { saw("none"); return }
        source.grabToImage(g => { held = g; url = String(g.url); loadImage(url); if (isImageLoaded(url)) requestPaint() },
                           Qt.size(Math.round(full.width / part), Math.round(full.height / part)))
    }
    onImageLoaded: requestPaint()
    onPaint: {
        if (!url || !isImageLoaded(url)) return
        const c = getContext("2d"), W = Math.round(full.width / part), H = Math.round(full.height / part)
        c.drawImage(url, 0, 0, W, H)
        unloadImage(url); url = ""; held = null
        const wide = Math.min(W, 190), x0 = W - wide, y0 = 20, high = H - y0 - 20
        const d = c.getImageData(x0, y0, wide, high).data
        saw(judge(d, wide, high))
    }

    // d: the window's right side, w by h dots, from dot 20 down
    function judge(d, w, h) {
        const at = (x, y, n) => d[(y * w + x) * 4 + n]
        const middle = l => l.sort((a, b) => a - b)[l.length >> 1]
        // the panel's colour: the strip between the video and the panel's right edge
        const strip = w - 4, tone = [0, 1, 2].map(n => { const l = []; for (let y = 24; y < 72; y += 2) l.push(at(strip, y, n)); return middle(l) })
        const same = (x, y) => Math.abs(at(x, y, 0) - tone[0]) <= 5 && Math.abs(at(x, y, 1) - tone[1]) <= 5 && Math.abs(at(x, y, 2) - tone[2]) <= 5
        let even = 0
        for (let y = 24; y < 72; y++) if (same(strip, y)) even++
        const sx = w - 37, sy = 31                       // always in the video, also in the narrowest panel
        if (even < 48 * 0.8 || Math.max(tone[0], tone[1], tone[2]) > 70) {      // no edge: a clip. All of it, tall as it is
            const black = x => { for (let y = 24; y < 104; y += 4) if (at(x, y, 0) + at(x, y, 1) + at(x, y, 2) > 14) return false; return true }
            let l = sx; while (l > 1 && !black(l)) l--
            const wide = w - 2 - l, top = 8
            if (l > 1) settle(l + 1, top, wide - 1, Math.min(h - top, Math.round(wide * 16 / 9)), w)
            before = null
            return "clip"
        }
        const row = (y, l, r) => { let n = 0; for (let x = l; x <= r; x++) if (!same(x, y)) n++; return n > (r - l) * 0.03 }
        const col = (x, t, b) => { let n = 0; for (let y = t; y <= b; y++) if (!same(x, y)) n++; return n > (b - t) * 0.03 }
        // out from the middle until two lines in a row are the panel's colour
        const go = (from, step, end, seen) => { let last = from, gap = 0
            for (let i = from; i !== end && gap < 2; i += step) { if (seen(i)) { last = i; gap = 0 } else gap++ } return last }
        let t = go(sy, -1, -1, y => row(y, sx - 10, w - 9)), b = go(sy, 1, h, y => row(y, sx - 10, w - 9))
        const l = go(sx, -1, -1, x => col(x, t, b)), r = go(sx, 1, w, x => col(x, t, b))
        t = go(sy, -1, -1, y => row(y, l, r)); b = go(sy, 1, h, y => row(y, l, r))
        const bw = r - l - 1, bh = b - t - 1             // a dot less on each side: the outermost is half panel
        if (bw < 50 || bh < 22 || bw / bh > 3.4 || bw / bh < 0.5 || r < w - 14) { before = null; return found.width ? "still" : "none" }
        settle(l + 1, t + 1, bw, bh, w)
        return moved(d, w)
    }
    // A dark moment in the video can look like the panel: a smaller place is believed after four looks, a bigger after two
    function settle(x, y, bw, bh, w) {
        fresh--
        const n = Qt.rect(x, y, bw, bh), near = (a, b) => Math.abs(a.x - b.x) <= 1 && Math.abs(a.y - b.y) <= 1 && Math.abs(a.width - b.width) <= 2 && Math.abs(a.height - b.height) <= 2
        if (found.width && near(n, found)) { maybe = null; times = 0 }
        else {
            times = maybe && near(n, maybe) ? times + 1 : 1; maybe = n
            const smaller = found.width && bw * bh < found.width * found.height
            if (!found.width || times >= (smaller && fresh <= 0 ? 4 : 2)) { found = n; maybe = null; times = 0; lit = null; looks = 0; before = null }
        }
        show(found, w)
    }
    function show(f, w) {
        let x = f.x, y = f.y, r = f.x + f.width, b = f.y + f.height
        if (lit && looks >= 4) {                         // black bars in the video itself: alike on both sides, all the time
            const left = lit[0] - x, right = r - 1 - lit[2], up = lit[1] - y, down = b - 1 - lit[3]
            if (Math.min(left, right) >= 2 && Math.abs(left - right) <= 2 && lit[2] - lit[0] > f.width * 0.5) { x = lit[0] + 1; r = lit[2] }
            if (Math.min(up, down) >= 2 && Math.abs(up - down) <= 2 && lit[3] - lit[1] > f.height * 0.5) { y = lit[1] + 1; b = lit[3] }
        }
        const n = Qt.rect((Math.round(full.width / part) - w + x) * part, (20 + y) * part, (r - x) * part, (b - y) * part)
        if (n !== box) box = n
    }
    function moved(d, w) {
        const f = found, now = [], lum = (x, y) => { const i = (y * w + x) * 4; return (d[i] + d[i + 1] + d[i + 2]) / 3 }
        let l = 1e9, t = 1e9, r = -1, b = -1
        for (let j = 0; j < f.height; j += 2) for (let i = 0; i < f.width; i += 2) {
            const v = lum(f.x + i, f.y + j); now.push(v)
            if (v > 26) { l = Math.min(l, f.x + i); r = Math.max(r, f.x + i); t = Math.min(t, f.y + j); b = Math.max(b, f.y + j) }
        }
        if (r >= 0) lit = lit ? [Math.min(l, lit[0]), Math.min(t, lit[1]), Math.max(r, lit[2]), Math.max(b, lit[3])] : [l, t, r, b]
        looks++
        const can = times === 0 && before && before.length === now.length, is = can && now.reduce((s, v, i) => s + Math.abs(v - before[i]), 0) / now.length > 0.6
        before = times > 0 ? null : now                  // the picture is just changing its place
        return !can ? "wait" : is ? "video" : "still"
    }
    Timer { interval: 1000; repeat: true; running: eye.on; triggeredOnStart: true; onTriggered: eye.look() }
}
