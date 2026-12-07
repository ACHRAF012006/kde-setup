import QtQuick
import Quickshell

Item {
    id: tab
    implicitWidth: 820
    property alias clockText: hm
    implicitHeight: 330 + Theme.gap + 118

    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property int hour: clock.date.getHours()
    readonly property bool night: hour < 6 || hour >= 19
    readonly property string greeting: hour < 5 ? "Good night" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    readonly property string firstName: (Stats.fullName || Stats.userName).split(" ")[0]

    Row {
        id: top
        spacing: Theme.gap

        // ---- user + quick actions
        Column {
            spacing: Theme.gap
            width: 240

            Card {
                order: 0
                hoverable: true
                width: parent.width
                height: 120
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14
                    Avatar { width: 60; height: 60 }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Txt { text: tab.greeting + ","; color: Theme.subtext; font.pixelSize: 12 }
                        Txt {
                            width: 130
                            text: tab.firstName
                            font.pixelSize: 20
                            font.weight: Font.Bold
                        }
                        Txt {
                            text: Theme.iClock + "  up " + Stats.duration(Stats.uptime)
                            color: Theme.dim
                            font.pixelSize: 11
                        }
                    }
                }
            }

            Card {
                order: 3
                width: parent.width
                height: 200
                padding: 12
                QuickActions { anchors.fill: parent }
            }
        }

        // ---- clock + media
        Column {
            spacing: Theme.gap
            width: 300

            Card {
                width: parent.width
                height: 150
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) }
                    GradientStop { position: 1; color: Theme.card }
                }
                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        Txt {
                            id: hm
                            opacity: Ui.flyingClock ? 0 : 1
                            text: Qt.formatTime(clock.date, "HH:mm")
                            font.family: Theme.mono
                            font.pixelSize: 56
                            font.weight: Font.Bold
                        }
                        Txt {
                            anchors.baseline: hm.baseline
                            text: Qt.formatTime(clock.date, ":ss")
                            font.family: Theme.mono
                            font.pixelSize: 22
                            color: Theme.accent
                        }
                    }
                    Txt {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.locale().toString(clock.date, "dddd, d MMMM")
                        color: Theme.subtext
                        font.pixelSize: 14
                    }
                }
            }

            Card {
                order: 4
                hoverable: true
                width: parent.width
                height: 170
                clip: true
                MediaMini { anchors.fill: parent }
            }
        }

        // ---- calendar
        Card {
            order: 2
            width: 260
            height: 330
            Calendar { anchors.fill: parent }
        }
    }

    // ---- weather + resources
    Row {
        anchors.top: top.bottom
        anchors.topMargin: Theme.gap
        spacing: Theme.gap

        Card {
            order: 5
            hoverable: true
            width: 240 + Theme.gap + 300
            height: 118
            Row {
                anchors.fill: parent
                spacing: 16
                visible: Stats.weatherTemp !== ""

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Theme.weather(Stats.weatherCode, tab.night)
                    size: 52
                    color: Theme.weatherColor(Stats.weatherCode)
                    width: 60
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 170
                    spacing: 1
                    Row {
                        spacing: 8
                        Txt { id: wt; text: Stats.weatherTemp; font.family: Theme.mono; font.pixelSize: 30; font.weight: Font.Bold }
                        Txt { anchors.baseline: wt.baseline; text: "feels " + Stats.weatherFeels; color: Theme.dim; font.pixelSize: 11 }
                    }
                    Txt { width: parent.width; text: Stats.weatherText; font.pixelSize: 13 }
                    Txt { width: parent.width; text: Theme.iLocation + " " + Stats.weatherPlace; color: Theme.subtext; font.pixelSize: 11 }
                }
                Rectangle { width: 1; height: parent.height - 10; anchors.verticalCenter: parent.verticalCenter; color: Theme.border }
                Repeater {
                    model: Stats.forecast
                    Column {
                        required property var modelData
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        width: 62
                        spacing: 4
                        Txt {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: index === 0 ? "Today" : modelData.day
                            color: index === 0 ? Theme.accent : Theme.subtext
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Theme.weather(modelData.code, false)
                            size: 22
                            color: Theme.weatherColor(modelData.code)
                        }
                        Txt {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.max + " " + modelData.min
                            font.family: Theme.mono
                            font.pixelSize: 11
                        }
                    }
                }
            }
            Txt {
                anchors.centerIn: parent
                visible: Stats.weatherTemp === ""
                text: "Weather unavailable"
                color: Theme.dim
            }
        }

        Card {
            order: 6
            hoverable: true
            width: 260
            height: 118
            padding: 10
            Row {
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: [
                        { name: "CPU", v: Stats.cpu, text: Math.round(Stats.cpu * 100) + "%" },
                        { name: "RAM", v: Stats.memFrac, text: Math.round(Stats.memFrac * 100) + "%" },
                        { name: "Disk", v: Stats.diskFrac, text: Math.round(Stats.diskFrac * 100) + "%" },
                        { name: "Temp", v: Stats.temp / 100, text: Math.round(Stats.temp) + "°" }
                    ]
                    Column {
                        required property var modelData
                        spacing: 2
                        Ring {
                            width: 54; height: 54
                            thickness: 5
                            value: modelData.v
                            color: Theme.load(modelData.v)
                            label: modelData.text
                        }
                        Txt {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData.name
                            color: Theme.subtext
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }
    }
}
