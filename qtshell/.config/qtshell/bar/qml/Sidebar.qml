import QtQuick
import QtQuick.Layouts
import QtBar

// Sidebar (antes eww_sidebar / eww_sidebar_2): reloj, CPU por núcleo, memoria y GPUs.
Window {
    id: side
    required property string screenName
    // BarManager lee estas tres para dimensionar y colocar la capa
    readonly property real widthRatio: Config.sidebarWidth
    readonly property real heightRatio: Config.sidebarHeight
    readonly property int screenMargin: Config.sidebarMargin

    visible: false
    color: "transparent"

    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: side.now = new Date() }

    function roman(n) {
        const t = [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]
        let r = ""
        for (const [v, s] of t) while (n >= v) { r += s; n -= v }
        return r
    }
    readonly property int cpuSamples: Config.graphSeconds      // CPU: 1 muestra/s
    readonly property int gpuSamples: Config.graphSeconds / 2  // GPU: 1 muestra/2 s
    // Pantallas bajas (p. ej. 1600x900): gráficas más bajas para que todo quepa
    readonly property int graphHeight: height < 850 ? 22 : 40

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.4)
        topLeftRadius: 15; bottomLeftRadius: 15
        topRightRadius: 0; bottomRightRadius: 0

        Rectangle {   // border-right: 2px solid color8
            anchors.right: parent.right
            width: 2; height: parent.height
            color: Theme.color8
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: 20
            contentHeight: content.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: content
                width: parent.width
                spacing: 0

                // ---------------- Cabecera
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: side.now.toLocaleDateString(Qt.locale(), "dd MMM yyyy")
                    color: Theme.color6
                    font.family: Config.fontFamily; font.pixelSize: 14; font.bold: true
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 5
                    text: Qt.formatTime(side.now, "HH:mm:ss")
                    color: Theme.foreground
                    font.family: Config.fontFamily; font.pixelSize: 42; font.weight: Font.ExtraBold
                    font.features: { "tnum": 1 }
                }

                // ---------------- CPU
                Section {
                    title: "CPU  " + Math.round(Sys.cpu) + "%"
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        rowSpacing: 8
                        columnSpacing: 4
                        uniformCellWidths: true
                        Repeater {
                            model: Sys.cores.length
                            CoreGraph {
                                required property int index
                                label: side.roman(index + 1)
                                value: Sys.cores[index] ?? 0
                                capacity: side.cpuSamples
                                graphHeight: side.graphHeight
                            }
                        }
                    }
                }

                // ---------------- Memoria
                Section {
                    title: "MEMORY"
                    Rectangle {   // progress
                        Layout.fillWidth: true
                        implicitHeight: 8
                        radius: 4
                        color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.4)
                        border.width: 1
                        border.color: Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.1)
                        Rectangle {
                            width: parent.width * Sys.ramPerc / 100
                            height: parent.height
                            radius: 4
                            color: Theme.color4
                            Behavior on width { NumberAnimation { duration: 400 } }
                        }
                    }
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: (Sys.ramUsedMiB / 1024).toFixed(2) + "GiB / " + (Sys.ramTotalMiB / 1024).toFixed(2) + "GiB"
                        color: Theme.color7
                        font.family: Config.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                    }
                }

                // ---------------- GPUs (dedicada primero, como gpu_info.sh)
                Section {
                    visible: Sys.gpus.length > 0
                    spacing: 12

                    Repeater {
                        model: Sys.gpus.length
                        ColumnLayout {
                            id: gpuBox
                            required property int index
                            // índice invertido: la dedicada (última) va primero
                            readonly property var g: Sys.gpus[Sys.gpus.length - 1 - index]
                            readonly property string name: g.dedicated
                                ? (Config.gpuNameDedicated || g.name)
                                : (Config.gpuNameIntegrated || g.name)
                            Layout.fillWidth: true
                            Layout.topMargin: index > 0 ? 15 : 0
                            spacing: 8

                            Text {
                                text: "» " + gpuBox.name + (gpuBox.g.suspended ? "  (suspendida)"
                                                     : gpuBox.g.temp >= 0 ? "  (" + gpuBox.g.temp + "°C)" : "")
                                color: Theme.color6
                                font.family: Config.fontFamily; font.pixelSize: 13; font.bold: true
                                style: Text.Raised; styleColor: "black"
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                uniformCellSizes: true
                                CoreGraph { label: "CORE"; value: gpuBox.g.usage; capacity: side.gpuSamples; lineColor: Theme.color1; graphHeight: side.graphHeight }
                                CoreGraph {
                                    label: "VRAM"; capacity: side.gpuSamples; lineColor: Theme.color1
                                    graphHeight: side.graphHeight
                                    value: gpuBox.g.memTotal > 0 ? gpuBox.g.memUsed * 100 / gpuBox.g.memTotal : 0
                                }
                            }
                            Text {
                                Layout.alignment: Qt.AlignRight
                                text: gpuBox.g.memUsed + "MB / " + gpuBox.g.memTotal + "MB"
                                color: Theme.color7
                                font.family: Config.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                            }
                        }
                    }
                }
            }
        }
    }
}
