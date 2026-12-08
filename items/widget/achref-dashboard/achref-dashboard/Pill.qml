import QtQuick

// Small rounded label with an optional icon, e.g. the audio output or the playing app
Rectangle {
    id: pill
    property string glyph: ""
    property string label: ""
    property bool clickable: false
    property real maxWidth: 260
    signal clicked()

    height: 26
    width: Math.min(pillRow.implicitWidth + 20, maxWidth)
    radius: 8
    color: pillMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06)
    border.width: 1
    border.color: Theme.border
    Behavior on color { ColorAnimation { duration: Theme.animFast } }

    Row {
        id: pillRow
        anchors.centerIn: parent
        spacing: 6
        Icon { visible: pill.glyph !== ""; text: pill.glyph; size: 12; color: Theme.subtext; height: 26 }
        Txt {
            text: pill.label
            width: Math.min(implicitWidth, pill.maxWidth - 44)
            height: 26
            font.family: Theme.mono
            font.pixelSize: 11
        }
    }
    MouseArea {
        id: pillMouse
        anchors.fill: parent
        enabled: pill.clickable
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.clicked()
    }
}
