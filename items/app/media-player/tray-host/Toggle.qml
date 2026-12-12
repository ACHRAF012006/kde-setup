import QtQuick

// Small on/off switch.
Rectangle {
    id: tg
    property bool on: false
    signal toggled()
    width: 38; height: 22; radius: 11
    color: on ? Theme.accent : Theme.track
    Behavior on color { ColorAnimation { duration: Theme.animFast } }
    Rectangle {
        width: 16; height: 16; radius: 8
        y: 3
        x: tg.on ? tg.width - width - 3 : 3
        color: "#ffffff"
        Behavior on x { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutBack } }
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: tg.toggled() }
}
