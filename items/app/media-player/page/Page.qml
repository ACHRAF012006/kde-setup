import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import Quickshell.Services.Mpris
import qs

Item {
    id: page
    readonly property string title: "Media Player"
    readonly property string glyph: Theme.iMusic
    readonly property var settings: []
    readonly property var players: Mpris.players.values
    property string selected: ""
    readonly property var player: players.find(p => p.dbusName === selected)
        || players.find(p => p.isPlaying) || players[0] || null
    readonly property real duration: player && player.lengthSupported ? player.length : 0
    property real position: 0
    implicitHeight: card.implicitHeight

    function updatePosition() {
        position = player && player.positionSupported ? player.position : 0
    }

    function time(seconds) {
        const s = Math.max(0, Math.floor(seconds))
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0")
    }

    onPlayerChanged: updatePosition()
    Connections {
        target: page.player
        function onPositionChanged() { page.updatePosition() }
        function onTrackChanged() { page.updatePosition() }
    }
    Timer {
        interval: 500
        running: !!page.player && page.player.isPlaying && page.duration > 0
        repeat: true
        onTriggered: page.updatePosition()
    }

    component TransportButton: QQC2.Button {
        id: control
        required property string symbol
        property bool primary: false
        implicitWidth: primary ? 48 : 38
        implicitHeight: implicitWidth
        contentItem: Icon {
            text: control.symbol
            size: control.primary ? 22 : 18
            color: !control.enabled ? Theme.dim : control.primary ? Theme.onAccent : Theme.text
        }
        background: Rectangle {
            radius: width / 2
            color: control.primary && control.enabled ? Theme.accent
                : control.enabled && (control.hovered || control.down) ? Theme.cardHover : Theme.card
            border.width: 1
            border.color: control.visualFocus ? Theme.accentInk : Theme.border
            Behavior on color { ColorAnimation { duration: Theme.animFast } }
        }
    }

    Rectangle {
        id: card
        width: parent.width
        implicitHeight: content.implicitHeight + 32
        height: implicitHeight
        radius: Theme.radiusSmall
        color: Theme.card
        border.width: 1
        border.color: Theme.border

        ColumnLayout {
            id: content
            x: 16; y: 16
            width: parent.width - 32
            spacing: 12

            RowLayout {
                spacing: 14
                Rectangle {
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    radius: Theme.radiusSmall
                    color: Theme.accentSoft
                    Icon { anchors.centerIn: parent; text: Theme.iMusic; color: Theme.accentInk; size: 25 }
                    Image {
                        anchors.fill: parent
                        anchors.margins: 3
                        source: page.player ? page.player.trackArtUrl : ""
                        sourceSize.width: 128
                        sourceSize.height: 128
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        clip: true
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Txt {
                        Layout.fillWidth: true
                        text: page.player ? (page.player.trackTitle || page.player.identity) : "No media playing"
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Txt {
                        Layout.fillWidth: true
                        text: page.player ? (page.player.trackArtist || page.player.identity) : "Play something in a browser or media app."
                        color: Theme.subtext
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
            }

            RowLayout {
                visible: page.duration > 0 && !!page.player && page.player.positionSupported
                spacing: 8
                Txt { text: page.time(seek.pressed ? seek.value : page.position); color: Theme.subtext; font.family: Theme.mono }
                QQC2.Slider {
                    id: seek
                    Layout.fillWidth: true
                    to: Math.max(1, page.duration)
                    enabled: !!page.player && page.player.canSeek
                    property var dragPlayer: null
                    property bool pendingSeek: false
                    Accessible.name: "Playback position"
                    implicitHeight: 24
                    background: Rectangle {
                        x: seek.leftPadding
                        y: (seek.height - height) / 2
                        width: seek.availableWidth
                        height: 4
                        radius: 2
                        color: Theme.track
                        Rectangle {
                            width: parent.width * seek.visualPosition
                            height: parent.height
                            radius: parent.radius
                            color: Theme.accent
                        }
                    }
                    handle: Rectangle {
                        x: seek.leftPadding + seek.visualPosition * (seek.availableWidth - width)
                        y: (seek.height - height) / 2
                        width: 12; height: 12; radius: 6
                        color: seek.enabled ? Theme.accent : Theme.subtext
                        border.width: seek.visualFocus ? 2 : 0
                        border.color: Theme.text
                    }

                    function commit() {
                        if (page.player && page.player.canSeek) {
                            page.player.position = value
                            page.position = value
                        }
                    }

                    onMoved: {
                        if (pressed) pendingSeek = true
                        else commit()
                    }
                    onPressedChanged: {
                        if (pressed) {
                            dragPlayer = page.player
                        } else {
                            if (pendingSeek && dragPlayer === page.player) commit()
                            pendingSeek = false
                            dragPlayer = null
                            value = page.position
                        }
                    }
                    Connections {
                        target: page
                        function onPositionChanged() {
                            if (!seek.pressed) seek.value = page.position
                        }
                    }
                }
                Txt { text: page.time(page.duration); color: Theme.subtext; font.family: Theme.mono }
            }

            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                visible: !!page.player
                spacing: 10
                TransportButton {
                    symbol: Theme.iPrev
                    Accessible.name: "Previous track"
                    enabled: !!page.player && page.player.canGoPrevious
                    onClicked: if (page.player) page.player.previous()
                }
                TransportButton {
                    primary: true
                    symbol: page.player && page.player.isPlaying ? Theme.iPause : Theme.iPlay
                    Accessible.name: page.player && page.player.isPlaying ? "Pause" : "Play"
                    enabled: !!page.player && page.player.canTogglePlaying
                    onClicked: if (page.player) page.player.togglePlaying()
                }
                TransportButton {
                    symbol: Theme.iNext
                    Accessible.name: "Next track"
                    enabled: !!page.player && page.player.canGoNext
                    onClicked: if (page.player) page.player.next()
                }
            }

            ColumnLayout {
                id: sources
                property bool expanded: false
                Layout.fillWidth: true
                visible: page.players.length > 1
                spacing: 4
                onVisibleChanged: if (!visible) expanded = false

                QQC2.Button {
                    id: sourceToggle
                    Layout.fillWidth: true
                    implicitHeight: 34
                    leftPadding: 10
                    rightPadding: 28
                    checkable: true
                    checked: sources.expanded
                    text: page.selected && page.player && page.player.dbusName === page.selected
                        ? page.player.identity : "Automatic"
                    Accessible.name: "Media source, " + text
                    onClicked: sources.expanded = !sources.expanded
                    contentItem: Txt { text: sourceToggle.text; color: Theme.text }
                    background: Rectangle {
                        radius: Theme.radiusSmall
                        color: sourceToggle.hovered || sources.expanded ? Theme.cardHover : Theme.card
                        border.width: 1
                        border.color: sourceToggle.visualFocus ? Theme.accent : Theme.border

                        Txt {
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            height: parent.height
                            text: sources.expanded ? "▴" : "▾"
                            color: Theme.subtext
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(120, choices.contentHeight) + 8
                    visible: sources.expanded
                    radius: Theme.radiusSmall
                    color: Theme.card
                    border.width: 1
                    border.color: Theme.border

                    ListView {
                        id: choices
                        anchors.fill: parent
                        anchors.margins: 4
                        clip: true
                        spacing: 2
                        model: [{ name: "Automatic", key: "" }].concat(
                            page.players.map(p => ({ name: p.identity, key: p.dbusName })))
                        QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
                        delegate: QQC2.ItemDelegate {
                            id: choice
                            required property var modelData
                            readonly property bool current: modelData.key === page.selected
                                || (!modelData.key && !page.players.some(p => p.dbusName === page.selected))
                            width: ListView.view.width
                            height: 30
                            leftPadding: 10
                            rightPadding: 22
                            text: modelData.name
                            Accessible.name: text + (current ? ", selected" : "")
                            contentItem: Txt { text: choice.text; color: choice.current ? Theme.accentInk : Theme.text }
                            background: Rectangle {
                                radius: Theme.radiusSmall
                                color: choice.hovered || choice.visualFocus ? Theme.cardHover
                                    : choice.current ? Theme.accentSoft : "transparent"
                                border.width: choice.visualFocus ? 1 : 0
                                border.color: Theme.accent
                                Txt {
                                    visible: choice.current
                                    anchors.right: parent.right
                                    anchors.rightMargin: 9
                                    height: parent.height
                                    text: "✓"
                                    color: Theme.accentInk
                                }
                            }
                            onClicked: {
                                page.selected = modelData.key
                                sourceToggle.forceActiveFocus()
                                sources.expanded = false
                            }
                        }
                    }
                }
            }
        }
    }
}
