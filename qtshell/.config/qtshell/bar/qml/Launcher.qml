import QtQuick
import QtBar

Island {
    bgAlpha: 1.0
    hPad: 14

    BarText {
        text: Icons.launcher
        font.pixelSize: 20
        color: click.hovered ? Theme.color6 : Theme.color1
        topPadding: 2
        Behavior on color { ColorAnimation { duration: 200 } }
        Clickable { id: click; onLeftClicked: Shell.run(Config.launcherCmd) }
    }
}
