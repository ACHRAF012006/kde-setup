import QtQuick
import qs

// Brightness: a slider per screen (all together when there are several), and the night light.
Item {
    id: page
    implicitHeight: col.implicitHeight

    function screenGlyph(s) { return s.internal ? Theme.icon(0xF0322) : Theme.iMonitor }
    readonly property real average: {
        const l = Bright.screens
        if (!l.length) return 0
        return l.reduce((a, s) => a + s.value, 0) / l.length
    }

    Column {
        id: col
        width: parent.width
        spacing: 8

        // ---- screens
        SectionTitle { text: "SCREENS" }
        Txt {
            visible: Bright.screens.length === 0
            width: parent.width
            text: "No screen here lets its brightness be changed from the computer."
            wrapMode: Text.Wrap
            color: Theme.subtext
            font.pixelSize: 12
        }
        // several screens: one slider for all of them
        Rectangle {
            visible: Bright.screens.length > 1
            width: parent.width
            height: 64
            radius: Theme.radiusSmall
            color: Theme.card
            border.width: 1
            border.color: Theme.border
            Txt { x: 12; y: 9; text: "All screens"; font.pixelSize: 13; font.weight: Font.DemiBold }
            LevelSlider {
                x: 12; y: 28
                width: parent.width - 24
                glyph: Theme.icon(0xF00DF)
                value: page.average
                minimum: 0.01
                onMoved: v => Bright.setAll(v)
            }
        }
        Repeater {
            model: Bright.screens
            Rectangle {
                required property var modelData
                width: col.width
                height: 64
                radius: Theme.radiusSmall
                color: Theme.card
                border.width: 1
                border.color: Theme.border
                Row {
                    x: 12; y: 9
                    spacing: 6
                    Icon { text: page.screenGlyph(modelData); size: 13; color: Theme.subtext; anchors.verticalCenter: parent.verticalCenter }
                    Txt { text: modelData.internal ? "Built-in screen" : modelData.label; font.pixelSize: 13; font.weight: Font.DemiBold; elide: Text.ElideRight; width: col.width - 60 }
                }
                LevelSlider {
                    x: 12; y: 28
                    width: parent.width - 24
                    glyph: Theme.icon(0xF00DF)
                    value: modelData.value
                    minimum: 0.01
                    onMoved: v => Bright.setScreen(modelData.name, v)
                }
            }
        }

        // ---- night light
        SectionTitle { text: "NIGHT LIGHT"; visible: Bright.nightAvailable }
        Rectangle {
            visible: Bright.nightAvailable
            width: parent.width
            height: nightCol.implicitHeight + 22
            radius: Theme.radiusSmall
            color: Bright.nightRunning ? Qt.rgba(246 / 255, 116 / 255, 0, 0.10) : Theme.card
            border.width: 1
            border.color: Bright.nightRunning ? Qt.rgba(246 / 255, 116 / 255, 0, 0.35) : Theme.border
            Behavior on color { ColorAnimation { duration: Theme.anim } }
            Column {
                id: nightCol
                x: 12; y: 11
                width: parent.width - 24
                spacing: 10
                Item {
                    width: parent.width
                    height: 34
                    Rectangle {
                        id: moon
                        width: 34; height: 34; radius: 10
                        color: Bright.nightOn ? Qt.rgba(246 / 255, 116 / 255, 0, 0.22) : Theme.track
                        Icon { anchors.centerIn: parent; text: Theme.icon(0xF0594); size: 17; color: Bright.nightOn ? Theme.warn : Theme.subtext }
                    }
                    Column {
                        anchors.left: moon.right
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Txt { text: "Night light"; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Txt {
                            text: !Bright.nightOn ? "Off"
                                : Bright.nightRunning && Bright.currentTemp < 6400 ? "Warming the screen · " + Bright.currentTemp + " K"
                                : Bright.nightMode === "Constant" ? "On" : "On from sunset to sunrise"
                            font.pixelSize: 11
                            color: Theme.subtext
                        }
                    }
                    Toggle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        on: Bright.nightOn
                        onToggled: Bright.setNight(!Bright.nightOn)
                    }
                }
                Segmented {
                    visible: Bright.nightOn
                    width: parent.width
                    model: [{ name: "Sunset to sunrise", icon: Theme.icon(0xF059C) }, { name: "Always", icon: Theme.icon(0xF0594) }]
                    current: Bright.nightMode === "Constant" ? 1 : 0
                    onPicked: i => Bright.setNightMode(i === 1 ? "Constant" : "Automatic")
                }
                // warmth: 6500 K (none) .. 2500 K (very warm)
                LevelSlider {
                    visible: Bright.nightOn
                    width: parent.width
                    glyph: Theme.icon(0xF050F)
                    value: (6500 - Bright.nightTemp) / 4000
                    onMoved: v => Bright.setNightTemp(Math.round((6500 - v * 4000) / 100) * 100)
                }
            }
        }
    }
}
