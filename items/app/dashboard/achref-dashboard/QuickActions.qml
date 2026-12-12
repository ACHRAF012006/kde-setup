import QtQuick

// Toggles (Wi-Fi, Bluetooth, Hotspot) and session buttons (Lock, Sleep, Power)
Grid {
    id: qa
    columns: 3
    rowSpacing: 8
    columnSpacing: 8
    readonly property real tile: (width - 2 * columnSpacing) / 3

    component Tile: Rectangle {
        id: t
        property string glyph
        property string label
        property bool on: false
        property bool available: true
        signal activated()
        width: qa.tile
        height: 60
        radius: Theme.radiusSmall
        opacity: available ? 1 : 0.35
        activeFocusOnTab: available
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.onPressAction: if (available) activated()
        Keys.onReturnPressed: if (available) activated()
        Keys.onSpacePressed: if (available) activated()
        color: on ? Theme.accentSoft : mouse.containsMouse ? Theme.cardHover : Theme.card
        border.width: 1
        border.color: activeFocus ? Theme.accentInk : on ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45) : Theme.border
        scale: mouse.pressed && !Theme.reduceMotion ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: Theme.animFast } }
        Behavior on scale { NumberAnimation { duration: Theme.animFast } }
        Column {
            anchors.centerIn: parent
            spacing: 3
            Icon { anchors.horizontalCenter: parent.horizontalCenter; text: t.glyph; size: 19; color: t.on ? Theme.accentInk : Theme.text }
            Txt {
                anchors.horizontalCenter: parent.horizontalCenter
                text: t.label
                font.pixelSize: 10
                color: t.on ? Theme.text : Theme.subtext
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: t.available
            cursorShape: Qt.PointingHandCursor
            onClicked: t.activated()
        }
    }

    Tile { glyph: Stats.wifiOn ? Theme.iWifi : Theme.iWifiOff; label: "Wi-Fi"; on: Stats.wifiOn; onActivated: Stats.toggleWifi() }
    Tile { glyph: Stats.btOn ? Theme.iBt : Theme.iBtOff; label: "Bluetooth"; on: Stats.btOn; available: Stats.btAvailable; onActivated: Stats.toggleBluetooth() }
    Tile { glyph: Theme.iHotspot; label: "Hotspot"; on: Stats.hotspotOn; available: Stats.hotspotAvailable; onActivated: Stats.toggleHotspot() }
    Tile { glyph: Theme.iLock; label: "Lock"; onActivated: Stats.lock() }
    Tile { glyph: Theme.iSleep; label: "Sleep"; onActivated: Stats.sleep() }
    Tile { glyph: Theme.iPower; label: "Power"; onActivated: Stats.power() }
}
