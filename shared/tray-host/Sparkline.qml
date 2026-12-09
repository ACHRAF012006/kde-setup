import QtQuick

// Small area graph. `values` are raw numbers; scaled to `max` (or to the data if max is 0).
Item {
    id: g
    property var values: []
    property real max: 1
    property color color: Theme.accent
    property int capacity: 40
    onValuesChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const c = getContext("2d")
            c.reset()
            const v = g.values
            if (!v || v.length < 2) return
            const top = g.max > 0 ? g.max : Math.max(1, ...v) * 1.15
            const step = width / (g.capacity - 1)
            const x0 = width - (v.length - 1) * step
            const y = val => height - Math.max(0, Math.min(1, val / top)) * (height - 2) - 1
            c.beginPath()
            c.moveTo(x0, y(v[0]))
            for (let i = 1; i < v.length; i++) c.lineTo(x0 + i * step, y(v[i]))
            c.lineWidth = 2
            c.lineJoin = "round"
            c.strokeStyle = g.color
            c.stroke()
            c.lineTo(width, height); c.lineTo(x0, height); c.closePath()
            const grad = c.createLinearGradient(0, 0, 0, height)
            grad.addColorStop(0, Qt.rgba(g.color.r, g.color.g, g.color.b, 0.35))
            grad.addColorStop(1, Qt.rgba(g.color.r, g.color.g, g.color.b, 0.0))
            c.fillStyle = grad
            c.fill()
        }
    }
}
