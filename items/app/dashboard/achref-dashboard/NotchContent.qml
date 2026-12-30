import QtQuick
import Quickshell

// Closed-notch content. Dashboard.qml overlays system pop-ups above it.
Item {
    id: n
    readonly property bool alarm: FocusTimer.available && FocusTimer.finished
    readonly property bool media: !alarm && Stats.showMedia && Media.playing
    readonly property bool focusActive: !alarm && Stats.showTimer && !media && (FocusTimer.running || FocusTimer.paused)
    readonly property string mode: alarm ? "alarm" : media ? "media" : focusActive ? "timer" : Stats.showClock ? "clock" : "hidden"
    property alias timeItem: time
    property alias artItem: art

    SystemClock { id: clock; precision: SystemClock.Minutes }

    property alias periodItem: period
    property bool moving: false
    readonly property real clockWidth: clockRow.implicitWidth

    Row {
        anchors.centerIn: parent
        id: clockRow
        visible: n.mode === "clock"
        spacing: 10
        Txt {
            anchors.verticalCenter: parent.verticalCenter
            visible: Stats.showDate
            text: Qt.formatDate(clock.date, "ddd, MMM d")
            font.pixelSize: 12
            font.weight: Font.Medium
            color: "#c7c8ce"
        }
        Rectangle {
            visible: Stats.showDate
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
                text: Stats.twelveHour ? Qt.formatTime(clock.date, "h:mm AP").split(" ")[0] : Qt.formatTime(clock.date, "HH:mm")
                font.family: Theme.mono
                font.pixelSize: 14
                font.weight: Font.Bold
            }
            Txt {
                id: period
                visible: Stats.twelveHour
                anchors.baseline: time.baseline
                text: Qt.formatTime(clock.date, "AP")
                font.family: Theme.mono
                font.pixelSize: 14
            }
        }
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
