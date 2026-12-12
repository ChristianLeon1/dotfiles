import QtQuick
import QtBar

// Barra secundaria: Spotify (clic: play/pausa, clic derecho: siguiente)
Island {
    hPad: 15
    BarText {
        text: Icons.spotify + "  " + Media.text
        color: Theme.color2
        font.pixelSize: Config.fontSize + 1
        TapHandler {
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onTapped: (pt, button) => button === Qt.RightButton ? Media.next() : Media.playPause()
        }
        HoverHandler { cursorShape: Media.available ? Qt.PointingHandCursor : Qt.ArrowCursor }
    }
}
