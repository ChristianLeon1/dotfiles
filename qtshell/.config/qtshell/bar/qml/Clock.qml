import QtQuick
import QtBar

Island {
    id: clock
    property date now: new Date()
    signal clicked()
    // Ancho sin la fecha desplegada: el panel del pomodoro se alinea con esto
    readonly property real collapsedWidth: timeText.implicitWidth + hPad * 2
    spacing: 0
    hPad: 10

    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: clock.now = new Date()
    }

    BarText {
        id: timeText
        leftPadding: 10; rightPadding: 10
        text: Qt.formatTime(clock.now, "HH:mm:ss")
        font.features: { "tnum": 1 }
    }
    Revealer {
        reveal: hover.hovered
        BarText {
            rightPadding: 10
            text: clock.now.toLocaleDateString(Qt.locale(), "ddd dd MMM yyyy")
        }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler { onTapped: clock.clicked() }
}
