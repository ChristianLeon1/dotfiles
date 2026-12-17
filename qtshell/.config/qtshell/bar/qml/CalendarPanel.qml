import QtQuick
import QtQuick.Layouts
import QtBar

// Calendario (clic derecho en el reloj o `qtbar msg calendar toggle`).
// Izquierda: mes con puntos de color por evento. Derecha: agenda del día
// elegido (eventos + recordatorios de Google Tasks) y formulario para añadir.
// Esc cierra el formulario o el panel.
Window {
    id: win
    required property string screenName
    readonly property bool wanted: GCal.visible   // BarManager muestra/oculta según esto
    readonly property int gapTop: 6

    readonly property color accent: Theme.color1
    readonly property color dim: Theme.color8
    readonly property color cardBg: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)

    property int viewYear: 2000
    property int viewMonth: 1
    property var sel: ({ y: 2000, m: 1, d: 1 })
    property string form: ""          // "" | "event" | "task"

    visible: false
    color: "transparent"
    width: Config.calendarWidth
    height: Config.calendarHeight

    readonly property var grid: { GCal.revision; return GCal.monthGrid(viewYear, viewMonth) }
    readonly property var items: { GCal.revision; return GCal.dayItems(sel.y, sel.m, sel.d) }

    function pad(n) { return n < 10 ? "0" + n : "" + n }
    function isoSel() { return sel.y + "-" + pad(sel.m) + "-" + pad(sel.d) }
    function cap(s) { return s.length ? s.charAt(0).toUpperCase() + s.slice(1) : s }
    function goToday() {
        const t = new Date()
        sel = { y: t.getFullYear(), m: t.getMonth() + 1, d: t.getDate() }
        setMonth(sel.y, sel.m)
    }
    function setMonth(y, m) {
        if (m < 1) { m = 12; y-- } else if (m > 12) { m = 1; y++ }
        viewYear = y; viewMonth = m
        GCal.setViewMonth(y, m)
    }
    function isToday(c) {
        const t = new Date()
        return c.y === t.getFullYear() && c.m === t.getMonth() + 1 && c.d === t.getDate()
    }
    function close() { form = ""; GCal.visible = false }

    onWantedChanged: if (wanted) { goToday(); form = ""; root.forceActiveFocus() }
    Component.onCompleted: goToday()

    // ------------------------------------------------------------ piezas
    component Btn: Rectangle {
        id: btn
        property string text
        property color fg: Theme.foreground
        property bool primary: false
        property bool flat: false
        signal clicked()
        implicitWidth: lbl.implicitWidth + 20
        implicitHeight: 28
        radius: 8
        color: primary ? (ma.containsMouse ? Qt.lighter(win.accent, 1.15) : win.accent)
             : flat ? (ma.containsMouse ? win.cardBg : "transparent")
             : (ma.containsMouse ? Qt.rgba(win.cardBg.r, win.cardBg.g, win.cardBg.b, 0.14) : win.cardBg)
        BarText {
            id: lbl
            anchors.centerIn: parent
            text: btn.text
            font.pixelSize: 12
            font.bold: btn.primary
            color: btn.primary ? Theme.background : btn.fg
        }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: btn.clicked() }
    }

    component Field: Rectangle {
        id: field
        property alias text: input.text
        property string placeholder
        property alias input: input
        signal accepted()
        Layout.fillWidth: true
        implicitHeight: 30
        radius: 8
        color: win.cardBg
        border.width: input.activeFocus ? 1 : 0
        border.color: win.accent
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10; anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            color: Theme.foreground
            selectionColor: win.accent
            selectedTextColor: Theme.background
            font.family: Config.fontFamily
            font.pixelSize: 13
            clip: true
            selectByMouse: true
            onAccepted: field.accepted()
            activeFocusOnTab: true
        }
        BarText {
            anchors.fill: input
            visible: input.text === "" && !input.activeFocus
            text: field.placeholder
            font.pixelSize: 13
            color: win.dim
        }
    }

    component FieldLabel: BarText { font.pixelSize: 11; color: win.dim }

    // ------------------------------------------------------------ panel
    Rectangle {
        anchors.fill: parent
        radius: 15
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.96)
        border.width: 2
        border.color: Theme.color4

        Item {
            id: root
            anchors.fill: parent
            anchors.margins: 16
            focus: true
            Keys.onEscapePressed: win.form !== "" ? win.form = "" : win.close()

            // ======================================= sin vincular
            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 80
                visible: !GCal.linked
                spacing: 14

                BarText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Icons.calendar
                    font.pixelSize: 48
                    color: win.accent
                }
                BarText {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Vincula tu Google Calendar"
                    font.pixelSize: 18; font.bold: true
                }
                BarText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.pixelSize: 12
                    color: win.dim
                    text: GCal.configured
                        ? (GCal.linking
                            ? "Se abrió el navegador. Inicia sesión con Google y acepta los permisos;\nel calendario se cargará solo al terminar."
                            : "Verás tus eventos y recordatorios, podrás añadir nuevos y recibirás\nlas notificaciones de cada evento.")
                        : "Primero crea unas credenciales OAuth (tipo «App de escritorio») en Google Cloud\n"
                          + "y guarda el JSON descargado en:\n\n" + GCal.clientPath
                          + "\n\nLos pasos están en ~/.config/qtshell/bar/README.md"
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 10
                    Btn {
                        visible: !GCal.linking
                        primary: true
                        text: GCal.configured ? Icons.google + "  Vincular con Google" : "Ya lo guardé, reintentar"
                        onClicked: GCal.link()
                    }
                    Btn { visible: GCal.linking; text: "Cancelar"; onClicked: GCal.cancelLink() }
                    Btn { flat: true; text: "Cerrar"; fg: win.dim; onClicked: win.close() }
                }
                BarText {
                    Layout.fillWidth: true
                    visible: GCal.error !== ""
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: GCal.error
                    font.pixelSize: 11
                    color: Config.urgentColor
                }
            }

            // ======================================= vinculado
            RowLayout {
                anchors.fill: parent
                visible: GCal.linked
                spacing: 18

                // ---------------- mes
                ColumnLayout {
                    Layout.preferredWidth: 7 * 42
                    Layout.maximumWidth: 7 * 42
                    Layout.minimumWidth: 7 * 42
                    Layout.fillHeight: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        BarText {
                            text: win.cap(Qt.locale().standaloneMonthName(win.viewMonth - 1)) + " " + win.viewYear
                            font.pixelSize: 16; font.bold: true
                        }
                        Item { Layout.fillWidth: true }
                        Btn { flat: true; text: Icons.calendarToday; implicitWidth: 30; onClicked: win.goToday() }
                        Btn { flat: true; text: Icons.chevLeft; implicitWidth: 30; onClicked: win.setMonth(win.viewYear, win.viewMonth - 1) }
                        Btn { flat: true; text: Icons.chevRight; implicitWidth: 30; onClicked: win.setMonth(win.viewYear, win.viewMonth + 1) }
                    }

                    // días de la semana
                    Row {
                        Repeater {
                            model: ["L", "M", "X", "J", "V", "S", "D"]
                            BarText {
                                required property string modelData
                                required property int index
                                width: 42
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData
                                font.pixelSize: 11; font.bold: true
                                color: index >= 5 ? Theme.color4 : win.dim
                            }
                        }
                    }

                    // cuadrícula: 6 semanas
                    Grid {
                        columns: 7
                        Repeater {
                            model: win.grid
                            Item {
                                id: cell
                                required property var modelData
                                readonly property bool selected: modelData.year === win.sel.y
                                    && modelData.month === win.sel.m && modelData.day === win.sel.d
                                width: 42; height: 42

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 36; height: 36
                                    radius: 10
                                    color: cell.modelData.today ? win.accent
                                         : cellMa.containsMouse ? win.cardBg : "transparent"
                                    border.width: cell.selected && !cell.modelData.today ? 1.5 : 0
                                    border.color: win.accent
                                }
                                BarText {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 8
                                    text: cell.modelData.day
                                    font.pixelSize: 13
                                    font.bold: cell.modelData.today || cell.selected
                                    font.features: { "tnum": 1 }
                                    color: cell.modelData.today ? Theme.background
                                         : !cell.modelData.inMonth ? Qt.rgba(win.dim.r, win.dim.g, win.dim.b, 0.5)
                                         : cell.modelData.weekend ? Theme.color4 : Theme.foreground
                                }
                                // puntos: un color por evento (máx. 4) + uno hueco si hay recordatorios
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: 29
                                    spacing: 2
                                    opacity: cell.modelData.inMonth ? 1 : 0.4
                                    Repeater {
                                        model: cell.modelData.colors
                                        Rectangle {
                                            required property string modelData
                                            width: 4; height: 4; radius: 2
                                            color: cell.modelData.today ? Theme.background : modelData
                                        }
                                    }
                                    Rectangle {
                                        visible: cell.modelData.tasks > 0
                                        width: 4; height: 4; radius: 2
                                        color: "transparent"
                                        border.width: 1
                                        border.color: cell.modelData.today ? Theme.background : Theme.foreground
                                    }
                                }
                                MouseArea {
                                    id: cellMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        win.sel = { y: cell.modelData.year, m: cell.modelData.month, d: cell.modelData.day }
                                        if (!cell.modelData.inMonth) win.setMonth(cell.modelData.year, cell.modelData.month)
                                    }
                                    onDoubleClicked: win.form = "event"
                                }
                            }
                        }
                    }

                    Item { Layout.fillHeight: true }

                    // estado
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        BarText {
                            id: syncIcon
                            text: Icons.sync
                            font.pixelSize: 13
                            color: GCal.syncing ? win.accent : win.dim
                            RotationAnimator on rotation {
                                running: GCal.syncing; from: 0; to: 360; duration: 900; loops: Animation.Infinite
                                onStopped: syncIcon.rotation = 0
                            }
                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                        onClicked: GCal.sync() }
                        }
                        BarText {
                            Layout.fillWidth: true
                            text: GCal.syncing ? "Sincronizando…"
                                : GCal.lastSync !== "" ? "Sincronizado " + GCal.lastSync : "Sin sincronizar"
                            font.pixelSize: 11
                            color: win.dim
                        }
                        BarText {
                            text: "Desvincular"
                            font.pixelSize: 11
                            font.underline: unMa.containsMouse
                            color: unMa.armed ? Config.urgentColor : win.dim
                            MouseArea {
                                id: unMa
                                property bool armed: false
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onExited: armed = false
                                onClicked: armed ? GCal.unlink() : armed = true
                            }
                            ToolTipText { shown: unMa.armed; text: "Clic otra vez para confirmar" }
                        }
                    }
                    BarText {
                        Layout.fillWidth: true
                        visible: GCal.error !== ""
                        text: GCal.error
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        font.pixelSize: 11
                        color: Config.urgentColor
                    }
                }

                Rectangle { Layout.fillHeight: true; implicitWidth: 1; color: win.dim; opacity: 0.3 }

                // ---------------- agenda del día / formulario
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 100   // ocupa solo el espacio que sobra
                    Layout.fillHeight: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            spacing: 0
                            Layout.fillWidth: true
                            BarText {
                                text: win.isToday(win.sel) ? "Hoy" : win.cap(new Date(win.sel.y, win.sel.m - 1, win.sel.d)
                                                                       .toLocaleDateString(Qt.locale(), "dddd"))
                                font.pixelSize: 11; font.bold: true
                                color: win.accent
                            }
                            BarText {
                                text: new Date(win.sel.y, win.sel.m - 1, win.sel.d)
                                      .toLocaleDateString(Qt.locale(), win.isToday(win.sel) ? "dddd d 'de' MMMM" : "d 'de' MMMM yyyy")
                                font.pixelSize: 15; font.bold: true
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }
                        Btn { visible: win.form === ""; text: Icons.plus + " Evento"; onClicked: win.form = "event" }
                        Btn { visible: win.form === ""; text: Icons.bell + " Recordatorio"; onClicked: win.form = "task" }
                        BarText {
                            text: "✕"; font.pixelSize: 13; color: win.dim
                            Layout.leftMargin: 6
                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                                        onClicked: win.close() }
                        }
                    }

                    // ----- lista
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: win.form === ""
                        clip: true
                        contentHeight: list.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        ColumnLayout {
                            id: list
                            width: parent.width
                            spacing: 8

                            BarText {
                                visible: win.items.length === 0
                                Layout.fillWidth: true
                                Layout.topMargin: 40
                                horizontalAlignment: Text.AlignHCenter
                                text: Icons.calendar + "\nNada para este día"
                                font.pixelSize: 13
                                color: win.dim
                            }

                            Repeater {
                                model: win.items
                                Rectangle {
                                    id: card
                                    required property var modelData
                                    readonly property bool isTask: modelData.kind === "task"
                                    property bool confirmDelete: false
                                    Layout.fillWidth: true
                                    implicitHeight: body.implicitHeight + 16
                                    radius: 10
                                    color: cardMa.containsMouse ? Qt.rgba(win.cardBg.r, win.cardBg.g, win.cardBg.b, 0.12) : win.cardBg
                                    opacity: modelData.past ? 0.55 : 1

                                    MouseArea {
                                        id: cardMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onExited: card.confirmDelete = false
                                        onDoubleClicked: GCal.openUrl(card.modelData.link)
                                    }

                                    // barra de color (evento) o casilla (recordatorio)
                                    Rectangle {
                                        visible: !card.isTask
                                        x: 8; y: 8
                                        width: 4; height: parent.height - 16
                                        radius: 2
                                        color: card.modelData.color || win.accent
                                    }
                                    BarText {
                                        visible: card.isTask
                                        x: 6; y: 6
                                        text: checkMa.containsMouse ? Icons.checkCircle : Icons.circle
                                        font.pixelSize: 18
                                        color: card.modelData.overdue ? Config.urgentColor : win.accent
                                        MouseArea {
                                            id: checkMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: GCal.completeTask(card.modelData.listId, card.modelData.id)
                                        }
                                    }

                                    ColumnLayout {
                                        id: body
                                        x: card.isTask ? 32 : 22
                                        y: 8
                                        width: parent.width - x - actions.width - 14
                                        spacing: 2
                                        BarText {
                                            Layout.fillWidth: true
                                            text: card.modelData.title
                                            font.pixelSize: 13; font.bold: true
                                            elide: Text.ElideRight
                                        }
                                        RowLayout {
                                            spacing: 6
                                            BarText {
                                                text: (card.isTask ? Icons.bell : Icons.clockOutline) + " " + card.modelData.time
                                                font.pixelSize: 11
                                                color: card.modelData.overdue ? Config.urgentColor
                                                     : card.modelData.now ? win.accent : win.dim
                                            }
                                            Rectangle {
                                                visible: card.modelData.now === true
                                                implicitWidth: nowLbl.implicitWidth + 10; implicitHeight: 16; radius: 8
                                                color: win.accent
                                                BarText { id: nowLbl; anchors.centerIn: parent; text: "ahora"
                                                          font.pixelSize: 10; font.bold: true; color: Theme.background }
                                            }
                                            BarText {
                                                visible: !card.isTask && !!card.modelData.calendar
                                                text: "· " + (card.modelData.calendar || "")
                                                font.pixelSize: 11
                                                color: win.dim
                                                elide: Text.ElideRight
                                                Layout.maximumWidth: 140
                                            }
                                        }
                                        BarText {
                                            visible: !!card.modelData.location
                                            Layout.fillWidth: true
                                            text: Icons.marker + " " + (card.modelData.location || "")
                                            font.pixelSize: 11
                                            color: win.dim
                                            elide: Text.ElideRight
                                        }
                                        BarText {
                                            visible: !!card.modelData.description && cardMa.containsMouse
                                            Layout.fillWidth: true
                                            text: card.modelData.description || ""
                                            font.pixelSize: 11
                                            color: win.dim
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 3
                                            elide: Text.ElideRight
                                        }
                                    }

                                    // acciones (al pasar el ratón)
                                    Row {
                                        id: actions
                                        anchors.right: parent.right
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 10
                                        opacity: cardMa.containsMouse || openMa.containsMouse || delMa.containsMouse ? 1 : 0
                                        BarText {
                                            visible: !!card.modelData.link
                                            text: Icons.openExt; font.pixelSize: 15; color: win.dim
                                            MouseArea { id: openMa; anchors.fill: parent; anchors.margins: -4
                                                        hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: GCal.openUrl(card.modelData.link) }
                                        }
                                        BarText {
                                            visible: !card.isTask && card.modelData.canEdit === true
                                            text: card.confirmDelete ? "¿Borrar?" : Icons.trash
                                            font.pixelSize: card.confirmDelete ? 11 : 15
                                            font.bold: card.confirmDelete
                                            color: card.confirmDelete || delMa.containsMouse ? Config.urgentColor : win.dim
                                            MouseArea {
                                                id: delMa; anchors.fill: parent; anchors.margins: -4
                                                hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: card.confirmDelete
                                                    ? GCal.deleteEvent(card.modelData.calendarId, card.modelData.id)
                                                    : card.confirmDelete = true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ----- formulario
                    ColumnLayout {
                        id: formBox
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: win.form !== ""
                        spacing: 6

                        property bool allDay: false
                        property int reminderIdx: 2
                        property int calIdx: 0
                        readonly property var reminders: [[-1, "Sin aviso"], [0, "Al empezar"], [Config.calendarDefaultReminder, Config.calendarDefaultReminder + " min antes"],
                                                          [30, "30 min antes"], [60, "1 h antes"], [1440, "1 día antes"]]
                        readonly property bool isEvent: win.form === "event"

                        function reset() {
                            title.text = ""; place.text = ""; notes.text = ""
                            const now = new Date()
                            const h = Math.min(23, now.getHours() + 1)
                            start.text = win.pad(h) + ":00"
                            end.text = win.pad(Math.min(23, h + 1)) + ":" + (h >= 23 ? "59" : "00")
                            date.text = win.isoSel()
                            allDay = false
                            reminderIdx = Config.calendarDefaultReminder >= 0 ? 2 : 0
                            calIdx = 0
                            title.input.forceActiveFocus()
                        }
                        function submit() {
                            if (title.text.trim() === "") { title.input.forceActiveFocus(); return }
                            if (isEvent) {
                                const cal = GCal.calendars[calIdx]
                                GCal.addEvent({
                                    calendarId: cal ? cal.id : "primary",
                                    title: title.text, date: date.text, allDay: allDay,
                                    start: start.text, end: end.text, location: place.text,
                                    description: notes.text, reminder: reminders[reminderIdx][0]
                                })
                            } else {
                                GCal.addTask(title.text, date.text, notes.text)
                            }
                            win.form = ""
                        }
                        onVisibleChanged: if (visible) reset()
                        Connections { target: win; function onFormChanged() { if (win.form !== "") formBox.reset() } }

                        BarText {
                            text: formBox.isEvent ? "Nuevo evento" : "Nuevo recordatorio (Google Tasks)"
                            font.pixelSize: 12; font.bold: true
                            color: win.dim
                        }
                        Field { id: title; placeholder: "Título"; onAccepted: formBox.submit() }
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            ColumnLayout {
                                spacing: 2
                                FieldLabel { text: "Fecha" }
                                Field { id: date; Layout.preferredWidth: 120; placeholder: "AAAA-MM-DD"; onAccepted: formBox.submit() }
                            }
                            ColumnLayout {
                                visible: formBox.isEvent && !formBox.allDay
                                spacing: 2
                                FieldLabel { text: "Inicio" }
                                Field { id: start; Layout.preferredWidth: 70; placeholder: "HH:MM"; onAccepted: formBox.submit() }
                            }
                            ColumnLayout {
                                visible: formBox.isEvent && !formBox.allDay
                                spacing: 2
                                FieldLabel { text: "Fin" }
                                Field { id: end; Layout.preferredWidth: 70; placeholder: "HH:MM"; onAccepted: formBox.submit() }
                            }
                            ColumnLayout {
                                visible: formBox.isEvent
                                spacing: 2
                                FieldLabel { text: " " }
                                Btn {
                                    text: (formBox.allDay ? Icons.checkCircle : Icons.circle) + " Todo el día"
                                    fg: formBox.allDay ? win.accent : Theme.foreground
                                    onClicked: formBox.allDay = !formBox.allDay
                                }
                            }
                            Item { Layout.fillWidth: true }
                        }
                        Field { id: place; visible: formBox.isEvent; placeholder: "Lugar (opcional)"; onAccepted: formBox.submit() }
                        Field { id: notes; placeholder: "Notas (opcional)"; onAccepted: formBox.submit() }
                        RowLayout {
                            visible: formBox.isEvent
                            Layout.fillWidth: true
                            spacing: 8
                            FieldLabel { text: "Aviso" }
                            Btn {
                                text: Icons.bell + " " + formBox.reminders[formBox.reminderIdx][1]
                                onClicked: formBox.reminderIdx = (formBox.reminderIdx + 1) % formBox.reminders.length
                            }
                            FieldLabel { text: "Calendario"; visible: GCal.calendars.length > 1; Layout.leftMargin: 6 }
                            Btn {
                                visible: GCal.calendars.length > 1
                                readonly property var cal: GCal.calendars[formBox.calIdx]
                                text: "● " + (cal ? cal.name : "")
                                fg: cal ? cal.color : Theme.foreground
                                onClicked: formBox.calIdx = (formBox.calIdx + 1) % GCal.calendars.length
                            }
                        }
                        Item { Layout.fillHeight: true }
                        RowLayout {
                            Layout.fillWidth: true
                            BarText {
                                text: formBox.isEvent ? "Enter para guardar · Esc para cancelar"
                                                      : "Se avisará a las " + win.pad(Config.calendarTaskHour) + ":00 de ese día"
                                font.pixelSize: 10
                                color: win.dim
                            }
                            Item { Layout.fillWidth: true }
                            Btn { flat: true; text: "Cancelar"; onClicked: win.form = "" }
                            Btn { primary: true; text: "Guardar"; onClicked: formBox.submit() }
                        }
                    }
                }
            }
        }
    }

    // pequeño aviso flotante encima de un texto
    component ToolTipText: Rectangle {
        property bool shown: false
        property alias text: tt.text
        visible: shown
        anchors.bottom: parent.top
        anchors.bottomMargin: 4
        anchors.right: parent.right
        implicitWidth: tt.implicitWidth + 12
        implicitHeight: tt.implicitHeight + 6
        radius: 6
        color: Theme.color0
        border.width: 1
        border.color: Config.urgentColor
        BarText { id: tt; anchors.centerIn: parent; font.pixelSize: 10 }
    }
}
