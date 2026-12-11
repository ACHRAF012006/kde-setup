import QtQuick
import Quickshell

// What the closed notch shows: the time, or the playing song's cover and beats
Item {
    id: n
    property bool media: Media.playing
    property alias timeItem: time
    property alias artItem: art

    SystemClock { id: clock; precision: SystemClock.Minutes }

    Txt {
        id: time
        anchors.centerIn: parent
        text: Qt.formatTime(clock.date, "HH:mm")
        font.family: Theme.mono
        font.pixelSize: 14
        font.weight: Font.Bold
        opacity: n.media ? 0 : 1
        scale: n.media ? 0.7 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.duration(200) } }
        Behavior on scale { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutBack } }
    }

    Item {
        anchors.fill: parent
        opacity: n.media ? 1 : 0
        scale: n.media ? 1 : 0.7
        Behavior on opacity { NumberAnimation { duration: Theme.duration(200) } }
        Behavior on scale { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutBack } }

        AlbumArt {
            id: art
            width: 22; height: 22
            radius: 11
            anchors.left: parent.left
            anchors.leftMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            // slow vinyl spin while playing
            RotationAnimation on rotation {
                running: !Theme.reduceMotion && n.media && Ui.notchVisible
                from: 0; to: 360
                duration: 8000
                loops: Animation.Infinite
            }
        }
        Beats {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            height: 16
            running: !Theme.reduceMotion && n.media && Ui.notchVisible
        }
    }
}
