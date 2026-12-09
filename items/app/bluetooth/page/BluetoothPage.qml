import QtQuick
import Quickshell.Bluetooth
import qs

// Bluetooth: on/off, connected and paired devices (connect, disconnect, forget), and new devices nearby.
Item {
    id: page
    implicitHeight: Math.min(560, body.implicitHeight)

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter && adapter.enabled
    readonly property var all: adapter ? adapter.devices.values : []
    readonly property var connected: all.filter(d => d.connected)
    readonly property var paired: all.filter(d => d.paired && !d.connected)
    readonly property var nearby: all.filter(d => !d.paired && !d.connected && (d.name || "") !== "")
        .sort((a, b) => (a.name || "").localeCompare(b.name || ""))

    // stop scanning when the page goes away
    Component.onDestruction: if (adapter && adapter.discovering) adapter.discovering = false

    function glyphFor(icon) {
        const i = icon || ""
        return i.indexOf("headset") >= 0 || i.indexOf("headphone") >= 0 ? Theme.iHeadphones
            : i.indexOf("audio") >= 0 ? Theme.iSpeaker
            : i.indexOf("mouse") >= 0 ? Theme.icon(0xF037D)
            : i.indexOf("keyboard") >= 0 ? Theme.icon(0xF030C)
            : i.indexOf("phone") >= 0 ? Theme.icon(0xF011C)
            : i.indexOf("computer") >= 0 ? Theme.icon(0xF0322)
            : i.indexOf("joystick") >= 0 || i.indexOf("gaming") >= 0 ? Theme.icon(0xF0297)
            : i.indexOf("watch") >= 0 ? Theme.icon(0xF0897)
            : Theme.icon(0xF00AF)
    }
    function battery(d) { return d.battery > 1 ? Math.round(d.battery) : Math.round(d.battery * 100) }

    Flickable {
        anchors.fill: parent
        contentHeight: body.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: body
            width: parent.width
            spacing: 8

            // ---- no adapter
            Txt {
                visible: !page.adapter
                width: parent.width
                wrapMode: Text.Wrap
                text: "No Bluetooth adapter found. If this computer has one, it may be switched off in the firmware or by a hardware switch."
                color: Theme.subtext
                font.pixelSize: 12
            }

            // ---- on/off
            Rectangle {
                visible: !!page.adapter
                width: parent.width
                height: 58
                radius: Theme.radiusSmall
                color: page.on ? Theme.accentSoft : Theme.card
                border.width: 1
                border.color: Theme.border
                Behavior on color { ColorAnimation { duration: Theme.animFast } }
                Rectangle {
                    id: bt
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 34; radius: 10
                    color: Theme.track
                    Icon { anchors.centerIn: parent; text: page.on ? Theme.icon(0xF00AF) : Theme.icon(0xF00B2); size: 17; color: page.on ? Theme.accent : Theme.subtext }
                }
                Column {
                    anchors.left: bt.right; anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Txt { text: "Bluetooth"; font.pixelSize: 13; font.weight: Font.DemiBold }
                    Txt {
                        text: !page.adapter ? "" : page.adapter.state === BluetoothAdapterState.Blocked ? "Blocked (airplane mode?)"
                            : !page.on ? "Off"
                            : page.connected.length === 1 ? "Connected to " + (page.connected[0].name || "a device")
                            : page.connected.length > 1 ? page.connected.length + " devices connected"
                            : "On · " + (page.adapter.name || "")
                        font.pixelSize: 11
                        color: Theme.subtext
                    }
                }
                Toggle {
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    on: page.on
                    onToggled: page.adapter.enabled = !page.adapter.enabled
                }
            }

            // ---- connected and paired
            SectionTitle { text: "YOUR DEVICES"; visible: page.on && page.connected.length + page.paired.length > 0 }
            Repeater { model: page.on ? page.connected.concat(page.paired) : []; DeviceRow {} }

            // ---- nearby
            SectionTitle {
                visible: page.on
                text: "NEARBY"
                IconButton {
                    implicitWidth: 26; implicitHeight: 26; square: true; glyphSize: 13
                    glyph: Theme.icon(0xF0450)
                    checked: page.adapter && page.adapter.discovering
                    onClicked: page.adapter.discovering = !page.adapter.discovering
                    RotationAnimation on rotation {
                        running: page.adapter && page.adapter.discovering
                        from: 0; to: 360; duration: 1200; loops: Animation.Infinite
                        onRunningChanged: if (!running) parent.rotation = 0
                    }
                }
            }
            Txt {
                visible: page.on && page.nearby.length === 0
                width: parent.width
                wrapMode: Text.Wrap
                text: page.adapter && page.adapter.discovering ? "Looking for devices… Put yours in pairing mode."
                    : "Press the search button to find new devices."
                color: Theme.dim
                font.pixelSize: 12
            }
            Repeater { model: page.on ? page.nearby : []; DeviceRow {} }
        }
    }

    component DeviceRow: Rectangle {
        id: row
        required property var modelData
        readonly property bool busy: modelData.state === BluetoothDeviceState.Connecting
            || modelData.state === BluetoothDeviceState.Disconnecting || modelData.pairing
        width: body.width
        height: 52
        radius: Theme.radiusSmall
        color: modelData.connected ? Theme.accentSoft : hover.hovered ? Theme.cardHover : Theme.card
        border.width: 1
        border.color: modelData.connected ? Qt.rgba(61 / 255, 174 / 255, 233 / 255, 0.35) : Theme.border
        HoverHandler { id: hover }
        // connect right after pairing, like Plasma does
        Connections {
            target: row.modelData
            function onPairedChanged() { if (row.modelData.paired && !row.modelData.connected) row.modelData.connect() }
        }

        Rectangle {
            id: ic
            x: 10; anchors.verticalCenter: parent.verticalCenter
            width: 32; height: 32; radius: 10
            color: Theme.track
            Icon { anchors.centerIn: parent; text: page.glyphFor(row.modelData.icon); size: 16; color: row.modelData.connected ? Theme.accent : Theme.subtext }
        }
        Column {
            anchors.left: ic.right; anchors.leftMargin: 10
            anchors.right: actions.left; anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Txt { width: parent.width; text: row.modelData.name || row.modelData.address; elide: Text.ElideRight; font.pixelSize: 13; font.weight: row.modelData.connected ? Font.DemiBold : Font.Normal }
            Txt {
                width: parent.width
                elide: Text.ElideRight
                font.pixelSize: 11
                color: Theme.subtext
                text: row.modelData.pairing ? "Pairing… confirm on the device if asked"
                    : row.modelData.state === BluetoothDeviceState.Connecting ? "Connecting…"
                    : row.modelData.state === BluetoothDeviceState.Disconnecting ? "Disconnecting…"
                    : row.modelData.connected ? "Connected" + (row.modelData.batteryAvailable ? " · battery " + page.battery(row.modelData) + "%" : "")
                    : row.modelData.paired ? "Paired" : "Not paired"
            }
        }
        Row {
            id: actions
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            IconButton {
                visible: row.modelData.paired && !row.busy && hover.hovered
                implicitWidth: 28; implicitHeight: 28; square: true; glyphSize: 13
                glyph: Theme.icon(0xF0A7A)
                onClicked: row.modelData.forget()
            }
            Rectangle {
                width: label.implicitWidth + 20; height: 28; radius: 9
                color: row.busy ? Theme.track : row.modelData.connected ? Theme.track : Theme.accent
                opacity: row.busy ? 0.6 : 1
                Txt {
                    id: label
                    anchors.centerIn: parent
                    text: row.busy ? "…" : row.modelData.connected ? "Disconnect" : row.modelData.paired ? "Connect" : "Pair"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: row.modelData.connected ? Theme.text : "#ffffff"
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !row.busy
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const d = row.modelData
                        if (d.connected) d.disconnect()
                        else if (d.paired) d.connect()
                        else { d.trusted = true; d.pair() }
                    }
                }
            }
        }
    }
}
