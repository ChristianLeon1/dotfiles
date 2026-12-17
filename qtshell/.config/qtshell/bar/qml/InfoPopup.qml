import QtQuick
import QtQuick.Layouts
import QtBar

// Tarjeta que aparece DEBAJO de un icono de la isla derecha al pasar el ratón:
// red (wifi/ethernet), bluetooth, mandos, RAM o disco. BarManager la coloca centrada bajo
// el icono y la oculta poco después de que el ratón salga del icono y de ella.
Window {
    id: popup
    required property string screenName
    readonly property int gapTop: 6
    readonly property string kind: Bars.popup

    visible: false
    color: "transparent"
    width: 330
    height: card.implicitHeight

    function fmtRate(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/s"
        if (bps >= 1024) return (bps / 1024).toFixed(0) + " KB/s"
        return Math.round(bps) + " B/s"
    }
    function gib(mib) { return (mib / 1024).toFixed(2) + " GiB" }
    function levelColor(p) { return p >= 90 ? Config.urgentColor : p >= 75 ? Theme.color3 : Theme.color2 }
    function quality(s) {
        return s >= 75 ? "Excelente" : s >= 50 ? "Buena" : s >= 25 ? "Regular" : "Débil"
    }
    function btKind(icon) {
        if (!icon) return "Dispositivo"
        if (icon.indexOf("headset") >= 0 || icon.indexOf("headphone") >= 0) return "Audífonos"
        if (icon.indexOf("audio") >= 0) return "Audio"
        if (icon.indexOf("gaming") >= 0) return "Control"
        if (icon.indexOf("keyboard") >= 0) return "Teclado"
        if (icon.indexOf("mouse") >= 0) return "Ratón"
        if (icon.indexOf("phone") >= 0) return "Teléfono"
        return icon
    }

    // ------------------------------------------------------------ piezas
    component Label: BarText { font.pixelSize: 12; color: Theme.color8 }
    component Value: BarText {
        font.pixelSize: 12
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideMiddle
    }
    component InfoRow: RowLayout {
        property string label
        property string value
        visible: value !== "" && value !== "undefined"
        Layout.fillWidth: true
        spacing: 12
        Label { text: parent.label }
        Value { text: parent.value }
    }
    component Header: RowLayout {
        property string icon
        property string title
        property string subtitle
        property color iconColor: Theme.color1
        Layout.fillWidth: true
        spacing: 10
        BarText { text: parent.icon; font.pixelSize: 24; color: parent.iconColor }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            BarText { text: parent.parent.title; font.pixelSize: 15; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
            Label { text: parent.parent.subtitle; visible: text !== "" }
        }
    }
    component Meter: Rectangle {   // barra de nivel (señal / batería)
        property real value: 0     // 0..100
        property color fill: Theme.color1
        Layout.fillWidth: true
        implicitHeight: 6
        radius: 3
        color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.3)
        Rectangle {
            width: parent.width * Math.max(0, Math.min(100, parent.value)) / 100
            height: parent.height
            radius: 3
            color: parent.fill
            Behavior on width { NumberAnimation { duration: 250 } }
        }
    }
    component Divider: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.color8; opacity: 0.3 }
    component Hint: Label { font.pixelSize: 11; opacity: 0.8 }

    // ------------------------------------------------------------ tarjeta
    Rectangle {
        id: card
        width: parent.width
        implicitHeight: content.implicitHeight + 32
        radius: 15
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.96)
        border.width: 2
        border.color: Theme.color4

        HoverHandler { onHoveredChanged: Bars.holdPopup(hovered) }

        Loader {
            id: content
            x: 16; y: 16
            width: parent.width - 32
            sourceComponent: popup.kind === "wifi" ? netCard
                           : popup.kind === "bluetooth" ? btCard
                           : popup.kind === "gamepad" ? padCard
                           : popup.kind === "ram" ? ramCard
                           : popup.kind === "disk" ? diskCard : null
        }
    }

    // ------------------------------------------------------------ red
    Component {
        id: netCard
        ColumnLayout {
            readonly property var n: Sys.netInfo
            readonly property bool wifi: n.type === "wifi"
            readonly property bool eth: n.type === "ethernet"
            spacing: 8

            Header {
                icon: eth ? Icons.netLan : !wifi ? Icons.netOffline
                    : Sys.wifiSignal < 26 ? Icons.netSlow : Sys.wifiSignal < 51 ? Icons.netOkay
                    : Sys.wifiSignal < 76 ? Icons.netGood : Icons.netExcellent
                title: eth ? "Ethernet" : wifi ? n.ssid : "Sin conexión"
                subtitle: eth ? (n.connection || "") : wifi ? "Wi-Fi · " + (n.band || "") : "No hay red activa"
                iconColor: wifi || eth ? Theme.color1 : Theme.color8
            }

            // calidad de señal
            ColumnLayout {
                visible: wifi
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "Calidad" }
                    Value { text: quality(Sys.wifiSignal) + " · " + Sys.wifiSignal + "%" }
                }
                Meter {
                    value: Sys.wifiSignal
                    fill: Sys.wifiSignal >= 50 ? Theme.color2 : Sys.wifiSignal >= 25 ? Theme.color3 : Config.urgentColor
                }
            }

            // tráfico en vivo
            RowLayout {
                visible: wifi || eth
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [["↓", Sys.netRx, "Bajada"], ["↑", Sys.netTx, "Subida"]]
                    Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: 10
                        color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.18)
                        Column {
                            anchors.centerIn: parent
                            BarText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData[0] + " " + fmtRate(modelData[1])
                                font.pixelSize: 14; font.bold: true
                                font.features: { "tnum": 1 }
                            }
                            Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData[2]; font.pixelSize: 10 }
                        }
                    }
                }
            }

            Divider { visible: wifi || eth }
            InfoRow { label: "Velocidad de enlace"; value: eth ? (n.ethSpeed || "") : (n.rate || "") }
            InfoRow { label: "Frecuencia"; value: wifi ? (n.freq || "") + (n.channel ? " · canal " + n.channel : "") : "" }
            InfoRow { label: "Seguridad"; value: wifi ? (n.security || "") : "" }
            InfoRow { label: "Dirección IP"; value: n.ip || "" }
            InfoRow { label: "Puerta de enlace"; value: n.gateway || "" }
            InfoRow { label: "DNS"; value: n.dns || "" }
            InfoRow { label: "Interfaz"; value: n.iface || "" }
            InfoRow { label: "BSSID"; value: wifi ? (n.bssid || "") : "" }
            Divider {}
            Hint { text: "Clic: administrar redes" }
        }
    }

    // ------------------------------------------------------------ bluetooth
    Component {
        id: btCard
        ColumnLayout {
            readonly property var a: Sys.btAdapter
            spacing: 8

            Header {
                icon: Sys.btStatus === "connected" ? Icons.btConnected : Sys.btStatus === "on" ? Icons.btOn : Icons.btOff
                title: "Bluetooth"
                subtitle: (Sys.btStatus === "off" ? "Apagado" : Sys.btStatus === "connected"
                           ? Sys.btDevices.length + (Sys.btDevices.length === 1 ? " dispositivo conectado" : " dispositivos conectados")
                           : "Encendido · sin conexiones")
                          + (a.name ? " · " + a.name : "")
                iconColor: Sys.btStatus === "off" ? Theme.color8 : Theme.color1
            }

            Repeater {
                model: Sys.btDevices
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: dev.implicitHeight + 20
                    radius: 10
                    color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.18)
                    ColumnLayout {
                        id: dev
                        x: 12; y: 10
                        width: parent.width - 24
                        spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            BarText { text: modelData.name; font.pixelSize: 13; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
                            Label { text: btKind(modelData.icon) }
                        }
                        RowLayout {
                            visible: modelData.battery >= 0
                            Layout.fillWidth: true
                            spacing: 8
                            Label { text: "Batería" }
                            Meter {
                                value: modelData.battery
                                fill: modelData.battery < 20 ? Config.urgentColor : Theme.color2
                            }
                            BarText { text: modelData.battery + "%"; font.pixelSize: 12; font.bold: true }
                        }
                        InfoRow { label: "Dirección"; value: modelData.address }
                        InfoRow {
                            label: "Estado"
                            value: (modelData.paired ? "Emparejado" : "No emparejado") + (modelData.trusted ? " · de confianza" : "")
                        }
                    }
                }
            }
            InfoRow { label: "Adaptador"; value: a.address || "" }
            InfoRow { label: "Visible"; value: a.powered ? (a.discoverable ? "Sí" : "No") : "" }
            Divider {}
            Hint { text: "Clic: dispositivos · Clic derecho: encender/apagar" }
        }
    }

    // ------------------------------------------------------------ mandos
    Component {
        id: padCard
        ColumnLayout {
            spacing: 8

            Header {
                icon: Icons.gamepad
                title: Sys.gamepads.length === 1 ? "Control conectado" : Sys.gamepads.length + " controles conectados"
                subtitle: Sys.gamepads.length ? Sys.gamepads[0].connection : ""
            }

            Repeater {
                model: Sys.gamepads
                Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: pad.implicitHeight + 20
                    radius: 10
                    color: Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.18)
                    ColumnLayout {
                        id: pad
                        x: 12; y: 10
                        width: parent.width - 24
                        spacing: 5
                        BarText { text: modelData.name; font.pixelSize: 13; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
                        RowLayout {
                            visible: modelData.battery >= 0
                            Layout.fillWidth: true
                            spacing: 8
                            Label { text: "Batería" }
                            Meter {
                                value: modelData.battery
                                fill: modelData.battery < 20 ? Config.urgentColor : Theme.color2
                            }
                            BarText { text: modelData.battery + "%"; font.pixelSize: 12; font.bold: true }
                        }
                        InfoRow {
                            label: "Estado batería"
                            value: ({ "Discharging": "Descargando", "Charging": "Cargando", "Full": "Completa",
                                      "Not charging": "Sin cargar", "Unknown": "" })[modelData.batteryStatus] ?? modelData.batteryStatus
                        }
                        InfoRow {
                            label: "Batería"
                            value: modelData.battery < 0 && modelData.batteryStatus === "" ? "No la reporta el receptor" : ""
                        }
                        // Si emula otro mando (p. ej. GameSir como DualShock 4) la "marca" USB es la emulada
                        readonly property bool emulated: modelData.mode !== "" && modelData.vendorId.toLowerCase() !== "3537"
                        InfoRow { label: "Marca"; value: parent.emulated ? "" : modelData.vendorName }
                        InfoRow {
                            label: "Se identifica como"
                            value: modelData.mode === "" ? ""
                                 : parent.emulated ? (modelData.vendorName + " " + modelData.mode).trim() : modelData.mode
                        }
                        InfoRow { label: "Conexión"; value: modelData.connection }
                        InfoRow { label: "Dock / receptor"; value: modelData.usbProduct !== modelData.name ? modelData.usbProduct : "" }
                        InfoRow { label: "ID USB"; value: modelData.vendorId + ":" + modelData.productId }
                        InfoRow { label: "Controlador"; value: modelData.driver }
                        InfoRow { label: "Dirección"; value: modelData.address }
                        InfoRow { label: "Dispositivo"; value: "/dev/input/" + modelData.event }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------ RAM
    Component {
        id: ramCard
        ColumnLayout {
            readonly property var r: Sys.ramInfo
            readonly property real swapPerc: r.swapTotalMiB > 0 ? r.swapUsedMiB * 100 / r.swapTotalMiB : 0
            spacing: 8

            Header {
                icon: Icons.ram
                title: "Memoria"
                subtitle: gib(Sys.ramUsedMiB) + " de " + gib(Sys.ramTotalMiB) + " en uso"
                iconColor: levelColor(Sys.ramPerc)
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "RAM" }
                    Value { text: Sys.ramPerc.toFixed(1) + "%"; font.features: { "tnum": 1 } }
                }
                Meter { value: Sys.ramPerc; fill: levelColor(Sys.ramPerc) }
            }
            ColumnLayout {
                visible: (r.swapTotalMiB || 0) > 0
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "Swap" }
                    Value { text: gib(r.swapUsedMiB || 0) + " / " + gib(r.swapTotalMiB || 0); font.features: { "tnum": 1 } }
                }
                Meter { value: swapPerc; fill: levelColor(swapPerc) }
            }
            Divider {}
            InfoRow { label: "Disponible"; value: r.availMiB !== undefined ? gib(r.availMiB) : "" }
            InfoRow { label: "En caché"; value: r.cachedMiB !== undefined ? gib(r.cachedMiB) : "" }
            InfoRow { label: "Búferes"; value: r.buffersMiB !== undefined ? gib(r.buffersMiB) : "" }
            InfoRow { label: "Compartida"; value: r.sharedMiB !== undefined ? gib(r.sharedMiB) : "" }
        }
    }

    // ------------------------------------------------------------ disco
    Component {
        id: diskCard
        ColumnLayout {
            readonly property var d: Sys.diskInfo
            readonly property real perc: d.perc || 0
            spacing: 8

            Header {
                icon: Icons.disk
                title: "Disco"
                subtitle: (d.mount || "/") + " · " + Sys.diskUsed + " de " + Sys.diskTotal + " en uso"
                iconColor: levelColor(perc)
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Label { text: "Uso" }
                    Value { text: Sys.diskPerc; font.features: { "tnum": 1 } }
                }
                Meter { value: perc; fill: levelColor(perc) }
            }
            Divider {}
            InfoRow { label: "Libre"; value: d.avail || "" }
            InfoRow { label: "Usado"; value: Sys.diskUsed }
            InfoRow { label: "Total"; value: Sys.diskTotal }
            InfoRow { label: "Sistema de archivos"; value: d.fsType || "" }
            InfoRow { label: "Dispositivo"; value: d.device || "" }
        }
    }
}
