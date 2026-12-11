import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts

Item {
    id: page
    implicitHeight: body.implicitHeight
    signal keyboardRequested()

    component TimerButton: QQC2.Button {
        id: control
        property bool primary: false
        font.family: Theme.font
        font.weight: Font.DemiBold
        implicitHeight: 38
        padding: 8

        background: Rectangle {
            radius: 8
            color: control.primary ? Theme.accent
                : control.hovered ? Theme.cardHover : Theme.card
            border.color: control.activeFocus ? Theme.accentInk : Theme.border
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

    component DurationField: ColumnLayout {
        id: field
        property string label
        property int amount
        property int limit: 59
        signal edited(int amount)

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 3
        Txt {
            Layout.fillWidth: true
            text: field.label
            color: Theme.subtext
            horizontalAlignment: Text.AlignHCenter
        }
        QQC2.SpinBox {
            id: editor
            Layout.fillWidth: true
            editable: true
            from: 0
            to: field.limit
            value: field.amount
            enabled: FocusTimer.ready && !FocusTimer.running && !FocusTimer.paused
            Accessible.name: field.label
            implicitHeight: 42
            leftPadding: 32
            rightPadding: 32
            textFromValue: number => String(number).padStart(2, "0")
            onValueModified: field.edited(value)

            background: Rectangle {
                radius: 8
                color: Theme.card
                border.color: editor.activeFocus ? Theme.accentInk : Theme.border
            }
            contentItem: TextInput {
                text: editor.displayText
                font.family: Theme.mono
                font.pixelSize: 18
                color: Theme.text
                selectionColor: Theme.accent
                selectedTextColor: Theme.onAccent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                selectByMouse: true
                readOnly: !editor.editable
                inputMethodHints: Qt.ImhDigitsOnly
                validator: editor.validator
            }
            down.indicator: Txt {
                width: 32; height: editor.height
                text: "−"; horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: editor.down.pressed ? Theme.accentInk : Theme.subtext
            }
            up.indicator: Txt {
                x: editor.width - width
                width: 32; height: editor.height
                text: "+"; horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                color: editor.up.pressed ? Theme.accentInk : Theme.subtext
            }
            TapHandler {
                gesturePolicy: TapHandler.DragThreshold
                onPressedChanged: if (pressed) page.keyboardRequested()
            }
        }
    }

    ColumnLayout {
        id: body
        width: Math.min(parent.width, 480)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Theme.gap

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            DurationField {
                label: "Hours"
                limit: 99
                amount: Math.floor(FocusTimer.totalSeconds / 3600)
                onEdited: value => FocusTimer.setDuration(value * 3600 + FocusTimer.totalSeconds % 3600)
            }
            DurationField {
                label: "Minutes"
                amount: Math.floor(FocusTimer.totalSeconds / 60) % 60
                onEdited: value => FocusTimer.setDuration(FocusTimer.totalSeconds
                    - Math.floor(FocusTimer.totalSeconds / 60) % 60 * 60 + value * 60)
            }
            DurationField {
                label: "Seconds"
                amount: FocusTimer.totalSeconds % 60
                onEdited: value => FocusTimer.setDuration(FocusTimer.totalSeconds - FocusTimer.totalSeconds % 60 + value)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 146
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
                    text: FocusTimer.finished ? "Time’s up" : FocusTimer.paused ? "Paused"
                        : FocusTimer.running ? "In progress" : FocusTimer.totalSeconds > 0 ? "Ready" : "Set a duration"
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
                    width: FocusTimer.totalSeconds > 0 ? parent.width * (1 - FocusTimer.seconds / FocusTimer.totalSeconds) : 0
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
                enabled: FocusTimer.ready && FocusTimer.totalSeconds > 0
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
