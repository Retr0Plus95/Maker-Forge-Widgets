import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    property alias cfg_rows: rows.value
    property alias cfg_columns: columns.value
    property alias cfg_showCats: catsOn.checked
    property alias cfg_catCount: catCount.value
    property alias cfg_catSize: catSize.value
    property alias cfg_showLyrics: lyricsRow.checked
    property alias cfg_showRadio: radioRow.checked
    property alias cfg_showControls: controls.checked
    property alias cfg_fanMotion: fans.currentIndex
    property string cfg_layout
    property string cfg_only
    property int cfg_radioH
    property int cfg_lyricsH
    readonly property var names: ({ cpu: "CPU", cores: "Cores", gpu: "GPU", mem: "Memory", fans: "Fans", temps: "Heat", net: "Network", disk: "Drives",
                                    ai: "AI", now: "Clock", system: "System", projects: "Projects", screens: "Monitors", todo: "To-do", lan: "Home network", cats: "Cat room",
                                    radio: "Spotify", tv: "Television", tv2: "Television 2", tv3: "Television 3", tv4: "Television 4", lyrics: "Lyrics" })

    Kirigami.FormLayout {
        QQC2.ComboBox {
            Kirigami.FormData.label: "Show:"
            textRole: "text"
            valueRole: "key"
            model: [{ key: "", text: "The whole bar" }].concat(Object.keys(names).filter(k => k !== "todo" || "@MFW_TODO@" !== "").map(k => ({ key: k, text: "Only " + names[k] })))
            currentIndex: Math.max(0, model.findIndex(m => m.key === cfg_only))
            onActivated: cfg_only = currentValue
        }
        QQC2.Label { text: "Tiles are moved, resized, hidden and added on the bar itself: its wrench knob."; wrapMode: Text.Wrap }
        QQC2.SpinBox { id: columns; Kirigami.FormData.label: "Columns:"; from: 0; to: 24
                       textFromValue: (v) => v ? String(v) : "auto"; valueFromText: (t) => parseInt(t) || 0 }
        QQC2.SpinBox { id: rows; Kirigami.FormData.label: "At least this many rows:"; from: 0; to: 24
                       textFromValue: (v) => v ? String(v) : "auto"; valueFromText: (t) => parseInt(t) || 0 }
        QQC2.CheckBox { id: controls; Kirigami.FormData.label: "Controls:"; text: "Sound, brightness and buttons along the bottom" }
        QQC2.CheckBox { id: catsOn; text: "Cats on the tiles" }
        QQC2.SpinBox { id: catCount; enabled: catsOn.checked; Kirigami.FormData.label: "How many cats:"; from: 1; to: 24 }
        QQC2.SpinBox { id: catSize; enabled: catsOn.checked; Kirigami.FormData.label: "Their size:"; from: 24; to: 96; stepSize: 8 }
        QQC2.CheckBox { id: radioRow; text: "Spotify radio row" }
        QQC2.CheckBox { id: lyricsRow; enabled: radioRow.checked; text: "Two lines of lyrics on it (the song's artist, title and length go to lrclib.net)" }
        QQC2.ComboBox { id: fans; Kirigami.FormData.label: "Fans turn:"; model: ["At their real speed", "A tenth of it, easy to follow", "Not at all"] }
        QQC2.Button { text: "Back to the first layout"; icon.name: "edit-reset"; onClicked: { cfg_layout = ""; cfg_radioH = 0; cfg_lyricsH = 0 } }
    }
}
