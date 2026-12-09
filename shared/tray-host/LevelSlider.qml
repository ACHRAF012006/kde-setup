import QtQuick

// A level control in the Sound Mixer's style, for anything 0..1 (brightness, keyboard light…):
// a button on the left, a slider, and the percentage. Drag, click or scroll the slider.
Item {
    id: ls
    property real value: 0               // current level, 0..1
    property string glyph: ""
    property bool muted: false           // greyed out (e.g. off)
    property real minimum: 0             // lowest level the slider can set
    property bool buttonChecked: false
    signal moved(real value)             // the user moved the slider
    signal buttonClicked()

    property bool dragging: false
    property real dragValue: 0
    readonly property real shown: Math.max(0, Math.min(1, dragging ? dragValue : value))
    implicitHeight: 30

    function set(v) { ls.moved(Math.max(minimum, Math.min(1, v))) }

    IconButton {
        id: btn
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 30; implicitHeight: 30
        square: true
        glyphSize: 15
        checked: ls.buttonChecked
        glyph: ls.glyph
        onClicked: ls.buttonClicked()
    }
    Txt {
        id: pct
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        horizontalAlignment: Text.AlignRight
        text: Math.round(ls.shown * 100) + "%"
        font.family: Theme.mono
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: ls.muted ? Theme.dim : Theme.text
    }
    Item {
        id: track
        anchors.left: btn.right
        anchors.leftMargin: 12
        anchors.right: pct.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 22
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width; height: 6; radius: 3
            color: Theme.track
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            height: 6; radius: 3
            width: Math.max(6, track.width * ls.shown)
            color: ls.muted ? Theme.dim : Theme.accent
            Behavior on width { enabled: !ls.dragging; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }
        Rectangle {
            width: 14; height: 14; radius: 7
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(track.width - width, track.width * ls.shown - width / 2))
            color: "#ffffff"
            border.width: 3
            border.color: ls.muted ? Theme.dim : Theme.accent
            scale: area.containsMouse || ls.dragging ? 1.2 : 1
            Behavior on scale { NumberAnimation { duration: Theme.animFast } }
            Behavior on x { enabled: !ls.dragging; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function at(m) { return Math.max(ls.minimum, Math.min(1, (m.x - 4) / track.width)) }
            onPressed: m => { ls.dragging = true; ls.dragValue = at(m); ls.set(ls.dragValue) }
            onPositionChanged: m => { if (pressed) { ls.dragValue = at(m); ls.set(ls.dragValue) } }
            onReleased: ls.dragging = false
            onCanceled: ls.dragging = false
            onWheel: w => ls.set(Math.round((ls.value + (w.angleDelta.y > 0 ? 0.05 : -0.05)) * 20) / 20)
        }
    }
}
