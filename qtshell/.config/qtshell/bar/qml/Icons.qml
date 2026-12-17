pragma Singleton
import QtQuick

// Iconos Nerd Font (mismos códigos que la configuración de eww)
QtObject {
    function g(cp) { return String.fromCodePoint(cp) }

    readonly property string launcher: g(0xF30A)   // Fedora
    readonly property string desktop: g(0xF108)
    readonly property string appDefault: g(0xF2D0)
    readonly property string terminal: g(0xF489)
    readonly property string browser: g(0xF268)
    readonly property string folder: g(0xF07C)
    readonly property string code: g(0xF0A1E)
    readonly property string spotify: g(0xF1BC)
    readonly property string discord: g(0xF1FF)
    readonly property string textFile: g(0xF15C)
    readonly property string pdf: g(0xF1C1)

    readonly property string netOffline: g(0xF092D)
    readonly property string netExcellent: g(0xF0928)
    readonly property string netGood: g(0xF0925)
    readonly property string netOkay: g(0xF0922)
    readonly property string netSlow: g(0xF091F)
    readonly property string netLan: g(0xF0317)

    readonly property string btConnected: g(0xF00B1)
    readonly property string btOn: g(0xF00AF)
    readonly property string btOff: g(0xF00B2)

    readonly property string cpu: g(0xF035B)
    readonly property string temp: g(0xF2C9)
    readonly property string ram: g(0xF16DF)
    readonly property string disk: g(0xF0A0)
    readonly property string gpuInt: g(0xEC19)
    readonly property string gpuDed: g(0xF08AE)
    readonly property string gamepad: g(0xF0297)

    readonly property string batCharge: g(0xF0084)
    // índice = capacidad / 10  (0 → <10 %, 9 → ≥90 %, 10 → lleno)
    readonly property var batLevels: [g(0xF10CD), g(0xF007B), g(0xF007C), g(0xF007D), g(0xF007E),
                                      g(0xF007F), g(0xF0080), g(0xF0081), g(0xF0082), g(0xF0079)]

    readonly property string pomoWork: g(0xF051B)   // timer
    readonly property string pomoBreak: g(0xF0176)  // café
    readonly property string play: g(0xF040A)
    readonly property string pause: g(0xF03E4)
    readonly property string stop: g(0xF04DB)
    readonly property string skip: g(0xF04AD)
    readonly property string history: g(0xF02DA)
    readonly property string check: g(0xF012C)
    readonly property string cross: g(0xF0156)
    readonly property string fire: g(0xF0238)
    readonly property string wallpaper: g(0xF0E09)
    // calendario
    readonly property string calendar: g(0xF00ED)
    readonly property string calendarToday: g(0xF00F6)
    readonly property string bell: g(0xF009A)
    readonly property string google: g(0xF02AD)
    readonly property string sync: g(0xF04E6)
    readonly property string trash: g(0xF01B4)
    readonly property string openExt: g(0xF03CC)
    readonly property string marker: g(0xF034E)
    readonly property string clockOutline: g(0xF0150)
    readonly property string chevLeft: g(0xF0141)
    readonly property string chevRight: g(0xF0142)
    readonly property string circle: g(0xF0130)
    readonly property string checkCircle: g(0xF05E1)
    readonly property string plus: g(0xF0415)
    readonly property string unlink: g(0xF0338)
    readonly property string globe: g(0xF01E7)
    readonly property string repeat: g(0xF0456)
    readonly property string people: g(0xF0849)
    readonly property string video: g(0xF0567)
    readonly property string palette: g(0xF03D8)
    readonly property string notes: g(0xF0262)
    readonly property string attach: g(0xF0066)
    readonly property string lock: g(0xF033E)

    readonly property string shutdown: g(0x23FB)
    readonly property string reboot: g(0xF0453)
    readonly property string logout: g(0xF0FC5)
    readonly property string suspend: g(0xF03E6)
    readonly property string hibernate: g(0xF0717)

    // clase de ventana (subcadena, minúsculas) -> [icono, nombre]
    readonly property var apps: [
        ["kitty", terminal, "Kitty"],
        ["alacritty", terminal, "Alacritty"],
        ["wezterm", terminal, "WezTerm"],
        ["firefox", browser, "Firefox"],
        ["brave", browser, "Brave"],
        ["chrom", browser, "Chrome"],
        ["thunar", folder, "Thunar"],
        ["nautilus", folder, "Nautilus"],
        ["dolphin", folder, "Dolphin"],
        ["code", code, "VS Code"],
        ["spotify", spotify, "Spotify"],
        ["discord", discord, "Discord"],
        ["gedit", textFile, "Gedit"],
        ["nano", textFile, "Nano"],
        ["vim", textFile, "Neovim"],
        ["zathura", pdf, "Zathura"],
        ["pdf", pdf, "Zathura"]
    ]
}
