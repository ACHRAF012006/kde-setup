import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import qs

Item {
    id: page
    readonly property string title: "Focus Timer"
    readonly property string glyph: Theme.iClock
    readonly property var settings: []
    implicitHeight: body.implicitHeight

    component TimerButton: QQC2.Button {
        id: control
        property bool primary: false
        property bool selected: false
        font.family: Theme.font
        font.weight: Font.DemiBold
        implicitHeight: 38
        padding: 8

        background: Rectangle {
            radius: 8
            color: control.primary ? Theme.accent
                : control.selected ? Theme.accentSoft : control.hovered ? Theme.cardHover : Theme.card
            border.color: control.activeFocus ? Theme.text
                : control.selected ? Theme.accentInk : Theme.border
        }
        contentItem: Text {
            text: control.text
            font: control.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: control.primary ? Theme.onAccent : Theme.text
            opacity: control.enabled ? 1 : 0.55
            elide: Text.ElideRight
        }
    }

    ColumnLayout {
        id: body
        width: parent.width
        spacing: Theme.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: FocusTimer.presets
                delegate: TimerButton {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: modelData.name
                    selected: FocusTimer.selected === index
                    Accessible.description: selected ? "Selected preset" : ""
                    enabled: FocusTimer.ready && !FocusTimer.running && !FocusTimer.paused
                    onClicked: FocusTimer.choose(index)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 118
            radius: Theme.radiusSmall
            color: Theme.card

            Column {
                anchors.centerIn: parent
                spacing: 3
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: FocusTimer.display
                    font.family: Theme.mono
                    font.pixelSize: 43
                    font.weight: Font.DemiBold
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: FocusTimer.finished ? "Session complete" : FocusTimer.paused ? "Paused"
                        : FocusTimer.running ? "In progress" : Math.round(FocusTimer.totalSeconds / 60) + " minutes"
                    color: Theme.subtext
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 26
                height: 3
                radius: height / 2
                color: Theme.track
                Rectangle {
                    width: parent.width * (1 - FocusTimer.seconds / FocusTimer.totalSeconds)
                    height: parent.height
                    radius: height / 2
                    color: Theme.accentInk
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            TimerButton {
                Layout.fillWidth: true
                primary: true
                enabled: FocusTimer.ready
                text: FocusTimer.running ? "Pause" : FocusTimer.paused ? "Resume" : "Start"
                onClicked: FocusTimer.running ? FocusTimer.pause() : FocusTimer.start()
            }
            TimerButton {
                text: "Reset"
                enabled: FocusTimer.running || FocusTimer.paused || FocusTimer.finished
                onClicked: FocusTimer.reset()
            }
        }
    }
}
