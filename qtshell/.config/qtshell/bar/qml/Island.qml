import QtQuick
import QtQuick.Layouts
import QtBar

// Isla redondeada semitransparente (equivalente a .workspaces / .time / .sidestuff)
Rectangle {
    id: island
    default property alias content: row.data
    property real bgAlpha: 0.8
    property int hPad: 10
    property alias spacing: row.spacing

    implicitWidth: row.implicitWidth + hPad * 2
    implicitHeight: Config.islandHeight
    width: implicitWidth
    height: implicitHeight
    radius: Config.radius
    color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, bgAlpha)

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 10
    }
}
