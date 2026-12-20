// How loud Spotify is, 25 times a second: the same reading Plasma's volume window shows. Only Spotify's sound, nothing is kept.
// In a file of its own: without Plasma's volume module the pictures move by themselves.
import QtQuick
import org.kde.plasma.private.volume as PA

Item {
    id: ear
    property bool on: false
    property var stream: null
    readonly property bool hears: on && monitor.available
    readonly property real volume: monitor.volume
    PA.VolumeMonitor { id: monitor; target: ear.on ? ear.stream : null }
    Instantiator {
        model: PA.SinkInputModel {}
        delegate: QtObject {
            required property var model
            readonly property var sound: model.PulseObject
            readonly property var told: sound && sound.properties ? sound.properties : ({})      // Spotify calls itself Chromium
            readonly property bool ours: told["application.process.binary"] === "spotify" || told["pipewire.access.portal.app_id"] === "com.spotify.Client"
            onOursChanged: if (ours) ear.stream = sound
            Component.onCompleted: if (ours) ear.stream = sound
            Component.onDestruction: if (ear.stream === sound) ear.stream = null
        }
    }
}
