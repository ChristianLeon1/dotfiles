import QtQuick
import QtQuick.Layouts
import QtBar

// Isla derecha: red, bluetooth, mando, CPU, RAM, disco, batería y energía.
// Red, bluetooth y mando muestran una tarjeta con detalles al pasar el ratón.
Island {
    id: side
    spacing: Config.sideSpacing
    hPad: 18

    component SideText: BarText { font.pixelSize: Config.sideFontSize }
    // Número con ancho mínimo fijo: la isla no se mueve cuando cambian los dígitos
    component NumText: SideText {
        property string sample: "00.0%"
        font.features: { "tnum": 1 }
        Layout.minimumWidth: metrics.advanceWidth
        TextMetrics { id: metrics; font: parent.font; text: parent.sample }
    }

    // Muestra/oculta la tarjeta de información centrada bajo un módulo
    function hoverCard(mod, kind) {
        if (mod.hovered)
            Bars.showPopup(kind, Math.round(mod.mapToItem(null, mod.width / 2, 0).x))
        else
            Bars.hidePopup()
    }

    // ---------------------------------------------------------- Red
    Module {
        id: net
        clickable: true
        onLeftClicked: Shell.run(Config.networkCmd)
        onHoveredChanged: { side.hoverCard(net, "wifi"); if (hovered) Sys.refreshNetwork() }

        SideText {
            text: Sys.ethConnected ? Icons.netLan
                : Sys.wifiSignal < 0 ? Icons.netOffline
                : Sys.wifiSignal < 26 ? Icons.netSlow
                : Sys.wifiSignal < 51 ? Icons.netOkay
                : Sys.wifiSignal < 76 ? Icons.netGood
                : Icons.netExcellent
            color: Bars.popup === "wifi" ? Theme.color1 : Theme.foreground
        }
    }

    // ---------------------------------------------------------- Bluetooth
    Module {
        id: bt
        clickable: true
        onLeftClicked: Shell.run(Config.bluetoothCmd)
        onRightClicked: { Shell.run(Config.bluetoothToggleCmd); btRefresh.restart() }
        onHoveredChanged: { side.hoverCard(bt, "bluetooth"); if (hovered) Sys.refreshBluetooth() }
        Timer { id: btRefresh; interval: 700; onTriggered: Sys.refreshBluetooth() }

        SideText {
            text: Sys.btStatus === "connected" ? Icons.btConnected
                : Sys.btStatus === "on" ? Icons.btOn : Icons.btOff
            opacity: Sys.btStatus === "off" ? 0.6 : 1
            color: Bars.popup === "bluetooth" ? Theme.color1 : Theme.foreground
        }
    }

    // ---------------------------------------------------------- Mando (solo si hay uno conectado)
    Module {
        id: pad
        visible: Sys.gamepads.length > 0
        spacing: Config.iconTextGap
        onHoveredChanged: { side.hoverCard(pad, "gamepad"); if (hovered) Sys.refreshGamepads() }
        readonly property int battery: Sys.gamepads.length ? Sys.gamepads[0].battery : -1

        SideText {
            text: Icons.gamepad
            color: Bars.popup === "gamepad" ? Theme.color1 : Theme.foreground
        }
        SideText {
            visible: pad.battery >= 0
            text: pad.battery + "%"
            color: pad.battery >= 0 && pad.battery < 15 ? Config.urgentColor : Theme.foreground
        }
        SideText {   // varios mandos: contador
            visible: Sys.gamepads.length > 1
            text: "×" + Sys.gamepads.length
            font.pixelSize: Config.sideFontSize - 4
        }
    }

    // ---------------------------------------------------------- CPU
    Module {
        spacing: Config.iconTextGap
        SideText { text: Icons.cpu }
        NumText { text: Sys.cpu.toFixed(1) + "%" }
        Item { implicitWidth: Config.sideSpacing - 2 * Config.iconTextGap }
        SideText { text: Icons.temp }
        NumText { text: Sys.cpuTemp + "°C"; sample: "00°C" }
    }

    // ---------------------------------------------------------- RAM
    Module {
        id: ram
        spacing: Config.iconTextGap
        SideText { text: Icons.ram }
        NumText { text: Sys.ramPerc.toFixed(1) + "%" }
        Revealer {
            reveal: ram.hovered
            SideText {
                leftPadding: 4
                text: (Sys.ramUsedMiB / 1024).toFixed(2) + "/" + (Sys.ramTotalMiB / 1024).toFixed(2) + " GiB"
            }
        }
    }

    // ---------------------------------------------------------- Disco
    Module {
        id: disk
        spacing: Config.iconTextGap
        SideText { text: Icons.disk }
        SideText { text: Sys.diskPerc }
        Revealer {
            reveal: disk.hovered
            SideText { leftPadding: 4; text: "/: " + Sys.diskUsed + "/" + Sys.diskTotal }
        }
    }

    // ---------------------------------------------------------- Batería
    Module {
        id: bat
        visible: Sys.hasBattery
        spacing: Config.iconTextGap
        readonly property color fg: Sys.batStatus !== "Charging" && Sys.batCapacity < 15 ? Config.urgentColor : Theme.foreground
        SideText {
            text: Sys.batStatus === "Charging" ? Icons.batCharge
                : Icons.batLevels[Math.max(0, Math.min(9, Math.floor(Sys.batCapacity / 10)))]
            color: bat.fg
        }
        SideText { text: Sys.batCapacity + "%"; color: bat.fg }
        Revealer {
            reveal: bat.hovered
            SideText { leftPadding: 4; text: Sys.batTime }
        }
    }

    // ---------------------------------------------------------- Energía
    Module {
        id: power
        spacing: 0

        component PowerButton: Rectangle {
            id: pb
            property string icon
            property string cmd
            property color fg: Theme.foreground
            implicitWidth: lbl.implicitWidth + 20
            implicitHeight: lbl.implicitHeight + 10
            Layout.leftMargin: 2; Layout.rightMargin: 2
            radius: 15
            color: ma.containsMouse ? Qt.rgba(Theme.color6.r, Theme.color6.g, Theme.color6.b, 0.2) : "transparent"
            Behavior on color { ColorAnimation { duration: 200 } }
            SideText { id: lbl; anchors.centerIn: parent; text: pb.icon; color: pb.fg }
            MouseArea {
                id: ma; anchors.fill: parent; hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Shell.run(pb.cmd)
            }
        }

        SideText { text: "|"; rightPadding: 4; opacity: 0.6 }
        Revealer {
            reveal: power.hovered
            fromRight: true
            PowerButton { icon: Icons.suspend; cmd: Config.suspendCmd }
            PowerButton { icon: Icons.hibernate; cmd: Config.hibernateCmd }
            PowerButton { icon: Icons.logout; cmd: Config.logoutCmd }
            PowerButton { icon: Icons.reboot; cmd: Config.rebootCmd }
        }
        PowerButton { icon: Icons.shutdown; cmd: Config.shutdownCmd; fg: Theme.color1 }
    }
}
