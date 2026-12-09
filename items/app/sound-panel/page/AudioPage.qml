import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs

// The volume mixer: output and input devices (click one to make it the default), and per-app volume.
// Each app's volume is remembered (by app name) and put back whenever it plays again; apps that
// have played sound stay in the list while they're running, even when they're silent.
Item {
    id: page
    implicitHeight: Math.min(440, body.implicitHeight)

    readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []
    readonly property var outputs: nodes.filter(n => n.audio && !n.isStream && n.isSink)
    readonly property var inputs: nodes.filter(n => n.audio && !n.isStream && !n.isSink)
    // apps playing sound. (Not by "media.class": a node's properties stay empty until it's tracked,
    // and it's only tracked once it's in this list. isSink is known up front: true for playback.)
    readonly property var apps: nodes.filter(n => n.audio && n.isStream && n.isSink)
    PwObjectTracker { objects: page.outputs.concat(page.inputs, page.apps) }

    property int view: 0          // 0 devices, 1 apps

    // remembered volumes (AppVolumes.qml): list running-but-silent apps while the Apps tab is open
    Binding { target: AppVolumes; property: "watchRunning"; value: page.visible && page.view === 1 }
    readonly property var idleApps: AppVolumes.idleApps

    component SectionTitle: Txt {
        width: parent ? parent.width : 0
        height: 22
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.letterSpacing: 1
        color: Theme.dim
    }

    // a device: radio + icon + name, and its volume
    component DeviceCard: Rectangle {
        id: dc
        required property var modelData
        readonly property bool isDefault: modelData.isSink ? modelData === Pipewire.defaultAudioSink
                                                           : modelData === Pipewire.defaultAudioSource
        width: parent ? parent.width : 0
        height: 82
        radius: Theme.radiusSmall
        color: isDefault ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
             : hover.hovered ? Theme.cardHover : Theme.card
        border.width: 1
        border.color: isDefault ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.border
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.animFast } }
        HoverHandler { id: hover }

        function deviceName(n) { return (n.description || n.nickname || n.name || "").trim() || (n.isSink ? "Speakers" : "Microphone") }
        function deviceGlyph(n) {
            const id = (n.name || "").toLowerCase()
            if (!n.isSink) return Theme.iMic
            if (id.indexOf("bluez") >= 0) return Theme.iHeadphones
            if (id.indexOf("hdmi") >= 0 || (n.description || "").toLowerCase().indexOf("hdmi") >= 0) return Theme.iMonitor
            return Theme.iSpeaker
        }

        Item {
            id: head
            x: 12; y: 10
            width: parent.width - 24
            height: 26
            // radio
            Rectangle {
                id: radio
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18; radius: 9
                color: "transparent"
                border.width: 2
                border.color: dc.isDefault ? Theme.accent : Theme.dim
                Rectangle {
                    anchors.centerIn: parent
                    width: 8; height: 8; radius: 4
                    color: Theme.accent
                    scale: dc.isDefault ? 1 : 0
                    Behavior on scale { NumberAnimation { duration: Theme.anim; easing.type: Easing.OutBack } }
                }
            }
            Icon {
                id: glyph
                anchors.left: radio.right
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: dc.deviceGlyph(dc.modelData)
                size: 15
                color: dc.isDefault ? Theme.accent : Theme.subtext
            }
            Txt {
                anchors.left: glyph.right
                anchors.leftMargin: 8
                anchors.right: badge.visible ? badge.left : parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: dc.deviceName(dc.modelData)
                font.weight: dc.isDefault ? Font.DemiBold : Font.Normal
            }
            Rectangle {
                id: badge
                visible: dc.isDefault
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: badgeText.implicitWidth + 14
                height: 20
                radius: 6
                color: Theme.accentSoft
                Txt { id: badgeText; anchors.centerIn: parent; text: "Default"; font.pixelSize: 10; font.family: Theme.mono; color: Theme.accent }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: dc.isDefault ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: {
                    if (dc.modelData.isSink) Pipewire.preferredDefaultAudioSink = dc.modelData
                    else Pipewire.preferredDefaultAudioSource = dc.modelData
                }
            }
        }
        VolumeSlider {
            x: 12
            anchors.top: head.bottom
            anchors.topMargin: 8
            width: parent.width - 24
            node: dc.modelData
            input: !dc.modelData.isSink
        }
    }

    // an app that's playing sound
    component AppCard: Rectangle {
        id: ac
        required property var modelData
        readonly property var props: modelData.properties || {}
        readonly property string appName: props["application.name"] || modelData.description || modelData.name || "App"
        readonly property string mediaName: props["media.name"] || ""
        readonly property string iconName: props["application.icon-name"] || (props["application.process.binary"] || "").toLowerCase()
        width: parent ? parent.width : 0
        height: 82
        radius: Theme.radiusSmall
        color: hover.hovered ? Theme.cardHover : Theme.card
        border.width: 1
        border.color: Theme.border
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        HoverHandler { id: hover }

        Item {
            id: ahead
            x: 12; y: 8
            width: parent.width - 24
            height: 30
            Image {
                id: appIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24
                sourceSize: Qt.size(48, 48)
                source: ac.iconName ? Quickshell.iconPath(ac.iconName, true) : ""
                visible: status === Image.Ready
            }
            Rectangle {
                anchors.centerIn: appIcon
                width: 24; height: 24; radius: 7
                visible: !appIcon.visible
                color: Theme.accentSoft
                Icon { anchors.centerIn: parent; text: Theme.iMusic; size: 13; color: Theme.accent }
            }
            Column {
                anchors.left: appIcon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                Txt { width: parent.width; text: ac.appName; font.weight: Font.DemiBold }
                Txt { width: parent.width; visible: text !== "" && text !== ac.appName; text: ac.mediaName; font.pixelSize: 11; color: Theme.subtext }
            }
        }
        VolumeSlider {
            x: 12
            anchors.top: ahead.bottom
            anchors.topMargin: 6
            width: parent.width - 24
            node: ac.modelData
        }
    }

    // a running app with no sound right now: its saved volume, applied when it plays again
    component IdleAppCard: Rectangle {
        id: ic
        required property var modelData
        readonly property real volume: modelData.volume !== undefined ? modelData.volume : 1
        readonly property bool muted: !!modelData.muted
        width: parent ? parent.width : 0
        height: 82
        radius: Theme.radiusSmall
        color: ihover.hovered ? Theme.cardHover : Theme.card
        border.width: 1
        border.color: Theme.border
        opacity: 0.75
        HoverHandler { id: ihover }
        Item {
            id: ihead
            x: 12; y: 8
            width: parent.width - 24
            height: 30
            Image {
                id: iicon
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24
                sourceSize: Qt.size(48, 48)
                source: ic.modelData.icon ? Quickshell.iconPath(ic.modelData.icon, true) : ""
                visible: status === Image.Ready
            }
            Rectangle {
                anchors.centerIn: iicon
                width: 24; height: 24; radius: 7
                visible: !iicon.visible
                color: Theme.accentSoft
                Icon { anchors.centerIn: parent; text: Theme.iMusic; size: 13; color: Theme.accent }
            }
            Column {
                anchors.left: iicon.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                Txt { width: parent.width; text: ic.modelData.name || ic.modelData.key; font.weight: Font.DemiBold }
                Txt { width: parent.width; text: "Not playing"; font.pixelSize: 11; color: Theme.dim }
            }
        }
        // the same look as VolumeSlider, without a live stream behind it
        Item {
            x: 12
            anchors.top: ihead.bottom
            anchors.topMargin: 6
            width: parent.width - 24
            height: 30
            IconButton {
                id: imute
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 30; implicitHeight: 30
                square: true
                glyphSize: 15
                checked: ic.muted
                glyph: ic.muted || ic.volume <= 0.001 ? Theme.iVolMute
                     : ic.volume < 0.34 ? Theme.iVolLow : ic.volume < 0.67 ? Theme.iVolMed : Theme.iVolHigh
                onClicked: AppVolumes.remember(ic.modelData.key, { muted: !ic.muted })
            }
            Txt {
                id: ipct
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 40
                horizontalAlignment: Text.AlignRight
                text: Math.round(ic.volume * 100) + "%"
                font.family: Theme.mono
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: ic.muted ? Theme.dim : Theme.text
            }
            Item {
                id: itrack
                anchors.left: imute.right
                anchors.leftMargin: 12
                anchors.right: ipct.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                height: 22
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 6; radius: 3; color: Theme.track }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    height: 6; radius: 3
                    width: Math.max(6, itrack.width * ic.volume)
                    color: ic.muted ? Theme.dim : Theme.accent
                }
                Rectangle {
                    width: 14; height: 14; radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(itrack.width - width, itrack.width * ic.volume - width / 2))
                    color: "#ffffff"
                    border.width: 3
                    border.color: ic.muted ? Theme.dim : Theme.accent
                }
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    function set(m) { AppVolumes.remember(ic.modelData.key, { volume: Math.round(Math.max(0, Math.min(1, (m.x - 4) / itrack.width)) * 100) / 100 }) }
                    onPressed: m => set(m)
                    onPositionChanged: m => { if (pressed) set(m) }
                    onWheel: w => AppVolumes.remember(ic.modelData.key, { volume: Math.max(0, Math.min(1, Math.round((ic.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)) * 20) / 20)) })
                }
            }
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        Column {
            id: body
            width: page.width
            spacing: 8

            Segmented {
                width: parent.width
                model: [{ name: "Devices", icon: Theme.iSpeaker }, { name: "Apps", icon: Theme.iApps }]
                current: page.view
                onPicked: i => page.view = i
            }

            // ---- devices
            Column {
                visible: page.view === 0
                width: parent.width
                spacing: 8
                SectionTitle { text: "OUTPUT" }
                Repeater { model: page.outputs; DeviceCard {} }
                SectionTitle { text: "INPUT"; visible: page.inputs.length > 0 }
                Repeater { model: page.inputs; DeviceCard {} }
            }

            // ---- apps
            Column {
                visible: page.view === 1
                width: parent.width
                spacing: 8
                Repeater { model: page.apps; AppCard {} }
                Repeater { model: page.idleApps; IdleAppCard {} }
                Item {
                    visible: page.apps.length === 0 && page.idleApps.length === 0
                    width: parent.width
                    height: 120
                    Column {
                        anchors.centerIn: parent
                        spacing: 6
                        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.iVolMute; size: 30; color: Theme.dim }
                        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "No apps are playing sound"; color: Theme.dim }
                    }
                }
            }
        }
    }
}
