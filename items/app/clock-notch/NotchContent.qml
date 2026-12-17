import QtQuick
import Quickshell

Item {
    property alias timeItem: time
    property alias periodItem: period
    property bool moving: false
    SystemClock { id: clock; precision: SystemClock.Minutes }
    Row {
        anchors.centerIn: parent
        spacing: 10
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.formatDate(clock.date, "ddd, MMM d")
            font.pixelSize: 12
            font.weight: Font.Medium
            color: "#c7c8ce"
        }
        Rectangle {
            width: 1; height: 11
            anchors.verticalCenter: parent.verticalCenter
            color: "#48ffffff"
        }
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            opacity: moving ? 0 : 1
            Txt {
                id: time
                text: Qt.formatTime(clock.date, "h:mm AP").split(" ")[0]
                font.family: Theme.mono
                font.pixelSize: 13
                font.weight: Font.Bold
            }
            Txt {
                id: period
                anchors.baseline: time.baseline
                text: Qt.formatTime(clock.date, "AP")
                font.family: Theme.mono
                font.pixelSize: 13
            }
        }
    }
}
