import QtQuick

// Área de clic (izq./der./central) con cursor de mano. Expone `hovered`.
MouseArea {
    signal leftClicked()
    signal rightClicked()
    signal middleClicked()
    readonly property alias hovered: hover.hovered

    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    cursorShape: Qt.PointingHandCursor
    onClicked: (m) => {
        if (m.button === Qt.LeftButton) leftClicked()
        else if (m.button === Qt.RightButton) rightClicked()
        else middleClicked()
    }
    HoverHandler { id: hover }
}
