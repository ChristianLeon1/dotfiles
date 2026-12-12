import QtQuick
import QtQuick.Layouts
import QtBar

// Bloque de la isla derecha: contenido en fila + hover + clics (eventbox de eww)
Item {
    id: mod
    default property alias content: row.data
    property alias spacing: row.spacing
    readonly property bool hovered: hover.hovered
    property bool clickable: false
    signal leftClicked()
    signal rightClicked()

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 8
    }

    HoverHandler {
        id: hover
        cursorShape: mod.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
    }
    TapHandler {
        enabled: mod.clickable
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onTapped: (pt, button) => button === Qt.RightButton ? mod.rightClicked() : mod.leftClicked()
    }
}
