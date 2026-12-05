// The to-do card: header, XP, goal and week, tasks, yard, add line. What doesn't fit the height is left out.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

Item {
    id: view
    required property TodoStore store
    property bool framed: true       // false: inside the bar, which draws the frame
    readonly property real gu: Kirigami.Units.gridUnit
    readonly property bool mid: height >= gu * 17     // room for the XP line
    readonly property bool roomy: height >= gu * 24   // …the goal, the week and the yard

    // ---------------------------------------------------------------- small parts
    component Pill: Rectangle {
        id: pill
        property alias label: pillText.text
        property color tint: view.store.accent
        property string tip: ""
        implicitWidth: pillText.implicitWidth + 14
        implicitHeight: pillText.implicitHeight + 6
        radius: height / 2
        color: Qt.rgba(tint.r, tint.g, tint.b, 0.18)
        border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.5)
        Text {
            id: pillText
            anchors.centerIn: parent
            color: pill.tint
            font.bold: true
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize + 1
        }
        HoverHandler { id: pillHover }
        PlasmaComponents.ToolTip.text: tip
        PlasmaComponents.ToolTip.visible: tip !== "" && pillHover.hovered
    }

    component IconButton: Rectangle {
        id: ib
        property alias glyph: ibText.text
        property string tip: ""
        property color tint: view.store.dim
        signal clicked()
        implicitWidth: 24; implicitHeight: 24
        radius: 6
        color: ibMouse.containsMouse ? view.store.line : "transparent"
        Text { id: ibText; anchors.centerIn: parent; color: ib.tint; font.pixelSize: 13 }
        MouseArea {
            id: ibMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }
        PlasmaComponents.ToolTip.text: tip
        PlasmaComponents.ToolTip.visible: tip !== "" && ibMouse.containsMouse
    }

    // one cat in the yard: walks, sits, naps (late at night), hops when you tick a task; click to pet
    component YardCat: Item {
        id: cat
        required property var modelData
        required property int index
        property real yardWidth: 200
        property int frame: 0
        property int dir: index % 2 ? -1 : 1
        property string mode: "sit"
        property int stay: 8 + index * 6
        property int tick: 0
        property real lift: 0
        width: 34; height: 34
        x: 12 + index * 46
        y: -lift
        Image {
            anchors.fill: parent
            source: Qt.resolvedUrl("../images/critters/" + cat.modelData.kind + "-" + cat.frame + ".svg")
            sourceSize: Qt.size(17, 17)            // drawn small, shown big: chunky pixels like in the console
            smooth: false
            mirror: cat.dir < 0
        }
        function pick() {
            const r = Math.random()
            if (view.store.hour >= 23 || view.store.hour < 6) { mode = "sleep"; stay = 60 }
            else if (r < 0.5) { mode = "walk"; stay = 15 + Math.random() * 45; if (Math.random() < 0.4) dir = -dir }
            else if (r < 0.85) { mode = "sit"; stay = 12 + Math.random() * 30 }
            else { mode = "sleep"; stay = 40 + Math.random() * 60 }
        }
        function happy() { mode = "happy"; stay = 10; hopAnim.restart() }
        Connections { target: view.store; function onCheer() { cat.happy() } }
        SequentialAnimation {
            id: hopAnim
            NumberAnimation { target: cat; property: "lift"; to: 14; duration: 170; easing.type: Easing.OutQuad }
            NumberAnimation { target: cat; property: "lift"; to: 0; duration: 230; easing.type: Easing.InQuad }
        }
        Timer {
            interval: 160; repeat: true
            running: cat.visible && (view.store.onDesktop || view.store.expanded)
            onTriggered: {
                cat.tick += 1
                cat.stay -= 1
                if (cat.stay <= 0) cat.pick()
                if (cat.mode === "walk") {
                    cat.frame = cat.tick % 2 ? 4 : 5
                    cat.x += cat.dir * 1.8
                    if (cat.x < 0 || cat.x > cat.yardWidth - cat.width) {
                        cat.dir = -cat.dir
                        cat.x = Math.max(0, Math.min(cat.yardWidth - cat.width, cat.x))
                    }
                } else if (cat.mode === "sleep") {
                    cat.frame = cat.tick % 40 === 0 ? 13 : 6
                } else if (cat.mode === "happy") {
                    cat.frame = 14
                } else {
                    const r = Math.random()
                    cat.frame = r < 0.04 ? 1 : r < 0.07 ? 7 : r < 0.1 ? 8 : r < 0.13 ? 9 : r < 0.16 ? 10 : 0
                }
            }
        }
        MouseArea {
            id: catMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cat.happy()
        }
        PlasmaComponents.ToolTip.text: cat.modelData.name
        PlasmaComponents.ToolTip.visible: catMouse.containsMouse
    }

    component TaskRow: Rectangle {
        id: row
        required property var modelData
        readonly property bool isDone: modelData.done
        readonly property bool isStar: modelData.star && !modelData.done
        width: ListView.view ? ListView.view.width : parent.width
        implicitHeight: line.implicitHeight + 12
        radius: 8
        color: hover.hovered ? view.store.line : (isStar ? Qt.rgba(0.94, 0.78, 0.45, 0.10) : view.store.card)
        Behavior on color { ColorAnimation { duration: 120 } }
        HoverHandler { id: hover }

        Rectangle {                   // starred: a gold edge
            visible: row.isStar
            width: 3; radius: 2
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 5 }
            color: view.store.gold
        }
        RowLayout {
            id: line
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
                      leftMargin: 12; rightMargin: 6 }
            spacing: 8
            Rectangle {               // a round check
                id: check
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 1
                implicitWidth: 20; implicitHeight: 20
                radius: 10
                color: row.isDone ? view.store.green : (checkMouse.containsMouse ? Qt.rgba(0.85, 0.47, 0.34, 0.25)
                                                                            : "transparent")
                border.width: 2
                border.color: row.isDone ? view.store.green : (row.isStar ? view.store.gold : view.store.accent)
                Text {
                    anchors.centerIn: parent
                    visible: row.isDone || checkMouse.containsMouse
                    text: "✓"
                    color: row.isDone ? view.store.bg : view.store.accent
                    font.bold: true
                    font.pixelSize: 12
                }
                MouseArea {
                    id: checkMouse
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!row.isDone)
                            burst.start()
                        view.store.run("toggle " + view.store.quote(row.modelData.id))
                    }
                }
                Text {                // "+10" rises from the check when you tick it
                    id: plus
                    x: check.width + 2
                    y: 0
                    opacity: 0
                    text: "+" + (row.modelData.star ? 20 : 10) + " XP"
                    color: view.store.gold
                    font.bold: true
                    font.pixelSize: 11
                    ParallelAnimation {
                        id: burst
                        NumberAnimation { target: plus; property: "y"; from: 0; to: -18; duration: 900
                                          easing.type: Easing.OutCubic }
                        SequentialAnimation {
                            NumberAnimation { target: plus; property: "opacity"; to: 1; duration: 120 }
                            PauseAnimation { duration: 450 }
                            NumberAnimation { target: plus; property: "opacity"; to: 0; duration: 330 }
                        }
                    }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Text {
                    visible: view.store.editing !== row.modelData.id
                    Layout.fillWidth: true
                    text: row.modelData.text
                    color: row.isDone ? view.store.dim : view.store.fg
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    font.strikeout: row.isDone
                    font.pixelSize: Kirigami.Theme.defaultFont.pixelSize
                    MouseArea {
                        anchors.fill: parent
                        onDoubleClicked: if (!row.isDone) view.store.editing = row.modelData.id
                    }
                }
                PlasmaComponents.TextField {
                    visible: view.store.editing === row.modelData.id
                    Layout.fillWidth: true
                    text: row.modelData.text
                    onVisibleChanged: if (visible) { forceActiveFocus(); selectAll() }
                    onAccepted: {
                        if (text.trim() && text.trim() !== row.modelData.text)
                            view.store.run("edit " + view.store.quote(row.modelData.id) + " " + view.store.quote(text.trim()))
                        view.store.editing = ""
                    }
                    Keys.onEscapePressed: view.store.editing = ""
                }
                Text {
                    text: "📁 " + row.modelData.project
                          + (row.modelData.repeat ? "   ↻ " + row.modelData.repeat : "")
                          + (row.modelData.done_at ? "   ✓ " + row.modelData.done_at : "")
                          + (row.modelData.pts ? "   +" + row.modelData.pts + " XP" : "")
                    color: view.store.dim
                    opacity: 0.8
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }
            IconButton {
                Layout.alignment: Qt.AlignTop
                visible: !row.isDone && (row.modelData.star || hover.hovered)
                glyph: row.modelData.star ? "★" : "☆"
                tint: row.modelData.star ? view.store.gold : view.store.dim
                tip: row.modelData.star ? "Unstar" : "Star: important, keeps it on top, double XP"
                onClicked: view.store.run("star " + view.store.quote(row.modelData.id))
            }
            IconButton {
                Layout.alignment: Qt.AlignTop
                visible: hover.hovered && row.modelData.repeat !== ""
                glyph: "↻"
                tip: "Stop repeating (today's stays)"
                onClicked: view.store.run("unrepeat " + view.store.quote(row.modelData.id))
            }
            IconButton {
                Layout.alignment: Qt.AlignTop
                visible: hover.hovered
                glyph: "✕"
                tip: "Remove"
                onClicked: view.store.run("remove " + view.store.quote(row.modelData.id))
            }
        }
    }
    Rectangle {
        visible: view.framed
        anchors.fill: parent
        radius: view.store.onDesktop ? 16 : 0
        color: Qt.rgba(0.12, 0.118, 0.114, view.store.onDesktop ? 0.94 : 1)
        border.width: view.store.onDesktop ? 1 : 0
        border.color: view.store.line
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: view.framed ? 14 : 8
        spacing: view.roomy ? 10 : 6

        // header: day, streak, shields, level
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            ColumnLayout {
                spacing: 0
                Layout.fillWidth: true
                Text { text: "Today"; color: view.store.fg; font.bold: true; font.pixelSize: view.roomy ? 20 : 15 }
                Text { text: view.store.weekday + " · " + view.store.dayLabel; color: view.store.dim
                       font.pixelSize: Kirigami.Theme.smallFont.pixelSize + 1 }
            }
            Pill {
                visible: view.store.streak > 0 || view.store.atRisk
                label: "🔥 " + view.store.streak
                tint: view.store.atRisk ? view.store.red : view.store.accent
                tip: view.store.atRisk ? "Your " + view.store.streak + "-day streak ends tonight: finish one task to keep it"
                                 : view.store.streak + " day(s) in a row · best " + (view.store.fun.best || 0)
                opacity: view.store.atRisk && !view.store.blinkOn ? 0.55 : 1
            }
            Pill {
                visible: (view.store.fun.shields || 0) > 0
                label: "🛡 " + view.store.fun.shields
                tint: "#6ea0d2"
                tip: "Shields: each covers one missed day so the streak lives on. One every 7 streak days (at most 2)"
            }
            Pill {
                visible: !!view.store.fun.level
                label: "Lv " + (view.store.fun.level || 1)
                tint: view.store.gold
                tip: (view.store.fun.title || "") + " · " + (view.store.fun.xp || 0) + " XP in all · next: "
                     + (view.store.fun.next_title || "")
            }
            IconButton {
                glyph: "⚒"
                tint: view.store.accent
                tip: "Open AiKonsole"
                onClicked: view.store.run("console")
            }
        }

        // XP toward the next level
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            visible: view.mid && !!view.store.fun.level
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 6
                radius: 3
                color: view.store.line
                Rectangle {
                    height: parent.height
                    radius: 3
                    width: view.store.fun.level_need ? parent.width * view.store.fun.level_xp / view.store.fun.level_need : 0
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: view.store.accent }
                        GradientStop { position: 1; color: view.store.gold }
                    }
                    Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text { text: view.store.fun.title || ""; color: view.store.gold; font.pixelSize: Kirigami.Theme.smallFont.pixelSize }
                Item { Layout.fillWidth: true }
                Text {
                    text: (view.store.fun.level_xp || 0) + " / " + (view.store.fun.level_need || 0) + " XP"
                    color: view.store.dim
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
            }
        }

        // something earned: a banner until you close it
        Rectangle {
            Layout.fillWidth: true
            visible: view.store.news.length > 0
            implicitHeight: newsRow.implicitHeight + 14
            radius: 10
            color: Qt.rgba(0.94, 0.78, 0.45, 0.16)
            border.color: Qt.rgba(0.94, 0.78, 0.45, 0.55)
            RowLayout {
                id: newsRow
                anchors { fill: parent; margins: 7; leftMargin: 10 }
                Text {
                    text: view.store.news.length ? view.store.news[view.store.news.length - 1].icon : ""
                    font.pixelSize: 22
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        text: view.store.news.length ? view.store.news[view.store.news.length - 1].text : ""
                        color: view.store.fg
                        font.bold: true
                        wrapMode: Text.Wrap
                    }
                    Text {
                        visible: view.store.news.length > 1
                        text: "and " + (view.store.news.length - 1) + " more: " + view.store.news.slice(0, -1).map(x => x.icon).join(" ")
                        color: view.store.dim
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }
                }
                IconButton { glyph: "✕"; tip: "Nice!"; onClicked: view.store.run("seen") }
            }
        }

        // daily goal dots and the week
        RowLayout {
            visible: view.roomy
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                spacing: 4
                Text {
                    text: "🎯 Daily goal"
                    color: view.store.dim
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                }
                Row {
                    spacing: 4
                    Repeater {
                        model: view.store.fun.goal || 3
                        Rectangle {
                            required property int index
                            width: 14; height: 14; radius: 7
                            readonly property bool lit: index < (view.store.fun.goal_done || 0)
                            color: lit ? view.store.gold : "transparent"
                            border.width: 2
                            border.color: lit ? view.store.gold : view.store.line
                            Behavior on color { ColorAnimation { duration: 250 } }
                        }
                    }
                    Text {
                        visible: (view.store.fun.goal_done || 0) > (view.store.fun.goal || 3)
                        text: " +" + ((view.store.fun.goal_done || 0) - (view.store.fun.goal || 3))
                        color: view.store.gold
                        font.bold: true
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }
                }
            }
            Item { Layout.fillWidth: true }
            Row {                    // the last 7 days
                spacing: 4
                Repeater {
                    model: view.store.fun.week || []
                    Column {
                        required property var modelData
                        spacing: 2
                        readonly property int most: Math.max(1, ...(view.store.fun.week || []).map(d => d.n))
                        Item {
                            width: 12; height: 28
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                radius: 3
                                height: modelData.n ? Math.max(4, parent.height * modelData.n / parent.parent.most) : 3
                                color: modelData.shield ? "#6ea0d2"
                                     : modelData.n ? (modelData.today ? view.store.accent : Qt.rgba(0.85, 0.47, 0.34, 0.55))
                                     : view.store.line
                            }
                            HoverHandler { id: barHover }
                            PlasmaComponents.ToolTip.text: modelData.shield ? "Covered by a shield"
                                                           : modelData.n + " done"
                            PlasmaComponents.ToolTip.visible: barHover.hovered
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.day
                            color: modelData.today ? view.store.fg : view.store.dim
                            font.pixelSize: 9
                        }
                    }
                }
            }
        }

        // what the AI side is doing; click: open the report or the console
        Text {
            Layout.fillWidth: true
            visible: view.store.statusText !== "" || view.store.usageText !== ""
            text: view.store.statusText + (view.store.statusText && view.store.usageText ? "   ·   " : "") + view.store.usageText
            elide: Text.ElideRight
            color: view.store.statusKind === "report" ? view.store.gold : view.store.dim
            font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: view.store.run("report")
            }
        }

        // the tasks
        PlasmaComponents.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !view.store.showTrophies
            ListView {
                id: list
                model: view.store.openTasks
                spacing: 5
                clip: true
                delegate: TaskRow {}
                add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
                footer: ColumnLayout {
                    width: list.width
                    spacing: 5
                    visible: view.store.doneTasks.length > 0
                    Text {
                        Layout.topMargin: 6
                        text: (view.store.showDone ? "▾ " : "▸ ") + "Done (" + view.store.doneTasks.length + ")"
                        color: view.store.dim
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.store.showDone = !view.store.showDone
                        }
                    }
                    Repeater {
                        model: view.store.showDone ? view.store.doneTasks : []
                        delegate: TaskRow { width: list.width }
                    }
                }
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 30
                    spacing: 4
                    visible: view.store.openTasks.length === 0
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: view.store.doneTasks.length ? "🎉" : "⚒"
                        font.pixelSize: 34
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: view.store.doneTasks.length ? "All done for today" : "Nothing planned yet"
                        color: view.store.fg
                        font.bold: true
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: view.store.doneTasks.length ? "Enjoy the rest of the day."
                            : (view.store.streak ? "Add one task to keep your " + view.store.streak + "-day streak going."
                                           : "What do you want to get done today?")
                        color: view.store.dim
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    }
                }
            }
        }

        // trophies: badges and the daily goal
        PlasmaComponents.ScrollView {
            id: trophyScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: view.store.showTrophies
            ColumnLayout {
                width: trophyScroll.availableWidth
                spacing: 8
                Text {
                    text: "🏆 Badges  " + (view.store.fun.badge_count || 0) + " / " + (view.store.fun.badges || []).length
                    color: view.store.fg
                    font.bold: true
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: view.store.fun.badges || []
                        Rectangle {
                            required property var modelData
                            width: 44; height: 44; radius: 10
                            color: modelData.got ? Qt.rgba(0.94, 0.78, 0.45, 0.16) : view.store.card
                            border.color: modelData.got ? view.store.gold : view.store.line
                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon
                                font.pixelSize: 22
                                opacity: modelData.got ? 1 : 0.22
                            }
                            HoverHandler { id: badgeHover }
                            PlasmaComponents.ToolTip.text: modelData.name + "\n" + modelData.how
                                                           + (modelData.got ? "\n✓ " + modelData.got : "")
                            PlasmaComponents.ToolTip.visible: badgeHover.hovered
                        }
                    }
                }
                RowLayout {
                    spacing: 6
                    Text { text: "🎯 Daily goal"; color: view.store.fg }
                    IconButton { glyph: "−"; tip: "Fewer"; onClicked: view.store.run("goal " + Math.max(1, (view.store.fun.goal || 3) - 1)) }
                    Text { text: (view.store.fun.goal || 3) + " tasks"; color: view.store.gold; font.bold: true }
                    IconButton { glyph: "+"; tip: "More"; onClicked: view.store.run("goal " + Math.min(20, (view.store.fun.goal || 3) + 1)) }
                }
                Text {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: view.store.dim
                    font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                    text: "Best streak: " + (view.store.fun.best || 0) + " days · " + (view.store.fun.xp || 0) + " XP in all\n"
                          + "10 XP a task, 20 starred, +1 per streak day. Goal +15, everything done +25.\n"
                          + "Add “!” in front to star, “@daily”, “@weekdays” or “@mon,thu” at the end to repeat."
                }
            }
        }

        // the yard: cats walk along the bottom of the card
        Item {
            id: yard
            visible: view.roomy
            Layout.fillWidth: true
            implicitHeight: 36
            clip: false
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 1
                color: view.store.line
            }
            Repeater {
                model: view.store.cats
                delegate: YardCat { yardWidth: yard.width }
            }
            Text {
                anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 3 }
                visible: !!view.store.fun.next_cat
                text: view.store.fun.next_cat ? "🐾 " + view.store.fun.next_cat.name + " joins at Lv " + view.store.fun.next_cat.level : ""
                color: view.store.dim
                opacity: 0.6
                font.pixelSize: 9
            }
        }

        // add a task
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 34
            radius: 8
            color: view.store.card
            border.color: input.activeFocus ? view.store.accent : view.store.line
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                verticalAlignment: TextInput.AlignVCenter
                color: view.store.fg
                selectionColor: view.store.accent
                clip: true
                font.pixelSize: Kirigami.Theme.defaultFont.pixelSize
                onAccepted: {
                    const t = text.trim()
                    if (t) {
                        view.store.run("add " + view.store.quote(t))
                        text = ""
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !input.text && !input.activeFocus
                    text: "+ Add a task…   !star   @daily"
                    color: view.store.dim
                    font: input.font
                }
            }
        }

        // footer
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: view.store.errorText || (view.store.doneCount + " of " + (view.store.leftCount + view.store.doneCount) + " done"
                                         + "  ·  double-click to edit")
                color: view.store.errorText ? view.store.red : view.store.dim
                elide: Text.ElideRight
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
            }
            IconButton {
                visible: view.store.doneCount > 0 && !view.store.showTrophies
                glyph: "🧹"
                tip: "Clear done (they still count)"
                onClicked: view.store.run("clear-done")
            }
            IconButton {
                glyph: view.store.showTrophies ? "☰" : "🏆"
                tint: view.store.gold
                tip: view.store.showTrophies ? "Back to the tasks" : "Badges and the daily goal"
                onClicked: view.store.showTrophies = !view.store.showTrophies
            }
        }
    }
}
