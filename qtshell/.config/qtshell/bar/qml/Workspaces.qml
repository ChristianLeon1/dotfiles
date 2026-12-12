import QtQuick
import QtQuick.Layouts
import QtBar

// Workspaces 1..N como puntos: enfocado (sólido), urgente (rojo),
// visible en ESTE monitor (anillo de acento), con ventanas (anillo) y vacío.
Island {
    id: ws
    required property string screenName
    hPad: 15
    spacing: 10

    Repeater {
        model: Config.workspaceCount

        delegate: Rectangle {
            id: dot
            required property int index
            readonly property int wsId: index + 1
            readonly property bool focused: Hypr.focusedWorkspace === wsId
            readonly property bool urgent: Hypr.urgentWorkspaces.indexOf(wsId) >= 0
            readonly property bool shownHere: Hypr.monitorWorkspaces[ws.screenName] === wsId
            readonly property bool active: Hypr.workspaces.indexOf(wsId) >= 0

            implicitWidth: Config.workspaceDot
            implicitHeight: Config.workspaceDot
            radius: width / 2
            border.width: 2

            color: focused ? Theme.color1
                 : urgent ? Config.urgentColor
                 : "transparent"
            border.color: focused ? Theme.color1
                        : urgent ? Config.urgentColor
                        : shownHere ? Theme.color1
                        : active ? Theme.color8
                        : Qt.rgba(150 / 255, 150 / 255, 150 / 255, 0.3)

            scale: area.containsMouse && !focused ? 1.15 : 1.0

            Behavior on color { ColorAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 300; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 150 } }

            MouseArea {
                id: area
                anchors.fill: parent
                anchors.margins: -5     // área de clic más cómoda
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Hypr.switchWorkspace(dot.wsId)
            }
        }
    }

    // Rueda del ratón: workspace anterior / siguiente
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (e) => Hypr.dispatch(e.angleDelta.y > 0 ? "workspace e-1" : "workspace e+1")
    }
}
