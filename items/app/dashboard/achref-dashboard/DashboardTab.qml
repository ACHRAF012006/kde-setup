import QtQuick
import Quickshell
import "DashboardLayout.js" as LayoutSpec

Item {
    id: tab
    implicitWidth: LayoutSpec.width
    property alias periodText: period
    property alias secondsText: seconds
    property bool moving: false
    property alias clockText: hm
    readonly property real clockScale: clockCard.scale
    implicitHeight: Math.max(...LayoutSpec.cards.map(card => {
        const box = LayoutSpec.geometry(Stats.cardLayout, card)
        return box.y + box.h
    }))

    SystemClock { id: clock; precision: SystemClock.Seconds }
    readonly property int hour: clock.date.getHours()
    readonly property bool night: hour < 6 || hour >= 19
    readonly property string greeting: hour < 5 ? "Good night" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    readonly property string firstName: (Stats.fullName || Stats.userName).split(" ")[0]


    component Slot: Item {
        required property var original
        readonly property var box: LayoutSpec.geometry(Stats.cardLayout, original)
        x: box.x
        y: box.y
        width: box.w
        height: box.h
    }
    Slot {
        original: LayoutSpec.cards[0]
        Card {
            scale: Math.min(parent.width / width, parent.height / height)
            anchors.centerIn: parent
            order: 0
            hoverable: true
            width: parent.original.w
            height: parent.original.h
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
    }

    Slot {
        original: LayoutSpec.cards[1]
        Card {
            scale: Math.min(parent.width / width, parent.height / height)
            anchors.centerIn: parent
            order: 3
            width: parent.original.w
            height: parent.original.h
            padding: 12
            QuickActions { anchors.fill: parent }
        }
    }

    Slot {
        original: LayoutSpec.cards[2]
        // Merge the former music area only when it is directly below the clock.
        readonly property var lower: LayoutSpec.geometry(Stats.cardLayout, LayoutSpec.cards[3])
        height: !Stats.mediaCard && lower.x === box.x && lower.w === box.w && lower.y === box.y + box.h + 10
            ? lower.y + lower.h - box.y : box.h
        Card {
            id: clockCard
            scale: Math.min(parent.width / width, parent.height / parent.original.h)
            anchors.centerIn: parent
            width: parent.original.w
            height: parent.height / Math.max(scale, 0.01)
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
                        opacity: tab.moving ? 0 : 1
                        text: Stats.twelveHour ? Qt.formatTime(clock.date, "h:mm AP").split(" ")[0] : Qt.formatTime(clock.date, "HH:mm")
                        font.family: Theme.mono
                        font.pixelSize: 56
                        font.weight: Font.Bold
                    }
                    Txt {
                        anchors.baseline: hm.baseline
                        id: seconds
                        visible: Stats.showSeconds
                        opacity: tab.moving ? 0 : 1
                        text: Qt.formatTime(clock.date, ":ss")
                        font.family: Theme.mono
                        font.pixelSize: 22
                        color: Theme.accent
                    }
                    Txt {
                        id: period
                        visible: Stats.twelveHour
                        anchors.baseline: hm.baseline
                        leftPadding: 12
                        opacity: tab.moving ? 0 : 1
                        text: Qt.formatTime(clock.date, "AP")
                        font.family: Theme.mono
                        font.pixelSize: 22
                        color: Theme.accent
                    }
                }
                Txt {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: Stats.dashboardDate
                    text: Qt.locale().toString(clock.date, "dddd, d MMMM")
                    color: Theme.subtext
                    font.pixelSize: 14
                }
            }
        }
    }

    Slot {
        original: LayoutSpec.cards[3]
        visible: Stats.mediaCard
        Card {
            scale: Math.min(parent.width / width, parent.height / height)
            anchors.centerIn: parent
            order: 4
            hoverable: true
            width: parent.original.w
            height: parent.original.h
            clip: true
            MediaMini { anchors.fill: parent }
        }
    }

    Slot {
        original: LayoutSpec.cards[4]
        Card {
            scale: Math.min(parent.width / width, parent.height / height)
            anchors.centerIn: parent
            order: 2
            width: parent.original.w
            height: parent.original.h
            Calendar { anchors.fill: parent }
        }
    }

    Slot {
        original: LayoutSpec.cards[5]
        Card {
            scale: Math.min(parent.width / width, parent.height / height)
            anchors.centerIn: parent
            order: 5
            hoverable: true
            width: parent.original.w
            height: parent.original.h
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
    }

    Slot {
        original: LayoutSpec.cards[6]
        Card {
            scale: Math.min(parent.width / width, parent.height / height)
            anchors.centerIn: parent
            order: 6
            hoverable: true
            width: parent.original.w
            height: parent.original.h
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
