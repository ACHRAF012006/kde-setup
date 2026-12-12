// Dashboard adaptation of the Animated Timer presentation in caelestia-dev-suite (7e68864).
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root
    signal keyboardRequested()
    implicitHeight: 286
    radius: Theme.radius
    color: Theme.card

    readonly property bool activeCountdown: FocusTimer.running || FocusTimer.paused
    readonly property int displaySeconds: activeCountdown || FocusTimer.finished
        ? FocusTimer.seconds : FocusTimer.totalSeconds
    readonly property bool editable: FocusTimer.ready && !activeCountdown

    QtObject {
        id: timerAdapter
        readonly property bool motion: !Theme.reduceMotion
        readonly property var snapshot: ({
            state: FocusTimer.running ? "Running" : FocusTimer.paused ? "Paused"
                : FocusTimer.finished ? "Completed" : "Ready",
            fraction: FocusTimer.totalSeconds > 0 ? FocusTimer.seconds / FocusTimer.totalSeconds : 1,
            cycle: FocusTimer.cycle
        })
    }

    function units(index) {
        if (index === 0) return Math.floor(displaySeconds / 3600);
        return index === 1 ? Math.floor(displaySeconds / 60) % 60 : displaySeconds % 60;
    }

    function setUnit(index, value) {
        const limit = index === 0 ? 99 : 59;
        const clamped = Math.max(0, Math.min(limit, value));
        const factor = [3600, 60, 1][index];
        const current = Math.floor(FocusTimer.totalSeconds / factor) % (limit + 1);
        FocusTimer.setDuration(FocusTimer.totalSeconds + (clamped - current) * factor);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Theme.pad
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Icon { text: Theme.iClock; color: Theme.subtext; size: 16 }
            Txt {
                text: FocusTimer.finished ? "Time’s up" : timerAdapter.snapshot.state
                color: Theme.subtext
                font.pixelSize: 13
            }
        }

        Item {
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.minimumHeight: 112
            RowLayout {
                id: digits
                anchors.centerIn: parent
                spacing: 14
                TimerHourglass {
                    controller: timerAdapter
                    animationActive: root.visible && Ui.shown
                    Layout.preferredWidth: 46
                    Layout.preferredHeight: 72
                    Layout.rightMargin: 12
                }
                Repeater {
                    model: 3
                    RowLayout {
                        id: unitItem
                        required property int index
                        spacing: 4
                        TimerDigit {
                            controller: timerAdapter
                            unit: unitItem.index
                            value: root.units(unitItem.index)
                            editable: root.editable
                            onAdjusted: delta => root.setUnit(unitItem.index, root.units(unitItem.index) + delta)
                            onEntered: value => root.setUnit(unitItem.index, value)
                            onKeyboardRequested: root.keyboardRequested()
                        }
                        Txt {
                            visible: unitItem.index < 2
                            text: ":"
                            font.family: Theme.mono
                            font.pixelSize: 28
                            color: Theme.subtext
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.min(parent.width, 480)
            implicitHeight: 2
            radius: 1
            color: Theme.track
            Rectangle {
                width: parent.width * (1 - Math.max(0, Math.min(1, timerAdapter.snapshot.fraction)))
                height: parent.height
                radius: 1
                color: Theme.accent
                Behavior on width { NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: 8
            TimerControl {
                text: FocusTimer.finished ? "Dismiss" : FocusTimer.running ? "Pause" : FocusTimer.paused ? "Resume" : "Start"
                icon: FocusTimer.finished ? "bell-off" : FocusTimer.running ? "pause" : "play_arrow"
                primary: true
                motion: timerAdapter.motion
                enabled: FocusTimer.ready && FocusTimer.totalSeconds > 0
                onClicked: {
                    if (FocusTimer.finished) FocusTimer.reset();
                    else if (FocusTimer.running) FocusTimer.pause();
                    else FocusTimer.start();
                }
            }
            TimerControl {
                id: resetButton
                icon: "restart_alt"
                implicitWidth: 38
                Accessible.name: "Reset timer"
                motion: timerAdapter.motion
                enabled: root.activeCountdown
                onClicked: {
                    resetButton.rotationTarget += 360;
                    FocusTimer.reset();
                }
            }
        }
    }
}
