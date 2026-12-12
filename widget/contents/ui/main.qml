// Maker Forge Widgets: a grid of tiles, or one tile alone as a widget of its own.
// Readings: mfw_bar.py. A new tile: a Component in Bar.qml, its key in Bar.qml's `parts`, its name in ConfigBar.qml.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property bool onDesktop: Plasmoid.formFactor === PlasmaCore.Types.Planar
    // No window, or a hidden one: the monitor under this desktop is off (a DisplayPort monitor switched off is
    // unplugged as far as Plasma knows). Nothing is seen, so nothing runs: above all the TVs' video mirrors,
    // which kept streaming onto the missing screen (2026-12-12: ~40 % of a core in plasmashell).
    readonly property bool shown: Window.window !== null && Window.visibility !== Window.Hidden
    BarData { id: readings; away: !root.shown }
    readonly property bool wantsTodo: "@MFW_TODO@" !== "" && (Plasmoid.configuration.only === "todo"
                                      || (!Plasmoid.configuration.only && /(^|,)todo:/.test(Plasmoid.configuration.layout)))
    TodoStore { id: tasks; onDesktop: root.onDesktop; expanded: root.expanded; active: root.wantsTodo }

    Plasmoid.icon: "utilities-system-monitor"
    Plasmoid.backgroundHints: onDesktop ? PlasmaCore.Types.NoBackground : PlasmaCore.Types.DefaultBackground
    toolTipMainText: "Maker Forge Widgets"
    toolTipSubText: readings.now.cpu ? "CPU " + Math.round(readings.now.cpu.util) + " % · " + readings.now.cpu.temp + "°"
                                      + (readings.now.gpu ? "   GPU " + readings.now.gpu.util + " % · " + readings.now.gpu.temp + "°" : "") : "starting"
    preferredRepresentation: onDesktop ? fullRepresentation : compactRepresentation

    compactRepresentation: MouseArea {          // in a panel: two numbers, the bar as the popup
        Layout.minimumWidth: mini.implicitWidth + 12
        onClicked: root.expanded = !root.expanded
        Text {
            id: mini
            anchors.centerIn: parent
            color: Kirigami.Theme.textColor
            font.pixelSize: Math.max(9, Math.min(parent.height * 0.36, 14))
            text: readings.now.cpu ? Math.round(readings.now.cpu.util) + "% " + Math.round(readings.now.cpu.temp || 0) + "°"
                                    + (readings.now.gpu ? "\n" + readings.now.gpu.util + "% " + readings.now.gpu.temp + "°" : "") : "…"
        }
    }

    fullRepresentation: Bar {
        sensors: readings
        todo: tasks
        config: Plasmoid.configuration
        onPopOut: (key, x, y, w, h) => {          // a tile dragged out: a widget of its own, where you let go
            readings.act(["pop", Plasmoid.containment.id, key, Math.round(x), Math.round(y), Math.round(w), Math.round(h)].join(" "))
        }
        framed: root.onDesktop
        Layout.minimumWidth: Kirigami.Units.gridUnit * 8
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * (Plasmoid.configuration.only ? 18 : 58)
        Layout.preferredHeight: Kirigami.Units.gridUnit * (Plasmoid.configuration.only ? 16 : 60)
    }
}
