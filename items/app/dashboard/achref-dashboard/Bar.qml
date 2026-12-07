import QtQuick

// Thin progress bar, 0..1. Optional seeking.
Item {
    id: bar
    property real value: 0
    property color color: Theme.accent
    property bool seekable: false
    signal seek(real frac)

    implicitHeight: 6
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Theme.track
    }
    Rectangle {
        height: parent.height
        radius: height / 2
        width: Math.max(height, parent.width * Math.max(0, Math.min(1, bar.value)))
        color: bar.color
        Behavior on width { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        enabled: bar.seekable
        cursorShape: bar.seekable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: m => bar.seek(Math.max(0, Math.min(1, (m.x - 6) / bar.width)))
    }
}
