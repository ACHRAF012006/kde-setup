import QtQuick
import Quickshell

// What the notch shows for a moment when something changes (see Osd.qml)
Item {
    id: o

    // icon in a soft tinted circle
    Rectangle {
        id: badge
        width: 26; height: 26; radius: 13
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(Osd.tint.r, Osd.tint.g, Osd.tint.b, 0.2)
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Image {
            id: systemIcon
            anchors.centerIn: parent
            width: 16; height: 16
            source: Osd.systemIcon ? Quickshell.iconPath(Osd.systemIcon) : ""
            visible: status === Image.Ready
        }
        Icon {
            anchors.centerIn: parent
            visible: !systemIcon.visible
            text: Osd.glyph
            size: 15
            color: Osd.tint
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }
    }

    // right side: volume number, or a Bluetooth device's battery
    Row {
        id: side
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 4
        readonly property bool battery: Osd.device !== null && Osd.device.batteryAvailable
        Icon {
            visible: side.battery
            text: Theme.iBattery
            size: 13
            color: Theme.good
            height: 18
        }
        Txt {
            height: 18
            visible: Osd.value >= 0 || side.battery
            text: Osd.valueText !== "" ? Osd.valueText
                : Osd.value >= 0 ? Math.round(Osd.value * 100)
                : side.battery ? (Osd.device.battery > 1 ? Math.round(Osd.device.battery) : Math.round(Osd.device.battery * 100)) + "%" : ""
            font.family: Theme.mono
            font.pixelSize: 12
            font.weight: Font.Bold
            color: Osd.value >= 0 ? Theme.text : Theme.subtext
            horizontalAlignment: Text.AlignRight
            width: Osd.value >= 0 && Osd.valueText === "" ? 24 : implicitWidth
        }
    }

    Item {
        anchors.left: badge.right
        anchors.leftMargin: 10
        anchors.right: side.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 30

        // with a value: name over a bar
        Column {
            visible: Osd.value >= 0
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 5
            Txt {
                width: parent.width
                text: Osd.title
                font.pixelSize: 10
                font.family: Theme.mono
                color: Theme.subtext
            }
            Bar {
                width: parent.width
                implicitHeight: 5
                value: Osd.value
                color: Osd.tint
            }
        }

        // without: title and detail
        Column {
            visible: Osd.value < 0
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 0
            Txt {
                width: parent.width
                text: Osd.title
                font.pixelSize: 12
                font.family: Theme.mono
                font.weight: Font.Bold
            }
            Txt {
                width: parent.width
                visible: text !== ""
                text: Osd.detail
                font.pixelSize: 10
                color: Theme.subtext
            }
        }
    }
}
