import QtQuick
import QtQuick.Layouts
import QtBar

// Tarjeta con etiqueta, % y gráfica de línea (equivalente a core_graph de eww)
Rectangle {
    id: card
    property string label
    property real value: 0
    property int capacity: 30          // nº de muestras visibles
    property color lineColor: Theme.color2
    property int graphHeight: 40
    property var samples: []

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 16
    radius: 4
    color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.9)
    border.width: 1
    border.color: hover.hovered ? Theme.color2
                                : Qt.rgba(Theme.color8.r, Theme.color8.g, Theme.color8.b, 0.3)
    Behavior on border.color { ColorAnimation { duration: 200 } }
    HoverHandler { id: hover }

    onValueChanged: {
        const s = samples.slice(-(capacity - 1))
        s.push(Math.max(0, Math.min(100, value)))
        samples = s
        graph.requestPaint()
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 8
        spacing: 5

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: card.label
                color: Theme.color6
                font.family: Config.fontFamily; font.pixelSize: 9; font.weight: Font.Black
            }
            Item { Layout.fillWidth: true }
            Text {
                text: Math.round(card.value) + "%"
                color: Theme.foreground
                font.family: Config.fontFamily; font.pixelSize: 9
            }
        }

        Canvas {
            id: graph
            Layout.fillWidth: true
            Layout.preferredHeight: card.graphHeight
            renderStrategy: Canvas.Immediate
            onWidthChanged: requestPaint()
            Connections { target: Theme; function onChanged() { graph.requestPaint() } }

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const s = card.samples
                if (s.length < 2) return
                const step = width / (card.capacity - 1)
                const x0 = width - (s.length - 1) * step
                const y = (v) => height - 1 - (v / 100) * (height - 2)

                ctx.beginPath()
                ctx.moveTo(x0, y(s[0]))
                for (let i = 1; i < s.length; ++i) ctx.lineTo(x0 + i * step, y(s[i]))

                // relleno suave bajo la línea
                ctx.save()
                ctx.lineTo(width, height); ctx.lineTo(x0, height); ctx.closePath()
                const c = card.lineColor
                const grad = ctx.createLinearGradient(0, 0, 0, height)
                grad.addColorStop(0, Qt.rgba(c.r, c.g, c.b, 0.35))
                grad.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0.0))
                ctx.fillStyle = grad
                ctx.fill()
                ctx.restore()

                ctx.beginPath()
                ctx.moveTo(x0, y(s[0]))
                for (let i = 1; i < s.length; ++i) ctx.lineTo(x0 + i * step, y(s[i]))
                ctx.lineWidth = 2
                ctx.lineJoin = "round"; ctx.lineCap = "round"
                ctx.strokeStyle = c
                ctx.stroke()
            }
        }
    }
}
