// A bakelite rotary knob with a gold cap. Wheel or drag turns it; as a switch (steps) it clicks on one place at a time.
import QtQuick
import org.kde.plasma.components as PlasmaComponents

Item {
    id: rot
    property real value: 0                // 0..1
    property bool steps: false
    property string label: ""
    property string tip: ""
    property bool lit: false
    property bool usable: true
    property real side: 40
    property color ink: "#d4a54a"
    signal chosen(real v)
    signal turned(int dir)
    signal clicked()
    property real drag: -1                // what your hand says, until the player says it too
    readonly property real shown: drag >= 0 ? drag : Math.max(0, Math.min(1, value))
    implicitWidth: side + 8
    implicitHeight: side + 4 + (label ? 11 : 0)
    opacity: usable ? 1 : 0.45
    Repeater {                            // the scale around it
        model: 11
        Item {
            required property int index
            x: rot.width / 2; y: rot.side / 2 + 2
            rotation: -135 + 27 * index
            Rectangle { x: -0.75; y: -rot.side / 2 - 2; width: 1.5; height: 3; antialiasing: true
                        color: !rot.steps && index / 10 <= rot.shown + 0.01 && rot.usable ? "#ff9f1c" : rot.ink; opacity: 0.85 }
        }
    }
    Rectangle {
        id: cap
        anchors.horizontalCenter: parent.horizontalCenter
        y: 5
        width: rot.side - 6; height: width
        radius: width / 2
        border.color: rot.lit ? "#ff9f1c" : "#0a0604"
        border.width: rot.lit ? 2 : 1
        rotation: -135 + 270 * rot.shown
        gradient: Gradient {
            GradientStop { position: 0; color: mouse.containsMouse ? "#5a4634" : "#453628" }
            GradientStop { position: 1; color: "#140d08" }
        }
        Rectangle {                       // the gold cap
            anchors.centerIn: parent
            width: parent.width * 0.56; height: width; radius: width / 2
            border.color: "#5a3e14"
            gradient: Gradient { GradientStop { position: 0; color: "#f2d08a" } GradientStop { position: 1; color: "#8a6426" } }
        }
        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 2; width: 3; height: parent.height * 0.3; radius: 1.5; color: "#fff3d6"; antialiasing: true }
    }
    Text {
        visible: rot.label !== ""
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        text: rot.label
        color: rot.ink
        font.pixelSize: 8
        font.bold: true
        font.letterSpacing: 1
    }
    function step(d) {
        if (steps) turned(d)
        else { drag = Math.max(0, Math.min(1, shown + 0.05 * d)); send.restart() }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: rot.usable
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        property real y0: 0
        property real v0: 0
        property bool moved: false
        onPressed: (e) => { y0 = e.y; v0 = rot.shown; moved = false }
        onPositionChanged: (e) => {
            if (!pressed || (!moved && Math.abs(e.y - y0) < 4)) return
            moved = true
            if (rot.steps) { if (Math.abs(e.y - y0) > 24) { rot.turned(e.y < y0 ? 1 : -1); y0 = e.y } }
            else rot.drag = Math.max(0, Math.min(1, v0 + (y0 - e.y) / 120))
        }
        onReleased: { if (!moved) rot.clicked(); else if (!rot.steps) send.restart() }
        onWheel: (w) => rot.step(w.angleDelta.y > 0 ? 1 : -1)
    }
    Timer { id: send; interval: 200; onTriggered: { rot.chosen(rot.drag); done.restart() } }
    Timer { id: done; interval: 2500; onTriggered: rot.drag = -1 }
    PlasmaComponents.ToolTip.text: tip
    PlasmaComponents.ToolTip.visible: tip !== "" && mouse.containsMouse
}
