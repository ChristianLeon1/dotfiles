import QtQuick
import QtQuick.Layouts
import QtBar

// Sección de la sidebar: línea discontinua arriba + título "» ..."
ColumnLayout {
    id: sec
    property string title
    default property alias content: body.data
    Layout.fillWidth: true
    Layout.topMargin: 20
    spacing: 12

    // border-top: 1px dashed
    Row {
        Layout.fillWidth: true
        spacing: 4
        clip: true
        Repeater {
            model: Math.ceil(sec.width / 8)
            Rectangle { width: 4; height: 1; color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.4) }
        }
    }
    Text {
        Layout.topMargin: 2
        visible: sec.title !== ""
        text: "» " + sec.title
        color: Theme.color6
        font.family: Config.fontFamily; font.pixelSize: 13; font.bold: true
        style: Text.Raised; styleColor: "black"   // text-shadow
    }
    ColumnLayout {
        id: body
        Layout.fillWidth: true
        spacing: 8
    }
}
