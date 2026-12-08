import QtQuick

// Thin progress bar, 0..1. Optional seeking (click, or drag the knob).
Item {
    id: bar
    property real value: 0
    property color color: Theme.accent
    property bool seekable: false
    property bool knob: false            // round handle at the end of the fill
    property real knobSize: 14
    signal seek(real frac)

    // while dragging, show where the knob is instead of the real value
    property bool dragging: false
    property real dragValue: 0
    readonly property real shown: Math.max(0, Math.min(1, dragging ? dragValue : value))

    implicitHeight: 6
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.track
    }
    Rectangle {
        id: fill
        height: parent.height
        radius: height / 2
        width: Math.max(height, parent.width * bar.shown)
        color: bar.color
        Behavior on width { enabled: !bar.dragging; NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }
    Rectangle {
        visible: bar.knob
        width: bar.knobSize; height: bar.knobSize; radius: width / 2
        scale: mouse.containsMouse || bar.dragging ? 1.2 : 1
        x: Math.max(0, Math.min(bar.width - width, fill.width - width / 2))
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.lighter(bar.color, 1.25)
        border.width: 2
        border.color: Qt.rgba(0, 0, 0, 0.25)
        Behavior on scale { NumberAnimation { duration: Theme.animFast } }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        anchors.margins: -8
        enabled: bar.seekable
        hoverEnabled: true
        cursorShape: bar.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor
        function frac(m) { return Math.max(0, Math.min(1, (m.x - 8) / bar.width)) }
        onPressed: m => { bar.dragValue = frac(m); bar.dragging = true }
        onPositionChanged: m => { if (pressed) bar.dragValue = frac(m) }
        onReleased: m => { bar.seek(frac(m)); bar.dragging = false }
        onCanceled: bar.dragging = false
    }
}
