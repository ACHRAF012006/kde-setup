import QtQuick
import Quickshell.Services.UPower
import qs

// Power: the battery, the power profile, keep awake, and other devices' batteries.
Item {
    id: page
    implicitHeight: col.implicitHeight

    function batteryGlyph(p, charging) {
        if (charging) return Theme.icon(0xF0084)                 // battery-charging
        const steps = [0xF008E, 0xF007A, 0xF007B, 0xF007C, 0xF007D, 0xF007E, 0xF007F, 0xF0080, 0xF0081, 0xF0082, 0xF0079]
        return Theme.icon(steps[Math.max(0, Math.min(10, Math.round(p * 10)))])
    }
    function gadgetGlyph(t) {
        return t === UPowerDeviceType.Mouse ? Theme.icon(0xF037D)
            : t === UPowerDeviceType.Keyboard ? Theme.icon(0xF030C)
            : t === UPowerDeviceType.Headset || t === UPowerDeviceType.Headphones ? Theme.iHeadphones
            : t === UPowerDeviceType.GamingInput ? Theme.icon(0xF0297)
            : t === UPowerDeviceType.Phone ? Theme.icon(0xF011C)
            : t === UPowerDeviceType.Pen ? Theme.icon(0xF03EB)
            : t === UPowerDeviceType.Speakers ? Theme.iSpeaker
            : Theme.icon(0xF0079)
    }

    Column {
        id: col
        width: parent.width
        spacing: 8

        // ---- the laptop battery
        Rectangle {
            visible: Power.hasBattery
            width: parent.width
            height: 92
            radius: Theme.radiusSmall
            color: Theme.card
            border.width: 1
            border.color: Theme.border
            Rectangle {
                id: badge
                x: 14; anchors.verticalCenter: parent.verticalCenter
                width: 52; height: 52; radius: 14
                color: Power.percent < 0.15 && !Power.charging ? Qt.rgba(218 / 255, 68 / 255, 83 / 255, 0.2) : Theme.accentSoft
                Icon {
                    anchors.centerIn: parent
                    text: page.batteryGlyph(Power.percent, Power.charging)
                    size: 26
                    color: Power.percent < 0.15 && !Power.charging ? Theme.bad : Power.charging || Power.full ? Theme.good : Theme.accent
                }
            }
            Column {
                anchors.left: badge.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Row {
                    spacing: 10
                    Txt { text: Math.round(Power.percent * 100) + "%"; font.family: Theme.mono; font.pixelSize: 24; font.weight: Font.Bold }
                    Txt { anchors.baseline: parent.children[0].baseline; text: Power.status; color: Theme.subtext; font.pixelSize: 12 }
                }
                Rectangle {
                    width: parent.width; height: 6; radius: 3
                    color: Theme.track
                    Rectangle {
                        width: Math.max(6, parent.width * Power.percent); height: 6; radius: 3
                        color: Power.percent < 0.15 && !Power.charging ? Theme.bad : Power.charging || Power.full ? Theme.good : Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.anim } }
                    }
                }
                Txt {
                    visible: Power.battery && Power.battery.healthSupported
                    text: "Health " + Math.round(Power.battery ? Power.battery.healthPercentage : 0) + "%"
                        + (Power.battery && Math.abs(Power.battery.changeRate) > 0.1 ? "  ·  " + Math.abs(Power.battery.changeRate).toFixed(1) + " W" : "")
                    color: Theme.dim
                    font.pixelSize: 11
                    font.family: Theme.mono
                }
            }
        }

        // ---- power profile
        SectionTitle { text: "POWER MODE"; visible: PowerProfiles.profile !== undefined }
        Segmented {
            width: parent.width
            model: PowerProfiles.hasPerformanceProfile
                ? [{ name: "Saver", icon: Theme.icon(0xF032A) }, { name: "Balanced", icon: Theme.icon(0xF05D1) }, { name: "Performance", icon: Theme.icon(0xF04C5) }]
                : [{ name: "Saver", icon: Theme.icon(0xF032A) }, { name: "Balanced", icon: Theme.icon(0xF05D1) }]
            current: PowerProfiles.profile === PowerProfile.PowerSaver ? 0 : PowerProfiles.profile === PowerProfile.Performance ? 2 : 1
            onPicked: i => PowerProfiles.profile = i === 0 ? PowerProfile.PowerSaver : i === 2 ? PowerProfile.Performance : PowerProfile.Balanced
        }
        Txt {
            visible: PowerProfiles.degradationReason !== PerformanceDegradationReason.None
            width: parent.width
            wrapMode: Text.Wrap
            text: "Performance is held back: " + (PowerProfiles.degradationReason === PerformanceDegradationReason.HighTemperature ? "the computer is hot." : "a person is on the lap (sensor).")
            color: Theme.warn
            font.pixelSize: 11
        }

        // ---- keep awake
        Rectangle {
            width: parent.width
            height: 54
            radius: Theme.radiusSmall
            color: Power.keepAwake ? Theme.accentSoft : Theme.card
            border.width: 1
            border.color: Theme.border
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
            Rectangle {
                id: cup
                x: 12; anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 32; radius: 10
                color: Theme.track
                Icon { anchors.centerIn: parent; text: Theme.icon(0xF0176); size: 16; color: Power.keepAwake ? Theme.accent : Theme.subtext }
            }
            Column {
                anchors.left: cup.right; anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1
                Txt { text: "Keep awake"; font.pixelSize: 13; font.weight: Font.DemiBold }
                Txt { text: Power.keepAwake ? "No sleep or screen lock until you turn this off" : "Blocks sleep and screen locking"; font.pixelSize: 11; color: Theme.subtext }
            }
            Toggle {
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                on: Power.keepAwake
                onToggled: Power.keepAwake = !Power.keepAwake
            }
        }

        // ---- other batteries
        SectionTitle { text: "DEVICES"; visible: Power.gadgets.length > 0 }
        Repeater {
            model: Power.gadgets
            Rectangle {
                required property var modelData
                width: col.width
                height: 44
                radius: Theme.radiusSmall
                color: Theme.card
                border.width: 1
                border.color: Theme.border
                Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; text: page.gadgetGlyph(modelData.type); size: 16; color: Theme.subtext }
                Txt {
                    x: 42; anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 120
                    text: modelData.model || UPowerDeviceType.toString(modelData.type)
                    elide: Text.ElideRight
                    font.pixelSize: 13
                }
                Txt {
                    anchors.right: parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(Power.frac(modelData.percentage) * 100) + "%"
                    font.family: Theme.mono
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Power.frac(modelData.percentage) < 0.15 ? Theme.bad : Theme.text
                }
            }
        }
    }
}
