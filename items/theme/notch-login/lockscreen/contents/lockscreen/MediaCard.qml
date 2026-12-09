// The lock screen's media player (only when the session is locked; the login screen never loads it).
// Same look as the sign-in card: frosted dark glass, the accent colour, Inter and the Nerd Font glyphs,
// plus a soft glow taken from the album art. LockScreen.qml loads it on its own, so if the media
// module were ever missing the lock screen itself would still work.
import QtQuick
import QtQuick.Effects
import org.kde.plasma.private.mpris as Mpris

Item {
    id: card
    property color accent: "#3daee9"
    property string font: "Inter"
    property string mono: "JetBrainsMono Nerd Font"
    property real opacityScale: 1           // fades in with the rest of the screen

    readonly property color text: "#ffffff"
    readonly property color subtext: "#a3adb8"
    readonly property color dim: "#707d8a"

    Mpris.Mpris2Model { id: mpris }
    readonly property var player: mpris.currentPlayer
    readonly property bool playing: player !== null && player.playbackStatus === Mpris.PlaybackStatus.Playing
    readonly property bool hasMedia: player !== null && (player.track || "") !== ""
        && player.playbackStatus !== Mpris.PlaybackStatus.Stopped
    // browsers add " | YouTube Music" and the like to the title
    readonly property string title: hasMedia ? player.track.replace(/\s+[|·-]\s+(YouTube( Music)?|Spotify|SoundCloud)$/i, "") : ""
    readonly property string artist: hasMedia ? (player.artist || player.identity || "") : ""
    readonly property real lengthS: hasMedia ? player.length / 1e6 : 0
    property real positionS: 0

    width: 460
    height: 112
    visible: hasMedia
    opacity: (hasMedia ? 1 : 0) * opacityScale
    Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
    transform: Translate { y: card.hasMedia ? 0 : 24; Behavior on y { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } } }

    function glyph(code) { return String.fromCodePoint(code) }
    function fmt(sec) {
        sec = Math.max(0, Math.floor(sec))
        const h = Math.floor(sec / 3600), m = Math.floor(sec % 3600 / 60), s = sec % 60
        return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + String(s).padStart(2, "0")
    }

    // the position: asked for once a second, moved along smoothly in between
    Timer {
        interval: 250
        repeat: true
        running: card.hasMedia
        triggeredOnStart: true
        property int ticks: 0
        onTriggered: {
            if (ticks++ % 4 === 0 && card.player) {
                card.player.updatePosition()
                card.positionS = card.player.position / 1e6
            } else if (card.playing) {
                card.positionS = Math.min(card.lengthS, card.positionS + 0.25 * (card.player.rate || 1))
            }
        }
    }
    Connections {
        target: card.player
        ignoreUnknownSignals: true
        function onPositionChanged() { card.positionS = card.player.position / 1e6 }
        function onTrackChanged() { card.positionS = card.player.position / 1e6 }
    }

    // ------------------------------------------------------------ glow from the album art
    Image {
        id: art
        source: card.hasMedia ? (card.player.artUrl || "") : ""
        sourceSize: Qt.size(256, 256)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    MultiEffect {
        anchors.fill: parent
        anchors.margins: -18
        source: art
        visible: art.status === Image.Ready
        blurEnabled: true
        blurMax: 64
        blur: 1
        saturation: 0.4
        opacity: card.playing ? 0.45 : 0.25
        Behavior on opacity { NumberAnimation { duration: 600 } }
    }

    // ------------------------------------------------------------ the card
    Rectangle {
        anchors.fill: parent
        radius: 20
        color: Qt.rgba(25 / 255, 25 / 255, 25 / 255, 0.62)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.10)
    }

    Row {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 14

        // album art, rounded
        Item {
            width: 80; height: 80
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                anchors.fill: parent
                radius: 14
                color: Qt.rgba(card.accent.r, card.accent.g, card.accent.b, 0.18)
                visible: art.status !== Image.Ready
                Text {
                    anchors.centerIn: parent
                    text: card.glyph(0xF075A)
                    color: card.accent
                    font.family: card.mono
                    font.pixelSize: 30
                }
            }
            MultiEffect {
                anchors.fill: parent
                source: art
                visible: art.status === Image.Ready
                maskEnabled: true
                maskSource: artMask
                scale: card.playing ? 1 : 0.94
                Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutBack } }
            }
            Item {
                id: artMask
                anchors.fill: parent
                layer.enabled: true
                visible: false
                Rectangle { anchors.fill: parent; radius: 14 }
            }
        }

        // title, artist, progress
        Column {
            width: parent.width - 80 - controls.width - 28
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Row {
                width: parent.width
                spacing: 8
                // three small bars that dance while it plays
                Row {
                    id: eq
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    height: 12
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: 3; radius: 1.5
                            anchors.bottom: parent.bottom
                            color: card.accent
                            height: 4
                            SequentialAnimation on height {
                                running: card.playing
                                loops: Animation.Infinite
                                NumberAnimation { to: 12; duration: 260 + index * 90; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 4 + index * 2; duration: 300 + index * 70; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 9; duration: 220 + index * 60; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 4; duration: 280; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }
                Text {
                    width: parent.width - eq.width - 8
                    text: card.title
                    color: card.text
                    font.family: card.font
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }
            Text {
                width: parent.width
                text: card.artist
                color: card.subtext
                font.family: card.font
                font.pixelSize: 13
                elide: Text.ElideRight
            }
            Item { width: 1; height: 4 }
            // progress
            Rectangle {
                width: parent.width
                height: 4
                radius: 2
                color: Qt.rgba(1, 1, 1, 0.12)
                visible: card.lengthS > 0
                Rectangle {
                    height: parent.height
                    radius: 2
                    color: card.accent
                    width: parent.width * Math.min(1, card.positionS / Math.max(1, card.lengthS))
                    Behavior on width { NumberAnimation { duration: 250 } }
                }
            }
            Item {
                width: parent.width
                height: 14
                visible: card.lengthS > 0
                Text { text: card.fmt(card.positionS); color: card.dim; font.family: card.mono; font.pixelSize: 11 }
                Text { anchors.right: parent.right; text: card.fmt(card.lengthS); color: card.dim; font.family: card.mono; font.pixelSize: 11 }
            }
        }

        // previous / play-pause / next
        Row {
            id: controls
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            MediaButton {
                glyph: card.glyph(0xF04AE)
                enabled: card.player !== null && card.player.canGoPrevious
                onClicked: card.player.Previous()
            }
            MediaButton {
                glyph: card.glyph(card.playing ? 0xF03E4 : 0xF040A)
                big: true
                enabled: card.player !== null && (card.playing ? card.player.canPause : card.player.canPlay)
                onClicked: card.player.PlayPause()
            }
            MediaButton {
                glyph: card.glyph(0xF04AD)
                enabled: card.player !== null && card.player.canGoNext
                onClicked: card.player.Next()
            }
        }
    }

    component MediaButton: Rectangle {
        id: mb
        property string glyph: ""
        property bool big: false
        signal clicked()
        width: big ? 44 : 34
        height: width
        radius: width / 2
        color: big ? card.accent
            : mbMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
        opacity: enabled ? 1 : 0.35
        scale: mbMouse.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }
        Behavior on color { ColorAnimation { duration: 140 } }
        Text {
            anchors.centerIn: parent
            text: mb.glyph
            color: "#ffffff"
            font.family: card.mono
            font.pixelSize: mb.big ? 20 : 17
        }
        MouseArea {
            id: mbMouse
            anchors.fill: parent
            enabled: mb.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mb.clicked()
        }
    }
}
