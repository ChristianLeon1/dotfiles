import QtQuick
import QtQuick.Layouts
import QtBar

Island {
    bgAlpha: 0.2
    hPad: 15

    readonly property var info: {
        const cls = Hypr.activeClass
        if (!cls) return [Icons.desktop, "Escritorio"]
        const low = cls.toLowerCase()
        for (const a of Icons.apps)
            if (low.indexOf(a[0]) >= 0) return [a[1], a[2]]
        return [Icons.appDefault, cls.charAt(0).toUpperCase() + cls.slice(1)]
    }

    BarText {
        text: info[0] + "      " + info[1]
        font.bold: true
        font.pixelSize: Config.fontSize
        elide: Text.ElideRight
        Layout.maximumWidth: 400
    }
}
