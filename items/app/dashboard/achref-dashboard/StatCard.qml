import QtQuick

// Card with an icon + title header and free content below
Card {
    id: sc
    property string glyph: ""
    property string title: ""
    property string value: ""
    property color tint: Theme.accent
    default property alias body: area.data

    width: (820 - 2 * Theme.gap) / 3
    height: 160
    hoverable: true

    Row {
        id: head
        spacing: 8
        Rectangle {
            width: 28; height: 28; radius: 8
            color: Qt.rgba(sc.tint.r, sc.tint.g, sc.tint.b, 0.18)
            Icon { anchors.centerIn: parent; text: sc.glyph; size: 15; color: sc.tint }
        }
        Txt { text: sc.title; height: 28; font.weight: Font.DemiBold }
    }
    Txt {
        anchors.right: parent.right
        height: 28
        text: sc.value
        font.family: Theme.mono
        font.pixelSize: 15
        font.weight: Font.DemiBold
        color: sc.tint
    }
    Item {
        id: area
        anchors.top: head.bottom
        anchors.topMargin: 10
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
    }
}
