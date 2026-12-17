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
    function parseIso(t) { const p = (t || "").split("-"); return new Date(+p[0], (+p[1] || 1) - 1, +p[2] || 1) }
    function isoOf(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) }
    function fmtDate(t) { return cap(parseIso(t).toLocaleDateString(Qt.locale(), "ddd, d 'de' MMM 'de' yyyy")) }
    function addDays(t, n) { const d = parseIso(t); d.setDate(d.getDate() + n); return isoOf(d) }
    function daysBetween(a, b) { return Math.round((parseIso(b) - parseIso(a)) / 86400000) }

    onWantedChanged: if (wanted) { goToday(); form = ""; root.forceActiveFocus() }
    Connections {
        target: GCal
        function onNewRequested(kind) { win.form = kind === "task" || kind === "birthday" ? kind : "event" }
    }
    Component.onCompleted: goToday()

    // ------------------------------------------------------------ piezas
    component Btn: Rectangle {
        id: btn
        property string text
        property color fg: Theme.foreground
        property bool primary: false
        property bool flat: false
        property bool checked: false
        signal clicked()
        implicitWidth: lbl.implicitWidth + 20
        implicitHeight: 28
        radius: 8
        border.width: checked ? 1 : 0
        border.color: win.accent
        color: primary ? (ma.containsMouse ? Qt.lighter(win.accent, 1.15) : win.accent)
             : checked ? Qt.rgba(win.accent.r, win.accent.g, win.accent.b, ma.containsMouse ? 0.35 : 0.22)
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

    // Fila del formulario con icono a la izquierda (como en la app de Google Calendar)
    component FormRow: RowLayout {
        id: fr
        property string icon
        default property alias content: holder.data
        Layout.fillWidth: true
        spacing: 10
        BarText {
            text: fr.icon; font.pixelSize: 16; color: win.dim
            Layout.preferredWidth: 20; Layout.alignment: Qt.AlignTop; topPadding: 5
        }
        ColumnLayout { id: holder; Layout.fillWidth: true; spacing: 6 }
    }
    component Sep: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.dim; opacity: 0.2 }

    // Interruptor
    component Toggle: Rectangle {
        id: tg
        property bool checked
        signal toggled()
        implicitWidth: 36; implicitHeight: 20; radius: 10
        color: checked ? win.accent : win.cardBg
        border.width: 1; border.color: checked ? win.accent : win.dim
        Rectangle {
            width: 14; height: 14; radius: 7; y: 3
            x: tg.checked ? tg.width - 17 : 3
            color: tg.checked ? Theme.background : win.dim
            Behavior on x { NumberAnimation { duration: 120 } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.toggled() }
    }

    // Selector desplegable en línea: options = [{value, label, color?}]
    component Choice: ColumnLayout {
        id: ch
        property var options: []
        property var value
        property bool open: false
        signal picked(var value)
        Layout.fillWidth: true
        spacing: 4
        readonly property var current: {
            for (const o of options) if (o.value === value) return o
            return options.length ? options[0] : ({ label: "" })
        }
        Btn {
            text: (ch.current.color ? "● " : "") + ch.current.label + "  ▾"
            fg: ch.current.color || Theme.foreground
            flat: true
            onClicked: ch.open = !ch.open
        }
        Flow {
            visible: ch.open
            Layout.fillWidth: true
            spacing: 4
            Repeater {
                model: ch.options
                Btn {
                    required property var modelData
                    text: (modelData.color ? "● " : "") + modelData.label
                    fg: modelData.color || Theme.foreground
                    checked: modelData.value === ch.value
                    onClicked: { ch.open = false; ch.picked(modelData.value) }
                }
            }
        }
    }

    // Etiqueta quitable (personas, adjuntos)
    component Tag: Rectangle {
        id: tag
        property string text
        property color fg: Theme.foreground
        signal removed()
        implicitWidth: Math.min(tl.implicitWidth, 320) + 32
        implicitHeight: 24
        radius: 12
        color: win.cardBg
        BarText {
            id: tl; x: 10; width: Math.min(implicitWidth, 320)
            anchors.verticalCenter: parent.verticalCenter
            text: tag.text; font.pixelSize: 12; color: tag.fg; elide: Text.ElideMiddle
        }
        BarText {
            anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
            text: "✕"; font.pixelSize: 10; color: win.dim
            MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor; onClicked: tag.removed() }
        }
    }

    // Botón de fecha: clic = elegir en el mes de la izquierda; rueda = ±1 día
    component DateBtn: Btn {
        id: db
        property string iso
        property string target
        signal changed(string iso)
        text: win.fmtDate(iso)
        checked: formBox.pickTarget === target
        onClicked: formBox.pickTarget = target
        WheelHandler { onWheel: (ev) => db.changed(win.addDays(db.iso, ev.angleDelta.y > 0 ? -1 : 1)) }
    }

    // Campo de hora: escribir HH:MM o usar la rueda (±15 min)
    component TimeField: Field {
        id: tf
        Layout.fillWidth: false
        Layout.preferredWidth: 66
        placeholder: "HH:MM"
        WheelHandler { onWheel: (ev) => tf.text = formBox.shiftTime(tf.text, ev.angleDelta.y > 0 ? -15 : 15) }
    }

    // Texto multilínea
    component Area: Rectangle {
        id: area
        property alias text: te.text
        property string placeholder
        Layout.fillWidth: true
        implicitHeight: Math.max(56, te.contentHeight + 14)
        radius: 8
        color: win.cardBg
        border.width: te.activeFocus ? 1 : 0
        border.color: win.accent
        TextEdit {
            id: te
            anchors.fill: parent; anchors.margins: 7; anchors.leftMargin: 10
            color: Theme.foreground
            selectionColor: win.accent
            selectedTextColor: Theme.background
            font.family: Config.fontFamily
            font.pixelSize: 13
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            activeFocusOnTab: true
        }
        BarText {
            x: 10; y: 7
            visible: te.text === "" && !te.activeFocus
            text: area.placeholder; font.pixelSize: 13; color: win.dim
        }
    }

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
                                    readonly property string iso: cell.modelData.year + "-" + win.pad(cell.modelData.month) + "-" + win.pad(cell.modelData.day)
                                    readonly property bool inForm: win.form !== "" && iso >= formBox.startDate
                                                                   && iso <= (formBox.isEvent ? formBox.endDate : formBox.startDate)
                                    color: cell.modelData.today ? win.accent
                                         : inForm ? Qt.rgba(win.accent.r, win.accent.g, win.accent.b, 0.25)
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
                                        if (win.form !== "") {
                                            formBox.pickDate(cell.modelData.year + "-" + win.pad(cell.modelData.month) + "-" + win.pad(cell.modelData.day))
                                            if (!cell.modelData.inMonth) win.setMonth(cell.modelData.year, cell.modelData.month)
                                            return
                                        }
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
                        RowLayout {
                            visible: win.form !== ""
                            spacing: 6
                            Btn { text: "Evento"; checked: win.form === "event"; onClicked: win.form = "event" }
                            Btn { text: "Recordatorio"; checked: win.form === "task"; onClicked: win.form = "task" }
                            Btn { text: "Cumpleaños"; checked: win.form === "birthday"; onClicked: win.form = "birthday" }
                        }
                        Item { visible: win.form !== ""; Layout.fillWidth: true }
                        ColumnLayout {
                            visible: win.form === ""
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
                        spacing: 8

                        readonly property bool isEvent: win.form === "event"
                        readonly property bool isTask: win.form === "task"
                        readonly property bool isBirthday: win.form === "birthday"
                        readonly property var dayCodes: ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]

                        property string pickTarget: "start"   // qué fecha cambia un clic en el mes
                        property string startDate: win.isoSel()
                        property string endDate: win.isoSel()
                        property bool allDay: false
                        property string tz: GCal.systemTimeZone
                        property string repeat: "none"
                        property string customFreq: "WEEKLY"
                        property var customDays: []
                        property string endMode: "never"
                        property string untilDate: win.isoSel()
                        property var attendees: []
                        property var fbResults: []
                        property bool meet: false
                        property var reminders: []
                        property bool remOpen: false
                        property bool remCustom: false
                        property string remUnit: "1"
                        property string colorId: ""
                        property bool free: false
                        property string visibility: "default"
                        property var attachments: []
                        property int calIdx: 0
                        property int listIdx: 0
                        property string errorText: ""

                        readonly property var cal: GCal.calendars[calIdx]

                        function defaultReminders() {
                            if (allDay || isBirthday) return [900]
                            if (cal && cal.defaults && cal.defaults.length) return cal.defaults.slice()
                            return Config.calendarDefaultReminder >= 0 ? [Config.calendarDefaultReminder] : []
                        }
                        function reset() {
                            title.text = ""; place.text = ""; desc.text = ""; who.text = ""; drive.text = ""
                            const now = new Date()
                            const h = Math.min(22, now.getHours() + 1)
                            startTime.text = win.pad(h) + ":00"
                            endTime.text = win.pad(h + 1) + ":00"
                            startDate = win.isoSel(); endDate = startDate; untilDate = win.addDays(startDate, 30)
                            pickTarget = "start"
                            allDay = false; tz = GCal.systemTimeZone
                            repeat = "none"; customFreq = "WEEKLY"; customDays = []; endMode = "never"
                            interval.text = "1"; count.text = "10"
                            attendees = []; fbResults = []; meet = false
                            colorId = ""; free = false; visibility = "default"; attachments = []
                            calIdx = 0
                            for (let i = 0; i < GCal.calendars.length; i++) if (GCal.calendars[i].primary) calIdx = i
                            listIdx = 0
                            remOpen = false; remCustom = false
                            reminders = defaultReminders()
                            errorText = ""
                            title.input.forceActiveFocus()
                        }
                        function pickDate(iso) {
                            if (pickTarget === "end") endDate = iso < startDate ? startDate : iso
                            else if (pickTarget === "until") untilDate = iso
                            else setStart(iso)
                        }
                        function setStart(iso) {     // mueve el fin para conservar la duración
                            const span = win.daysBetween(startDate, endDate)
                            startDate = iso
                            endDate = win.addDays(iso, Math.max(0, span))
                        }
                        function shiftTime(t, delta) {
                            const m = /^(\d{1,2}):(\d{2})$/.exec(t.trim())
                            let mins = m ? (+m[1]) * 60 + (+m[2]) : 9 * 60
                            mins = ((Math.round(mins / 15) * 15 + delta) % 1440 + 1440) % 1440
                            return win.pad(Math.floor(mins / 60)) + ":" + win.pad(mins % 60)
                        }
                        function remLabel(min) {
                            if (allDay || isBirthday) {
                                const days = Math.max(1, Math.ceil(min / 1440))
                                const at = days * 1440 - min
                                const hh = win.pad(Math.floor(at / 60)) + ":" + win.pad(at % 60)
                                if (min === 0) return "El mismo día a las 00:00"
                                if (days === 1) return "El día anterior a las " + hh
                                if (days === 7) return "1 semana antes a las " + hh
                                return days + " días antes a las " + hh
                            }
                            if (min === 0) return "Al empezar"
                            if (min % 10080 === 0) return (min / 10080) + (min === 10080 ? " semana antes" : " semanas antes")
                            if (min % 1440 === 0) return (min / 1440) + (min === 1440 ? " día antes" : " días antes")
                            if (min % 60 === 0) return (min / 60) + (min === 60 ? " hora antes" : " horas antes")
                            return min + " minutos antes"
                        }
                        readonly property var remPresets: (allDay || isBirthday) ? [900, 420, 2340, 9540]
                                                                              : [0, 5, 10, 15, 30, 60, 120, 1440, 10080]
                        function addReminder(min) {
                            if (isNaN(min) || min < 0 || min > 40320 || reminders.indexOf(min) >= 0) return
                            if (reminders.length >= 5) { errorText = "Google admite como máximo 5 notificaciones"; return }
                            const r = reminders.slice(); r.push(min); r.sort((x, y) => x - y)
                            reminders = r
                            remOpen = false; remCustom = false
                        }
                        readonly property var repeatOptions: {
                            const d = win.parseIso(startDate)
                            const wd = d.toLocaleDateString(Qt.locale(), "dddd")
                            const n = Math.ceil(d.getDate() / 7)
                            const ord = ["primer", "segundo", "tercer", "cuarto", "último"][Math.min(n, 5) - 1]
                            return [
                                { value: "none", label: "No se repite" },
                                { value: "daily", label: "Cada día" },
                                { value: "weekly", label: "Cada semana el " + wd },
                                { value: "monthly", label: "Cada mes el día " + d.getDate() },
                                { value: "monthlyNth", label: "Cada mes el " + ord + " " + wd },
                                { value: "yearly", label: "Cada año el " + d.toLocaleDateString(Qt.locale(), "d 'de' MMMM") },
                                { value: "weekdays", label: "Todos los días laborables (lun–vie)" },
                                { value: "custom", label: "Personalizado…" }
                            ]
                        }
                        function rrule() {
                            const d = win.parseIso(startDate), code = dayCodes[d.getDay()]
                            switch (repeat) {
                            case "none": return []
                            case "daily": return ["RRULE:FREQ=DAILY"]
                            case "weekly": return ["RRULE:FREQ=WEEKLY;BYDAY=" + code]
                            case "monthly": return ["RRULE:FREQ=MONTHLY;BYMONTHDAY=" + d.getDate()]
                            case "monthlyNth": { const n = Math.ceil(d.getDate() / 7); return ["RRULE:FREQ=MONTHLY;BYDAY=" + (n >= 5 ? -1 : n) + code] }
                            case "yearly": return ["RRULE:FREQ=YEARLY"]
                            case "weekdays": return ["RRULE:FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR"]
                            }
                            let r = "RRULE:FREQ=" + customFreq + ";INTERVAL=" + Math.max(1, parseInt(interval.text) || 1)
                            if (customFreq === "WEEKLY") r += ";BYDAY=" + (customDays.length ? customDays : [code]).join(",")
                            if (endMode === "until") {
                                const u = win.parseIso(untilDate)
                                r += ";UNTIL=" + (allDay ? untilDate.replace(/-/g, "")
                                    : new Date(u.getFullYear(), u.getMonth(), u.getDate(), 23, 59, 59).toISOString()
                                          .replace(/[-:]/g, "").replace(/\.\d+/, ""))
                            } else if (endMode === "count") {
                                r += ";COUNT=" + Math.max(1, parseInt(count.text) || 1)
                            }
                            return [r]
                        }
                        function addAttendee() {
                            const parts = who.text.split(/[\s,;]+/).filter(x => x.indexOf("@") > 0)
                            if (!parts.length) return
                            const a = attendees.slice()
                            for (const p of parts) if (a.indexOf(p) < 0) a.push(p)
                            attendees = a; who.text = ""; fbResults = []
                        }
                        function addAttachment() {
                            const u = drive.text.trim()
                            if (!/^https?:\/\//.test(u)) { errorText = "Pega un enlace (https://drive.google.com/…)"; return }
                            if (attachments.indexOf(u) < 0) attachments = attachments.concat([u])
                            drive.text = ""
                        }
                        function submit() {
                            if (GCal.saving) return
                            errorText = ""
                            if (title.text.trim() === "") { errorText = "Escribe un título"; title.input.forceActiveFocus(); return }
                            if (who.text.trim() !== "") addAttendee()
                            if (isTask) {
                                const l = GCal.taskLists[listIdx]
                                GCal.addTask({ title: title.text, date: startDate, notes: desc.text, listId: l ? l.id : "" })
                                return
                            }
                            GCal.addEvent({
                                type: isBirthday ? "birthday" : "event",
                                calendarId: isBirthday ? "primary" : (cal ? cal.id : "primary"),
                                title: title.text,
                                allDay: allDay || isBirthday,
                                startDate: startDate, endDate: isBirthday ? startDate : endDate,
                                startTime: startTime.text, endTime: endTime.text,
                                timeZone: tz,
                                recurrence: isBirthday ? [] : rrule(),
                                attendees: isEvent ? attendees : [],
                                meet: isEvent && meet,
                                location: isEvent ? place.text : "",
                                description: desc.text,
                                colorId: colorId,
                                reminders: reminders,
                                attachments: isEvent ? attachments : [],
                                free: isEvent && free,
                                visibility: isEvent ? visibility : "default"
                            })
                        }
                        onVisibleChanged: if (visible) reset()
                        onAllDayChanged: reminders = defaultReminders()
                        Connections {
                            target: win
                            function onFormChanged() { if (win.form !== "") { formBox.errorText = ""; formBox.reminders = formBox.defaultReminders() } }
                        }
                        Connections {
                            target: GCal
                            function onSaved() { win.form = "" }
                            function onSaveFailed(message) { formBox.errorText = message }
                            function onFreeBusyReady(people) { formBox.fbResults = people }
                        }

                        Flickable {
                            id: formFlick
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            contentHeight: fcol.implicitHeight + 8
                            boundsBehavior: Flickable.StopAtBounds

                            ColumnLayout {
                                id: fcol
                                width: formFlick.width - 6
                                spacing: 10

                                // ----- título
                                Field {
                                    id: title
                                    implicitHeight: 36
                                    input.font.pixelSize: 16
                                    placeholder: formBox.isBirthday ? "Nombre (p. ej. Cumpleaños de Ana)" : "Agregar título"
                                    onAccepted: formBox.submit()
                                }

                                // ----- calendario / lista
                                FormRow {
                                    icon: Icons.calendar
                                    visible: formBox.isEvent && GCal.calendars.length > 0
                                    Choice {
                                        options: GCal.calendars.map((c, i) => ({ value: i, label: c.name, color: c.color }))
                                        value: formBox.calIdx
                                        onPicked: (v) => { formBox.calIdx = v; formBox.reminders = formBox.defaultReminders() }
                                    }
                                }
                                FormRow {
                                    icon: Icons.calendar
                                    visible: formBox.isTask && GCal.taskLists.length > 1
                                    Choice {
                                        options: GCal.taskLists.map((l, i) => ({ value: i, label: l.name }))
                                        value: formBox.listIdx
                                        onPicked: (v) => formBox.listIdx = v
                                    }
                                }
                                Sep {}

                                // ----- fechas y horas
                                FormRow {
                                    icon: Icons.clockOutline
                                    RowLayout {
                                        visible: formBox.isEvent
                                        BarText { text: "Todo el día"; font.pixelSize: 13; Layout.fillWidth: true }
                                        Toggle { checked: formBox.allDay; onToggled: formBox.allDay = !formBox.allDay }
                                    }
                                    RowLayout {
                                        spacing: 8
                                        DateBtn { iso: formBox.startDate; target: "start"; onChanged: (d) => formBox.setStart(d) }
                                        Item { Layout.fillWidth: true }
                                        TimeField { id: startTime; visible: formBox.isEvent && !formBox.allDay; onAccepted: formBox.submit() }
                                    }
                                    RowLayout {
                                        visible: formBox.isEvent
                                        spacing: 8
                                        DateBtn { iso: formBox.endDate; target: "end"
                                                  onChanged: (d) => formBox.endDate = d < formBox.startDate ? formBox.startDate : d }
                                        Item { Layout.fillWidth: true }
                                        TimeField { id: endTime; visible: !formBox.allDay; onAccepted: formBox.submit() }
                                    }
                                    BarText {
                                        text: formBox.isTask ? "Google Tasks guarda solo la fecha; avisa a las "
                                                               + win.pad(Config.calendarTaskHour) + ":00 de ese día"
                                            : formBox.pickTarget === "until" ? "Clic en el mes: fecha en que termina la repetición"
                                            : "Clic en un día del mes para cambiar la fecha " + (formBox.pickTarget === "end" ? "de fin" : "de inicio")
                                        font.pixelSize: 10; color: win.dim
                                        Layout.fillWidth: true; wrapMode: Text.WordWrap
                                    }
                                }

                                // ----- zona horaria
                                FormRow {
                                    icon: Icons.globe
                                    visible: formBox.isEvent && !formBox.allDay
                                    Choice {
                                        readonly property var zones: [
                                            ["America/Mexico_City", "Hora del centro (CDMX)"], ["America/Monterrey", "Monterrey"],
                                            ["America/Cancun", "Cancún"], ["America/Chihuahua", "Chihuahua"],
                                            ["America/Mazatlan", "Mazatlán"], ["America/Hermosillo", "Hermosillo"],
                                            ["America/Tijuana", "Tijuana"], ["America/Bogota", "Bogotá"],
                                            ["America/New_York", "Nueva York"], ["America/Chicago", "Chicago"],
                                            ["America/Los_Angeles", "Los Ángeles"], ["Europe/Madrid", "Madrid"], ["UTC", "UTC"]]
                                        options: {
                                            const o = [{ value: GCal.systemTimeZone, label: GCal.systemTimeZone.replace("_", " ") + " (del sistema)" }]
                                            for (const z of zones) if (z[0] !== GCal.systemTimeZone) o.push({ value: z[0], label: z[1] })
                                            return o
                                        }
                                        value: formBox.tz
                                        onPicked: (v) => formBox.tz = v
                                    }
                                }

                                // ----- repetición
                                FormRow {
                                    icon: Icons.repeat
                                    visible: formBox.isEvent
                                    Choice {
                                        options: formBox.repeatOptions
                                        value: formBox.repeat
                                        onPicked: (v) => formBox.repeat = v
                                    }
                                    ColumnLayout {
                                        visible: formBox.repeat === "custom"
                                        spacing: 6
                                        RowLayout {
                                            spacing: 6
                                            BarText { text: "Cada"; font.pixelSize: 12 }
                                            Field { id: interval; Layout.fillWidth: false; Layout.preferredWidth: 44; text: "1" }
                                            Choice {
                                                Layout.fillWidth: true
                                                options: [{ value: "DAILY", label: "día(s)" }, { value: "WEEKLY", label: "semana(s)" },
                                                          { value: "MONTHLY", label: "mes(es)" }, { value: "YEARLY", label: "año(s)" }]
                                                value: formBox.customFreq
                                                onPicked: (v) => formBox.customFreq = v
                                            }
                                        }
                                        Row {
                                            visible: formBox.customFreq === "WEEKLY"
                                            spacing: 4
                                            Repeater {
                                                model: [["MO", "L"], ["TU", "M"], ["WE", "X"], ["TH", "J"], ["FR", "V"], ["SA", "S"], ["SU", "D"]]
                                                Btn {
                                                    required property var modelData
                                                    implicitWidth: 30
                                                    text: modelData[1]
                                                    checked: formBox.customDays.indexOf(modelData[0]) >= 0
                                                    onClicked: {
                                                        const d = formBox.customDays.slice(), i = d.indexOf(modelData[0])
                                                        if (i >= 0) d.splice(i, 1); else d.push(modelData[0])
                                                        formBox.customDays = d
                                                    }
                                                }
                                            }
                                        }
                                        RowLayout {
                                            spacing: 6
                                            BarText { text: "Termina"; font.pixelSize: 12 }
                                            Choice {
                                                Layout.fillWidth: false
                                                options: [{ value: "never", label: "Nunca" }, { value: "until", label: "El día…" },
                                                          { value: "count", label: "Tras N veces" }]
                                                value: formBox.endMode
                                                onPicked: (v) => { formBox.endMode = v; if (v === "until") formBox.pickTarget = "until" }
                                            }
                                            DateBtn { visible: formBox.endMode === "until"; iso: formBox.untilDate; target: "until"
                                                      onChanged: (d) => formBox.untilDate = d }
                                            Field { id: count; visible: formBox.endMode === "count"; Layout.fillWidth: false
                                                    Layout.preferredWidth: 50; text: "10" }
                                            BarText { visible: formBox.endMode === "count"; text: "veces"; font.pixelSize: 12 }
                                            Item { Layout.fillWidth: true }
                                        }
                                    }
                                }
                                Sep { visible: formBox.isEvent }

                                // ----- personas
                                FormRow {
                                    icon: Icons.people
                                    visible: formBox.isEvent
                                    Field { id: who; placeholder: "Agregar personas (correo y Enter)"; onAccepted: formBox.addAttendee() }
                                    Flow {
                                        Layout.fillWidth: true
                                        visible: formBox.attendees.length > 0
                                        spacing: 4
                                        Repeater {
                                            model: formBox.attendees
                                            Tag {
                                                required property string modelData
                                                required property int index
                                                text: modelData
                                                onRemoved: { const a = formBox.attendees.slice(); a.splice(index, 1); formBox.attendees = a; formBox.fbResults = [] }
                                            }
                                        }
                                    }
                                    Btn {
                                        visible: formBox.attendees.length > 0
                                        text: "Ver agendas"
                                        onClicked: GCal.freeBusy(formBox.attendees, formBox.startDate)
                                    }
                                    Repeater {
                                        model: formBox.fbResults
                                        BarText {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            text: modelData.email + ": " + modelData.busy
                                            font.pixelSize: 11
                                            color: modelData.error ? win.dim : modelData.busy.indexOf("Libre") === 0 ? Theme.color2 : Theme.color3
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                    BarText {
                                        visible: formBox.attendees.length > 0
                                        text: "Google les enviará la invitación por correo"
                                        font.pixelSize: 10; color: win.dim
                                    }
                                }

                                // ----- videoconferencia
                                FormRow {
                                    icon: Icons.video
                                    visible: formBox.isEvent
                                    RowLayout {
                                        BarText { text: "Agregar videoconferencia de Google Meet"; font.pixelSize: 13; Layout.fillWidth: true }
                                        Toggle { checked: formBox.meet; onToggled: formBox.meet = !formBox.meet }
                                    }
                                }

                                // ----- ubicación
                                FormRow {
                                    icon: Icons.marker
                                    visible: formBox.isEvent
                                    Field { id: place; placeholder: "Agregar ubicación"; onAccepted: formBox.submit() }
                                }
                                Sep { visible: !formBox.isTask }

                                // ----- notificaciones
                                FormRow {
                                    icon: Icons.bell
                                    visible: !formBox.isTask
                                    Repeater {
                                        model: formBox.reminders
                                        RowLayout {
                                            required property int modelData
                                            required property int index
                                            BarText { text: formBox.remLabel(modelData); font.pixelSize: 13; Layout.fillWidth: true }
                                            BarText {
                                                text: "✕"; font.pixelSize: 11; color: win.dim
                                                MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                                                            onClicked: { const r = formBox.reminders.slice(); r.splice(index, 1); formBox.reminders = r } }
                                            }
                                        }
                                    }
                                    BarText {
                                        visible: formBox.reminders.length === 0
                                        text: "Sin notificaciones"; font.pixelSize: 12; color: win.dim
                                    }
                                    BarText {
                                        text: "Agregar notificación"
                                        visible: formBox.reminders.length < 5
                                        font.pixelSize: 13
                                        color: win.accent
                                        font.underline: addRemMa.containsMouse
                                        MouseArea { id: addRemMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: formBox.remOpen = !formBox.remOpen }
                                    }
                                    Flow {
                                        visible: formBox.remOpen
                                        Layout.fillWidth: true
                                        spacing: 4
                                        Repeater {
                                            model: formBox.remPresets.filter(m => formBox.reminders.indexOf(m) < 0)
                                            Btn { required property int modelData; text: formBox.remLabel(modelData)
                                                  onClicked: formBox.addReminder(modelData) }
                                        }
                                        Btn { text: "Personalizada…"; checked: formBox.remCustom; onClicked: formBox.remCustom = !formBox.remCustom }
                                    }
                                    RowLayout {
                                        visible: formBox.remOpen && formBox.remCustom
                                        spacing: 6
                                        Field { id: remN; Layout.fillWidth: false; Layout.preferredWidth: 50; text: "20"
                                                onAccepted: remAdd.clicked() }
                                        Choice {
                                            visible: !(formBox.allDay || formBox.isBirthday)
                                            Layout.fillWidth: false
                                            options: [{ value: "1", label: "minutos" }, { value: "60", label: "horas" },
                                                      { value: "1440", label: "días" }, { value: "10080", label: "semanas" }]
                                            value: formBox.remUnit
                                            onPicked: (v) => formBox.remUnit = v
                                        }
                                        BarText { visible: formBox.allDay || formBox.isBirthday; text: "días antes a las"; font.pixelSize: 12 }
                                        TimeField { id: remAt; visible: formBox.allDay || formBox.isBirthday; text: "09:00" }
                                        BarText { visible: !(formBox.allDay || formBox.isBirthday); text: "antes"; font.pixelSize: 12 }
                                        Btn {
                                            id: remAdd
                                            text: "Añadir"
                                            onClicked: {
                                                const n = parseInt(remN.text)
                                                if (formBox.allDay || formBox.isBirthday) {
                                                    const m = /^(\d{1,2}):(\d{2})$/.exec(remAt.text.trim())
                                                    if (!m || n < 1) { formBox.errorText = "Usa 1 día o más y una hora HH:MM"; return }
                                                    formBox.addReminder(n * 1440 - ((+m[1]) * 60 + (+m[2])))
                                                } else {
                                                    formBox.addReminder(n * parseInt(formBox.remUnit))
                                                }
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                    }
                                }

                                // ----- color
                                FormRow {
                                    icon: Icons.palette
                                    visible: !formBox.isTask
                                    Choice {
                                        options: [
                                            { value: "", label: "Color predeterminado", color: formBox.cal ? formBox.cal.color : win.accent },
                                            { value: "11", label: "Tomate", color: "#d50000" }, { value: "4", label: "Flamenco", color: "#e67c73" },
                                            { value: "6", label: "Mandarina", color: "#f4511e" }, { value: "5", label: "Plátano", color: "#f6bf26" },
                                            { value: "2", label: "Salvia", color: "#33b679" }, { value: "10", label: "Albahaca", color: "#0b8043" },
                                            { value: "7", label: "Pavo real", color: "#039be5" }, { value: "9", label: "Arándano", color: "#3f51b5" },
                                            { value: "1", label: "Lavanda", color: "#7986cb" }, { value: "3", label: "Uva", color: "#8e24aa" },
                                            { value: "8", label: "Grafito", color: "#616161" }]
                                        value: formBox.colorId
                                        onPicked: (v) => formBox.colorId = v
                                    }
                                }

                                // ----- descripción
                                FormRow {
                                    icon: Icons.notes
                                    Area { id: desc; placeholder: formBox.isTask ? "Agregar detalles" : "Agregar descripción" }
                                }

                                // ----- adjuntos de Google Drive
                                FormRow {
                                    icon: Icons.attach
                                    visible: formBox.isEvent
                                    Field { id: drive; placeholder: "Adjuntar archivo de Google Drive (pega el enlace y Enter)"
                                            onAccepted: formBox.addAttachment() }
                                    Flow {
                                        Layout.fillWidth: true
                                        visible: formBox.attachments.length > 0
                                        spacing: 4
                                        Repeater {
                                            model: formBox.attachments
                                            Tag {
                                                required property string modelData
                                                required property int index
                                                text: modelData
                                                onRemoved: { const a = formBox.attachments.slice(); a.splice(index, 1); formBox.attachments = a }
                                            }
                                        }
                                    }
                                }
                                Sep { visible: formBox.isEvent }

                                // ----- disponibilidad y visibilidad
                                FormRow {
                                    icon: Icons.lock
                                    visible: formBox.isEvent
                                    RowLayout {
                                        spacing: 6
                                        Choice {
                                            Layout.fillWidth: false
                                            options: [{ value: false, label: "Ocupado" }, { value: true, label: "Disponible" }]
                                            value: formBox.free
                                            onPicked: (v) => formBox.free = v
                                        }
                                        Choice {
                                            options: [{ value: "default", label: "Visibilidad predeterminada" },
                                                      { value: "public", label: "Público" }, { value: "private", label: "Privado" }]
                                            value: formBox.visibility
                                            onPicked: (v) => formBox.visibility = v
                                        }
                                    }
                                }
                            }
                        }

                        // ----- pie fijo
                        BarText {
                            Layout.fillWidth: true
                            visible: formBox.errorText !== ""
                            text: formBox.errorText
                            color: Config.urgentColor
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            BarText {
                                text: "Enter guarda · Esc cancela · rueda sobre fecha/hora para ajustar"
                                font.pixelSize: 10
                                color: win.dim
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Btn { flat: true; text: "Cancelar"; onClicked: win.form = "" }
                            Btn { primary: true; text: GCal.saving ? "Guardando…" : "Guardar"; onClicked: formBox.submit() }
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
