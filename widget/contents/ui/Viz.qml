// Music without a video: waves, bars, a scope or a swirl that move with Spotify's sound, as the old media players had.
// The graphics card draws it (shaders/viz.frag); 25 pictures a second and only while the music plays and someone can see it.
import QtQuick

Item {
    id: viz
    property bool on: false
    property int mode: 0
    property real hue: 0
    readonly property var names: ["Waves", "Bars", "Scope", "Swirl"]
    property real t: 0
    property real level: 0
    property real beat: 0
    property real most: 0.05                   // the loudest lately: a quiet song moves as much as a loud one
    property real mean: 0
    property var bars: Array(32).fill(0)
    property var caps: Array(32).fill(0)
    readonly property real told: ear.item && ear.item.hears ? ear.item.volume : -1

    Loader { id: ear; active: viz.on; source: "Loudness.qml"; onLoaded: item.on = true }

    function quad(a, from) { const v = a.slice(from, from + 16); return Qt.matrix4x4(...v) }
    function step(dt) {
        t += dt
        const raw = told >= 0 ? told : 0.45 + 0.25 * Math.sin(t * 2.1) * Math.sin(t * 7.3)      // nothing heard: by itself
        most = Math.max(0.05, raw, most * 0.998)
        const now = raw / most
        mean += (now - mean) * 0.08
        level += (now - level) * (now > level ? 0.55 : 0.18)
        beat = Math.max(beat * 0.84, Math.min(1, Math.max(0, now - mean - 0.08) * 3.2))
        if (mode !== 1) return
        // one loudness is known, not each tone's: the low bars follow the beat, the others flutter under the loudness
        const b = bars.slice(), c = caps.slice()
        for (let i = 0; i < 32; i++) {
            const f = i / 31
            const n = 0.5 + 0.28 * Math.sin(t * (3.1 + 1.7 * f) + i * 2.4) + 0.22 * Math.sin(t * (7.7 + 5 * f) + i * i)
            const aim = Math.min(1, level * (1 - 0.5 * f) * (0.3 + 0.75 * n) + beat * 0.5 * Math.max(0, 1 - 3.4 * f))
            b[i] = aim > b[i] ? b[i] + (aim - b[i]) * 0.6 : Math.max(aim, b[i] - 0.045)
            c[i] = Math.max(b[i], c[i] - 0.011)
        }
        bars = b; caps = c
    }
    Timer { interval: 40; repeat: true; running: viz.on && viz.visible; onTriggered: viz.step(0.04) }

    ShaderEffect {
        anchors.fill: parent
        property real t: viz.t
        property real level: viz.level
        property real beat: viz.beat
        property real mode: viz.mode
        property real ratio: width / Math.max(1, height)
        property real hue: viz.hue
        property matrix4x4 barsA: viz.quad(viz.bars, 0)
        property matrix4x4 barsB: viz.quad(viz.bars, 16)
        property matrix4x4 capsA: viz.quad(viz.caps, 0)
        property matrix4x4 capsB: viz.quad(viz.caps, 16)
        fragmentShader: Qt.resolvedUrl("../shaders/viz.frag.qsb")
    }
    Text {                                     // its name, a moment after a change
        id: label
        anchors { left: parent.left; top: parent.top; margins: 10 }
        visible: naming.running
        text: viz.names[viz.mode]
        color: "white"; style: Text.Outline; styleColor: "#a0000000"
        font.pixelSize: Math.max(10, Math.min(18, viz.height * 0.06)); font.bold: true
    }
    Timer { id: naming; interval: 2500 }
    onModeChanged: naming.restart()
}
