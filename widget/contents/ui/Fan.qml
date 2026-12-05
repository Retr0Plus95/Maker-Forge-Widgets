// A fan at its real speed. The angle moves by exactly rpm × time, filmed at 24 pictures a second (an animation at the
// screen's rate would redraw the whole desktop 240 times a second); at speed the blades smear like on film.
import QtQuick

Item {
    id: fan
    property real rpm: 0
    property real scale10: 1             // 0.1: slow motion
    property bool moving: true
    property color rim: "#3a3734"
    property real angle: 0
    property real last: 0
    readonly property real shown: rpm * scale10
    readonly property real smear: Math.max(0, Math.min(1, (shown - 60) / 700))
    implicitWidth: 44; implicitHeight: 44

    Rectangle {                          // frame
        anchors.fill: parent
        radius: width / 2
        color: "#171615"
        border.color: fan.rim
        border.width: Math.max(1, width / 22)
    }
    Rectangle {                          // what fast blades look like: a lit ring
        anchors.centerIn: parent
        width: parent.width * 0.84; height: width
        radius: width / 2
        color: "#cfc7bd"
        opacity: 0.22 * fan.smear
    }
    Repeater {
        model: 3                         // the picture and two trailing ones: the smear
        Image {
            required property int index
            anchors.fill: parent
            anchors.margins: parent.width * 0.06
            source: Qt.resolvedUrl("../images/fan.svg")
            sourceSize: Qt.size(96, 96)
            visible: index === 0 || fan.smear > 0
            opacity: index === 0 ? 1 - 0.62 * fan.smear : 0.2 * fan.smear
            rotation: fan.angle - index * 17 * fan.smear
        }
    }
    Rectangle {                          // hub
        anchors.centerIn: parent
        width: parent.width * 0.26; height: width
        radius: width / 2
        color: "#2a2826"
        border.color: fan.rim
    }
    property real now: 0                 // the bar's clock, in milliseconds
    onMovingChanged: last = 0
    onNowChanged: {
        if (!moving || shown <= 0 || !visible) { last = 0; return }
        if (last)
            angle = (angle + 6 * shown * Math.min(0.5, (now - last) / 1000)) % 360
        last = now
    }
}
