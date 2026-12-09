import QtQuick

// A small caps heading over a group of cards, with optional buttons on the right.
Item {
    property alias text: label.text
    default property alias extra: right.data
    width: parent ? parent.width : 0
    height: 26
    Txt {
        id: label
        anchors.verticalCenter: parent.verticalCenter
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 1
        color: Theme.dim
    }
    Row { id: right; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6 }
}
