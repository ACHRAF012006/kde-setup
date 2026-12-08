import QtQuick

Item {
    id: tab
    implicitWidth: 820
    implicitHeight: 2 * 160 + Theme.gap

    Grid {
        columns: 3
        spacing: Theme.gap

        StatCard {
            glyph: Theme.iCpu; title: "Processor"
            value: Math.round(Stats.cpu * 100) + "%"
            tint: Theme.load(Stats.cpu)
            Sparkline { anchors.fill: parent; values: Stats.cpuHistory; max: 1; color: Theme.load(Stats.cpu) }
        }

        StatCard {
            glyph: Theme.iMemory; title: "Memory"
            value: Math.round(Stats.memFrac * 100) + "%"
            tint: Theme.load(Stats.memFrac)
            Row {
                anchors.fill: parent
                spacing: 14
                Ring { width: 84; height: 84; value: Stats.memFrac; color: Theme.load(Stats.memFrac); label: Math.round(Stats.memFrac * 100) + "%" }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 98
                    spacing: 4
                    Txt { text: Stats.bytes(Stats.memUsed) + " / " + Stats.bytes(Stats.memTotal); font.family: Theme.mono; font.pixelSize: 12 }
                    Txt { text: "Swap " + Stats.bytes(Stats.swapUsed); color: Theme.subtext; font.pixelSize: 11; visible: Stats.swapTotal > 0 }
                    Bar { width: parent.width; implicitHeight: 4; value: Stats.swapFrac; visible: Stats.swapTotal > 0 }
                }
            }
        }

        StatCard {
            glyph: Theme.iDisk; title: "Storage"
            value: Math.round(Stats.diskFrac * 100) + "%"
            tint: Theme.load(Stats.diskFrac)
            Row {
                anchors.fill: parent
                spacing: 14
                Ring { width: 84; height: 84; value: Stats.diskFrac; color: Theme.load(Stats.diskFrac); label: Math.round(Stats.diskFrac * 100) + "%" }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Txt { text: Stats.bytes(Stats.diskUsed) + " used"; font.family: Theme.mono; font.pixelSize: 12 }
                    Txt { text: Stats.bytes(Stats.diskTotal - Stats.diskUsed) + " free"; color: Theme.subtext; font.pixelSize: 11 }
                }
            }
        }

        StatCard {
            id: tempCard
            readonly property real t: Stats.temp
            glyph: Theme.iTemp; title: "Temperature"
            value: Math.round(t) + "°C"
            tint: t > 90 ? Theme.bad : t > 75 ? Theme.warn : Theme.accent
            Sparkline { anchors.fill: parent; values: Stats.tempHistory; max: 105; color: tempCard.tint }
        }

        StatCard {
            glyph: Theme.iNet; title: "Network"
            value: ""
            Column {
                anchors.fill: parent
                spacing: 4
                Row {
                    spacing: 16
                    Txt { text: Theme.iDown + " " + Stats.bytes(Stats.netRx, true); font.family: Theme.mono; font.pixelSize: 12; color: Theme.accent }
                    Txt { text: Theme.iUp + " " + Stats.bytes(Stats.netTx, true); font.family: Theme.mono; font.pixelSize: 12; color: Theme.good }
                }
                Item {
                    width: parent.width
                    height: parent.height - 24
                    Sparkline { anchors.fill: parent; values: Stats.rxHistory; max: 0; color: Theme.accent }
                    Sparkline { anchors.fill: parent; values: Stats.txHistory; max: 0; color: Theme.good }
                }
            }
        }

        StatCard {
            id: batCard
            readonly property bool charging: Stats.batteryStatus === "Charging" || Stats.batteryStatus === "Full"
            glyph: charging ? Theme.iCharging : Theme.iBattery
            title: "Battery"
            value: Stats.battery >= 0 ? Stats.battery + "%" : "—"
            tint: Stats.battery >= 0 && Stats.battery <= 15 && !charging ? Theme.bad : charging ? Theme.good : Theme.accent
            Row {
                anchors.fill: parent
                spacing: 14
                visible: Stats.battery >= 0
                Ring { width: 84; height: 84; value: Stats.battery / 100; color: batCard.tint; label: Stats.battery + "%" }
                Txt {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Stats.batteryStatus === "Not charging" ? "Plugged in" : Stats.batteryStatus
                    color: Theme.subtext
                }
            }
            Txt { anchors.centerIn: parent; visible: Stats.battery < 0; text: "No battery"; color: Theme.dim }
        }
    }
}
