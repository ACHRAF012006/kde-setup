import QtQuick

// Circular gauge, 0..1, with text in the middle
Item {
    id: ring
    property real value: 0
    property color color: Theme.accent
    property real thickness: 7
    property string label: ""
    property string sublabel: ""
    property real shown: value
    Behavior on shown { NumberAnimation { duration: Theme.anim * 2; easing.type: Easing.OutCubic } }
    onShownChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()

    implicitWidth: 84
    implicitHeight: 84

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const c = getContext("2d")
            c.reset()
            const r = Math.min(width, height) / 2 - ring.thickness / 2
            const start = Math.PI * 0.75, sweep = Math.PI * 1.5
            c.lineCap = "round"
            c.lineWidth = ring.thickness
            c.strokeStyle = Theme.track
            c.beginPath(); c.arc(width / 2, height / 2, r, start, start + sweep); c.stroke()
            const v = Math.max(0, Math.min(1, ring.shown))
            if (v > 0.005) {
                c.strokeStyle = ring.color
                c.beginPath(); c.arc(width / 2, height / 2, r, start, start + sweep * v); c.stroke()
            }
        }
    }
    Column {
        anchors.centerIn: parent
        spacing: -2
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            text: ring.label
            font.family: Theme.mono
            font.pixelSize: Math.round(ring.width * 0.2)
            font.weight: Font.DemiBold
        }
        Txt {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: text !== ""
            text: ring.sublabel
            color: Theme.subtext
            font.pixelSize: Math.max(10, Math.round(ring.width * 0.12))
        }
    }
}
