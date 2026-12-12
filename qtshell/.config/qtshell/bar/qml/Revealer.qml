import QtQuick
import QtQuick.Layouts
import QtBar

// Equivalente al (revealer :transition "slideleft"/"slideright") de eww
Item {
    id: root
    default property alias content: inner.data
    property bool reveal: false
    property bool fromRight: false   // true = "slideright"
    property alias spacing: inner.spacing

    clip: true
    implicitHeight: inner.implicitHeight
    implicitWidth: reveal ? inner.implicitWidth : 0
    visible: implicitWidth > 0.5
    Layout.alignment: Qt.AlignVCenter

    Behavior on implicitWidth {
        NumberAnimation { duration: Config.revealDuration; easing.type: Easing.OutCubic }
    }

    RowLayout {
        id: inner
        spacing: 0
        anchors.verticalCenter: parent.verticalCenter
        x: root.fromRight ? root.width - implicitWidth : 0
    }
}
