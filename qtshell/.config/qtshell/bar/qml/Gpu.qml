import QtQuick
import QtBar

// Barra secundaria: GPU integrada y dedicada (AMD, sysfs)
Island {
    hPad: 15
    visible: Sys.gpus.length > 0
    spacing: 18

    Repeater {
        model: Sys.gpus
        delegate: BarText {
            required property var modelData
            color: Theme.color5
            font.pixelSize: Config.fontSize + 1
            text: (modelData.dedicated ? Icons.gpuDed : Icons.gpuInt) + "  "
                  + (modelData.suspended ? "suspendida"
                     : (modelData.temp >= 0 ? modelData.temp + "°C" : "--") + "   " + modelData.usage + "%")
            opacity: modelData.suspended ? 0.6 : 1
        }
    }
}
