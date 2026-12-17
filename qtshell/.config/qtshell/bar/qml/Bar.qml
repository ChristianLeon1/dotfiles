import QtQuick
import QtBar

// Una barra por monitor. La principal lleva todo; las secundarias,
// workspaces + Spotify + GPU (igual que topbar / topbar_sec en eww).
Window {
    id: bar
    required property string screenName

    // Principal = Config.primaryMonitor si está conectado; si no, la primera pantalla.
    readonly property bool primary: Bars.primaryScreen === screenName

    visible: false              // BarManager la muestra tras configurar layer-shell
    color: "transparent"
    height: Config.marginTop + Config.islandHeight

    Item {
        anchors.fill: parent
        anchors.topMargin: Config.marginTop
        anchors.leftMargin: Config.marginSide
        anchors.rightMargin: Config.marginSide

        Loader {
            anchors.fill: parent
            sourceComponent: bar.primary ? primaryLayout : secondaryLayout
        }
    }

    Component {
        id: primaryLayout
        Item {
            id: primaryRoot
            Row {
                anchors.left: parent.left
                spacing: Config.spacing
                Launcher {}
                Workspaces { screenName: bar.screenName }
                WindowTitle {}
            }
            Clock {
                id: clock
                anchors.horizontalCenter: parent.horizontalCenter
                onClicked: Pomodoro.toggleExpanded()
                onRightClicked: GCal.toggle()
            }
            // Controles del pomodoro: se despliegan en la barra, a la izquierda del reloj
            PomodoroIsland {
                id: pomodoro
                anchors.right: clock.left
                anchors.rightMargin: Config.spacing
            }
            // El panel de registro cuelga debajo de esa isla, alineado a su borde derecho
            Binding {
                target: Bars
                property: "panelX"
                value: Math.round(Config.marginSide + primaryRoot.width / 2 - clock.collapsedWidth / 2
                                  - Config.spacing - Config.pomodoroPanelWidth)
            }
            SideStuff { anchors.right: parent.right }
        }
    }

    Component {
        id: secondaryLayout
        Item {
            Workspaces { anchors.left: parent.left; screenName: bar.screenName }
            Spotify { anchors.horizontalCenter: parent.horizontalCenter }
            Gpu { anchors.right: parent.right }
        }
    }
}
