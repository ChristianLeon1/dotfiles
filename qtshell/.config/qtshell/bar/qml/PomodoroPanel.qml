import QtQuick
import QtQuick.Layouts
import QtBar

// Registro de sesiones del pomodoro. Cuelga debajo de la isla del pomodoro
// (a la izquierda del reloj), alineado a su borde derecho; se abre con el botón 󰋚 de la isla expandida
// o con `qtbar msg pomodoro log`. Las sesiones se guardan en
// ~/.local/share/qtshell/pomodoro_history.jsonl (una línea JSON por sesión).
Window {
    id: panel
    required property string screenName
    readonly property bool wanted: Pomodoro.historyVisible   // BarManager muestra/oculta según esto
    readonly property int gapTop: 6

    readonly property color accent: Theme.color1
    readonly property int maxMinutes: {
        let m = 1
        for (const d of Pomodoro.week) m = Math.max(m, d.minutes)
        return m
    }

    visible: false
    color: "transparent"
    width: Config.pomodoroPanelWidth
    height: 430

    component Stat: ColumnLayout {
        property string value
        property string label
        Layout.fillWidth: true
        spacing: 0
        BarText {
            Layout.alignment: Qt.AlignHCenter
            text: parent.value
            font.pixelSize: 22; font.bold: true
            font.features: { "tnum": 1 }
        }
        BarText {
            Layout.alignment: Qt.AlignHCenter
            text: parent.label
            font.pixelSize: 11
            color: Theme.color8
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 15
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.95)
        border.width: 2
        border.color: Theme.color4

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Cabecera
            RowLayout {
                Layout.fillWidth: true
                BarText {
                    text: Icons.history + "  Registro de sesiones"
                    color: panel.accent
                    font.bold: true
                    font.pixelSize: 14
                }
                Item { Layout.fillWidth: true }
                BarText {
                    text: "✕"; font.pixelSize: 13; color: Theme.color8
                    MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor
                                onClicked: Pomodoro.toggleHistory() }
                }
            }

            // Resumen
            RowLayout {
                Layout.fillWidth: true
                Stat { value: Pomodoro.todaySessions; label: "sesiones hoy" }
                Stat { value: Pomodoro.todayMinutes + "m"; label: "enfoque hoy" }
                Stat { value: Icons.fire + " " + Pomodoro.streakDays; label: "días de racha" }
            }

            // Últimos 7 días
            Item {
                Layout.fillWidth: true
                implicitHeight: 92
                RowLayout {
                    anchors.fill: parent
                    spacing: 8
                    Repeater {
                        model: Pomodoro.week
                        ColumnLayout {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 4
                            BarText {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.minutes > 0 ? modelData.minutes : ""
                                font.pixelSize: 10
                                color: Theme.color8
                            }
                            Item {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: Math.min(parent.width, 22)
                                    height: Math.max(3, parent.height * modelData.minutes / panel.maxMinutes)
                                    radius: 4
                                    color: modelData.today ? panel.accent
                                         : Qt.rgba(Theme.color4.r, Theme.color4.g, Theme.color4.b,
                                                   modelData.minutes > 0 ? 0.75 : 0.25)
                                    Behavior on height { NumberAnimation { duration: 300 } }
                                }
                            }
                            BarText {
                                Layout.alignment: Qt.AlignHCenter
                                text: modelData.label
                                font.pixelSize: 11
                                font.bold: modelData.today
                                color: modelData.today ? panel.accent : Theme.color8
                            }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.color8; opacity: 0.35 }

            // Últimas sesiones
            BarText { text: "Recientes"; font.pixelSize: 12; font.bold: true; color: Theme.color8 }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 6
                BarText {
                    visible: Pomodoro.recent.length === 0
                    text: "Aún no hay sesiones registradas.\nCompleta un pomodoro para empezar."
                    font.pixelSize: 12
                    color: Theme.color8
                }
                Repeater {
                    model: Pomodoro.recent
                    RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        BarText {
                            text: modelData.completed ? Icons.check : Icons.cross
                            color: modelData.completed ? Theme.color2 : Theme.color8
                            font.pixelSize: 14
                        }
                        BarText { text: modelData.day; font.pixelSize: 12; Layout.preferredWidth: 42 }
                        BarText { text: modelData.time; font.pixelSize: 12; color: Theme.color8; font.features: { "tnum": 1 } }
                        Item { Layout.fillWidth: true }
                        BarText { text: modelData.minutes + " min"; font.pixelSize: 12; font.bold: true }
                    }
                }
                Item { Layout.fillHeight: true }
            }

            // Pie
            RowLayout {
                Layout.fillWidth: true
                BarText {
                    text: "Total: " + Pomodoro.totalSessions + " sesiones"
                    font.pixelSize: 11
                    color: Theme.color8
                }
                Item { Layout.fillWidth: true }
                BarText {
                    text: "Abrir archivo"
                    font.pixelSize: 11
                    font.underline: openMa.containsMouse
                    color: panel.accent
                    MouseArea {
                        id: openMa; anchors.fill: parent; hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Shell.run("xdg-open '" + Pomodoro.historyPath + "'")
                    }
                }
            }
        }
    }
}
