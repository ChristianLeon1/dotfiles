pragma Singleton
import QtQuick
import QtBar

// ============================================================
//  CONFIGURACIÓN DE QTBAR  (se aplica al reiniciar: pkill -x qtbar; qtbar &)
// ============================================================
QtObject {
    // --- Monitores ------------------------------------------------------
    // La barra completa va en este monitor; el resto recibe la barra secundaria
    // (workspaces + Spotify + GPU). Si no está conectado, la primera pantalla
    // pasa a ser la principal (p. ej. portátil cerrado con solo HDMI).
    readonly property string primaryMonitor: "eDP-1"

    // --- Geometría -----------------------------------------------------
    readonly property int islandHeight: 36
    readonly property int marginTop: 9
    readonly property int marginSide: 10
    readonly property int spacing: 10
    readonly property int radius: 15
    readonly property int revealDuration: 350

    // --- Tipografía ----------------------------------------------------
    readonly property string fontFamily: "Adwaita Sans"
    readonly property string iconFamily: "AdwaitaMono Nerd Font Propo"
    readonly property int fontSize: 16        // texto normal
    readonly property int sideFontSize: 19    // isla derecha ("font-size: large")
    readonly property int sideSpacing: 20     // separación entre módulos de la isla derecha
    readonly property int iconTextGap: 5      // px entre un icono y su texto
    readonly property string iconGap: " "     // (solo para textos sueltos)

    // --- Workspaces ----------------------------------------------------
    readonly property int workspaceCount: 10
    readonly property int workspaceDot: 18
    readonly property color urgentColor: "#D11F00"

    // --- Comandos ------------------------------------------------------
    readonly property string launcherCmd: "~/.config/hypr/scripts/launcher.sh"
    readonly property string wallpaperCmd: "~/.config/qtshell/wallpaper/qtwall"
    readonly property string networkCmd: "networkmanager_dmenu"
    readonly property string bluetoothCmd: "rofi-bluetooth"
    readonly property string bluetoothToggleCmd: "rfkill toggle bluetooth"

    readonly property string shutdownCmd: "systemctl poweroff"
    readonly property string rebootCmd: "systemctl reboot"
    readonly property string logoutCmd: "~/.config/hypr/scripts/hyprcompat dispatch exit"
    readonly property string suspendCmd: "systemctl suspend"
    readonly property string hibernateCmd: "systemctl hibernate"

    // --- Pomodoro (clic en el reloj) ---------------------------------
    readonly property int pomodoroWork: 25        // minutos
    readonly property int pomodoroBreak: 5
    readonly property int pomodoroLongBreak: 15
    readonly property int pomodoroPanelWidth: 300 // ancho del registro de sesiones
    readonly property int pomodoroSessions: 3     // sesiones antes del descanso largo
    readonly property string pomodoroSound: "paplay /usr/share/sounds/freedesktop/stereo/complete.oga"

    // --- Calendario (clic derecho en el reloj) ------------------------
    // Credenciales OAuth: ~/.config/qtshell/google_client.json (ver README)
    readonly property int calendarWidth: 820
    readonly property int calendarHeight: 580
    readonly property int calendarSyncMinutes: 5    // cada cuánto se sincroniza con Google
    readonly property int calendarDefaultReminder: 10 // aviso de los eventos nuevos (min antes, -1 = el del calendario)
    readonly property int calendarTaskHour: 9       // hora del aviso de los recordatorios (Google Tasks)
    readonly property string calendarSound: "paplay /usr/share/sounds/freedesktop/stereo/message-new-instant.oga"

    // --- Sidebar ------------------------------------------------------
    // Va en la pantalla secundaria si hay 2+, si no en la principal.
    readonly property bool sidebarEnabled: true
    readonly property real sidebarWidth: 0.25     // fracción del ancho de pantalla
    readonly property real sidebarHeight: 0.85
    readonly property int sidebarMargin: 10
    readonly property int graphSeconds: 30        // ventana de tiempo de las gráficas
    // Nombres a mostrar de las GPU ("" = automático desde pci.ids)
    readonly property string gpuNameIntegrated: ""
    readonly property string gpuNameDedicated: ""

    Component.onCompleted: {
        Pomodoro.workTime = pomodoroWork * 60
        Pomodoro.breakTime = pomodoroBreak * 60
        Pomodoro.longBreakTime = pomodoroLongBreak * 60
        Pomodoro.sessionsTarget = pomodoroSessions
        Pomodoro.soundCmd = pomodoroSound
        GCal.syncMinutes = calendarSyncMinutes
        GCal.defaultReminder = calendarDefaultReminder
        GCal.taskHour = calendarTaskHour
        GCal.soundCmd = calendarSound
    }
}
