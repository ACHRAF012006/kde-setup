import QtQuick

// Round button with a Nerd Font glyph
Rectangle {
    id: b
    property string glyph: ""
    property real glyphSize: 18
    property bool primary: false
    property bool checked: false
    property bool enabledState: true
    property bool square: false       // rounded square instead of a circle
    signal clicked()

    implicitWidth: 36
    implicitHeight: 36
    radius: square ? Math.round(width * 0.28) : width / 2
    opacity: enabledState ? 1 : 0.35
    color: primary ? Theme.accent
         : checked ? Theme.accentSoft
         : mouse.containsMouse ? Qt.rgba(1, 1, 1, square ? 0.14 : 0.08)
         : square ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
    scale: mouse.pressed && !Theme.reduceMotion ? 0.92 : 1
    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Behavior on scale { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }

    Icon {
        anchors.centerIn: parent
        text: b.glyph
        size: b.glyphSize
        color: b.primary ? Theme.onAccent : b.checked ? Theme.accentInk : Theme.text
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.enabledState
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
}
