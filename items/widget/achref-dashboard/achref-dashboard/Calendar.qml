import QtQuick
import Quickshell

Item {
    id: cal
    property date today: clock.date
    property int month: today.getMonth()
    property int year: today.getFullYear()
    readonly property int firstDay: Qt.locale().firstDayOfWeek % 7   // 0 = Sunday

    SystemClock { id: clock; precision: SystemClock.Hours }

    function shift(n) {
        let m = month + n, y = year
        while (m < 0) { m += 12; y-- }
        while (m > 11) { m -= 12; y++ }
        month = m; year = y
    }
    function reset() { month = today.getMonth(); year = today.getFullYear() }

    // 42 cells starting on the locale's first weekday
    readonly property var cells: {
        const first = new Date(year, month, 1)
        const offset = (first.getDay() - firstDay + 7) % 7
        const out = []
        for (let i = 0; i < 42; i++) {
            const d = new Date(year, month, 1 - offset + i)
            out.push({
                day: d.getDate(),
                inMonth: d.getMonth() === month,
                isToday: d.toDateString() === today.toDateString()
            })
        }
        return out
    }

    Column {
        anchors.fill: parent
        spacing: 6

        Item {
            width: parent.width
            height: 28
            Txt {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.locale().standaloneMonthName(cal.month) + " " + cal.year
                font.pixelSize: 15
                font.weight: Font.DemiBold
                MouseArea { anchors.fill: parent; onClicked: cal.reset(); cursorShape: Qt.PointingHandCursor }
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                IconButton { glyph: Theme.iLeft; implicitWidth: 28; implicitHeight: 28; onClicked: cal.shift(-1) }
                IconButton { glyph: Theme.iRight; implicitWidth: 28; implicitHeight: 28; onClicked: cal.shift(1) }
            }
        }

        Grid {
            id: grid
            columns: 7
            width: parent.width
            readonly property real cell: width / 7
            Repeater {
                model: 7
                Txt {
                    required property int index
                    width: grid.cell
                    height: 22
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.locale().dayName((cal.firstDay + index) % 7, Locale.NarrowFormat)
                    color: Theme.dim
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
            }
            Repeater {
                model: cal.cells
                Item {
                    required property var modelData
                    width: grid.cell
                    height: 32
                    Rectangle {
                        anchors.centerIn: parent
                        width: 28; height: 28; radius: 14
                        color: modelData.isToday ? Theme.accent : "transparent"
                    }
                    Txt {
                        anchors.centerIn: parent
                        text: modelData.day
                        font.family: Theme.mono
                        font.pixelSize: 12
                        font.weight: modelData.isToday ? Font.Bold : Font.Normal
                        color: modelData.isToday ? "#ffffff" : modelData.inMonth ? Theme.text : Theme.dim
                        opacity: modelData.inMonth ? 1 : 0.5
                    }
                }
            }
        }
    }
}
