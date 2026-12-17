import QtQuick
import QtQuick.Layouts
import QtBar

Island {
    id: clock
    property date now: new Date()
    signal clicked()
    signal rightClicked()       // abre el calendario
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
        // Próximo evento de hoy (Google Calendar)
        BarText {
            visible: GCal.nextEvent.title !== undefined
            rightPadding: 10
            color: GCal.nextEvent.minutes !== undefined && GCal.nextEvent.minutes <= 15 ? Theme.color1 : Theme.color8
            text: Icons.calendar + " " + (GCal.nextEvent.now ? "ahora" : GCal.nextEvent.time) + "  "
                  + (GCal.nextEvent.title || "")
            elide: Text.ElideRight
            Layout.maximumWidth: 260
        }
    }

    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    TapHandler {
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onTapped: (point, button) => button === Qt.RightButton ? clock.rightClicked() : clock.clicked()
    }
}
