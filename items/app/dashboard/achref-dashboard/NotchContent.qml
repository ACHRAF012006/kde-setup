import QtQuick
import Quickshell

// Closed-notch content. Dashboard.qml overlays system pop-ups above it.
Item {
    id: n
    readonly property bool alarm: FocusTimer.available && FocusTimer.finished
    readonly property bool media: !alarm && Media.playing
    readonly property bool focusActive: !alarm && !media && (FocusTimer.running || FocusTimer.paused)
    readonly property string mode: alarm ? "alarm" : media ? "media" : focusActive ? "timer" : "clock"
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
        opacity: n.mode === "clock" ? 1 : 0
        scale: n.media ? 0.7 : 1
        Behavior on opacity { NumberAnimation { duration: Theme.duration(200) } }
        Behavior on scale { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutBack } }
    }

    Row {
        anchors.centerIn: parent
        spacing: 7
        opacity: n.alarm ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Icon {
            id: bell
            anchors.verticalCenter: parent.verticalCenter
            text: Theme.icon(0xF009E)
            size: 17
            color: Theme.accentInk
            transformOrigin: Item.Top
            SequentialAnimation on rotation {
                running: n.alarm && Ui.notchVisible && !Theme.reduceMotion
                loops: 3
                NumberAnimation { to: -16; duration: 85 }
                NumberAnimation { to: 16; duration: 140 }
                NumberAnimation { to: 0; duration: 100 }
                onStopped: bell.rotation = 0
            }
        }
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: "Time’s up"
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
    }

    Row {
        anchors.centerIn: parent
        spacing: 7
        opacity: n.focusActive ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.animFast } }
        Icon { anchors.verticalCenter: parent.verticalCenter; text: FocusTimer.paused ? Theme.iPause : Theme.iClock; size: 15; color: Theme.accentInk }
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            text: FocusTimer.display
            font.family: Theme.mono
            font.pixelSize: 14
            font.weight: Font.DemiBold
        }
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
