import QtQuick
import QtQuick.Layouts
import QtBar

// Isla del pomodoro, pegada a la izquierda del reloj.
//  · Compacta (mientras corre): fase + tiempo + barra de progreso.
//  · Expandida (clic en el reloj o en la isla): los controles se despliegan
//    en la misma barra hacia la izquierda, con sesiones y acceso al registro.
// Clic en el tiempo: expandir/contraer. Clic central: play/pausa. Rueda: ±1 min.
Item {
    id: root
    readonly property bool active: Pomodoro.state !== "stopped"
    readonly property bool shown: active || Pomodoro.expanded
    readonly property color accent: Pomodoro.mode === "work" ? Theme.color1
                                  : Pomodoro.mode === "break" ? Theme.color2 : Theme.color4

    implicitHeight: Config.islandHeight
    implicitWidth: shown ? island.implicitWidth : 0
    width: implicitWidth
    height: implicitHeight
    clip: true
    opacity: shown ? 1 : 0
    visible: width > 0.5

    Behavior on implicitWidth { NumberAnimation { duration: Config.revealDuration; easing.type: Easing.OutCubic } }
    Behavior on opacity { NumberAnimation { duration: Config.revealDuration } }

    component IconBtn: Rectangle {
        id: b
        property string icon
        property color fg: Theme.foreground
        property bool highlight: false
        signal clicked()
        Layout.alignment: Qt.AlignVCenter
        implicitWidth: 28
        implicitHeight: 28
        radius: 14
        color: highlight ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, ma.containsMouse ? 0.5 : 0.3)
             : ma.containsMouse ? Qt.rgba(Theme.color6.r, Theme.color6.g, Theme.color6.b, 0.2) : "transparent"
        Behavior on color { ColorAnimation { duration: 150 } }
        BarText { anchors.centerIn: parent; text: b.icon; color: b.fg; font.pixelSize: 16 }
        MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: b.clicked() }
    }

    Island {
        id: island
        anchors.right: parent.right     // se despliega desde el reloj hacia la izquierda
        hPad: 12
        spacing: 6
        border.width: Pomodoro.expanded ? 1 : 0
        border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.7)

        // --- controles desplegables
        Revealer {
            reveal: Pomodoro.expanded
            fromRight: true
            spacing: 4

            // registro: sesiones y minutos de hoy -> abre el panel
            Rectangle {
                id: hist
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: histText.implicitWidth + 16
                implicitHeight: 26
                radius: 13
                color: Pomodoro.historyVisible || histMa.containsMouse
                       ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.25) : "transparent"
                Behavior on color { ColorAnimation { duration: 150 } }
                BarText {
                    id: histText
                    anchors.centerIn: parent
                    text: Icons.history + " " + Pomodoro.todaySessions + " · " + Pomodoro.todayMinutes + "m"
                    font.pixelSize: Config.fontSize - 2
                }
                MouseArea {
                    id: histMa; anchors.fill: parent; hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Pomodoro.toggleHistory()
                }
            }

            Rectangle {   // separador
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 4; Layout.rightMargin: 4
                implicitWidth: 1; implicitHeight: 16
                color: Theme.color8; opacity: 0.6
            }

            IconBtn { icon: Icons.stop; fg: Theme.color1; onClicked: Pomodoro.reset() }
            IconBtn {
                highlight: true
                icon: Pomodoro.state === "running" ? Icons.pause : Icons.play
                onClicked: Pomodoro.toggle()
            }
            IconBtn { icon: Icons.skip; onClicked: Pomodoro.skip() }

            // sesiones del ciclo actual
            Row {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 6
                Layout.rightMargin: 6
                spacing: 4
                Repeater {
                    model: Pomodoro.sessionsTarget
                    Rectangle {
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7; height: 7; radius: 3.5
                        color: index < Pomodoro.session || Pomodoro.mode === "long_break" ? root.accent : "transparent"
                        border.width: 1.5
                        border.color: root.accent
                    }
                }
            }
        }

        // --- fase + tiempo (zona de clic principal)
        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: timeRow.implicitWidth
            implicitHeight: timeRow.implicitHeight
            Row {
                id: timeRow
                spacing: 6
                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Pomodoro.mode === "work" ? Icons.pomoWork : Icons.pomoBreak
                    color: root.accent
                    font.pixelSize: Config.fontSize + 2
                }
                BarText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Pomodoro.display
                    font.bold: true
                    font.features: { "tnum": 1 }
                    color: Pomodoro.state === "paused" ? Theme.color8 : Theme.foreground
                }
            }
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: (m) => m.button === Qt.MiddleButton ? Pomodoro.toggle() : Pomodoro.toggleExpanded()
                onWheel: (w) => Pomodoro.addMinutes(w.angleDelta.y > 0 ? 1 : -1)
            }
        }

    }

    // Progreso en el borde inferior
    Rectangle {
        anchors.bottom: island.bottom
        anchors.left: island.left
        anchors.leftMargin: Config.radius
        anchors.bottomMargin: 3
        height: 2
        radius: 1
        visible: root.active
        width: (island.width - Config.radius * 2) * Pomodoro.progress
        color: root.accent
        Behavior on width { NumberAnimation { duration: 250 } }
    }
}
