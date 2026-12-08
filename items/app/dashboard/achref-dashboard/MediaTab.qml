import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris

Item {
    id: tab
    implicitWidth: 820
    implicitHeight: 330
    property alias cover: coverArt

    // soft blurred cover behind everything
    Image {
        id: backdrop
        anchors.fill: parent
        source: Media.art
        fillMode: Image.PreserveAspectCrop
        visible: false
        sourceSize: Qt.size(160, 160)
    }
    MultiEffect {
        anchors.fill: parent
        source: backdrop
        visible: backdrop.status === Image.Ready && Media.hasPlayer
        blurEnabled: true
        blur: 1.0
        blurMax: 64
        opacity: 0.28
        maskEnabled: true
        maskSource: bgMask
    }
    Item {
        id: bgMask
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Rectangle { anchors.fill: parent; radius: Theme.radiusSmall }
    }

    Card {
        anchors.fill: parent
        padding: 18

        Row {
            anchors.fill: parent
            spacing: 18
            visible: Media.hasPlayer

            // ---- cover
            AlbumArt {
                id: coverArt
                clickToRaise: true
                width: 220; height: 220
                anchors.verticalCenter: parent.verticalCenter
                radius: Theme.radius
                scale: Media.playing ? 1 : 0.94
                Behavior on scale { NumberAnimation { duration: 400; easing.type: Easing.OutBack } }
            }

            // ---- info + controls
            Item {
                width: 270
                height: parent.height

                Row {
                    id: chips
                    spacing: 6
                    width: parent.width
                    clip: true
                    visible: Media.players.length > 1
                    Repeater {
                        model: Media.players
                        Rectangle {
                            required property var modelData
                            readonly property bool current: modelData === Media.player
                            height: 24
                            width: chipText.width + 18
                            radius: 12
                            color: current ? Theme.accentSoft : Theme.card
                            border.width: 1
                            border.color: current ? Theme.accent : Theme.border
                            Txt {
                                id: chipText
                                anchors.centerIn: parent
                                width: Math.min(implicitWidth, 110)
                                text: modelData.trackTitle || modelData.identity || "Player"
                                font.pixelSize: 10
                                color: current ? Theme.accent : Theme.subtext
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Media.chosen = modelData }
                        }
                    }
                }

                Column {
                    anchors.top: chips.visible ? chips.bottom : parent.top
                    anchors.topMargin: chips.visible ? 16 : 8
                    width: parent.width
                    spacing: 4
                    Txt {
                        width: parent.width
                        text: Media.title
                        font.pixelSize: 20
                        font.weight: Font.Bold
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Txt { width: parent.width; text: Media.artist; font.pixelSize: 14; color: Theme.accent; visible: text !== "" }
                    Txt { width: parent.width; text: Media.album; font.pixelSize: 12; color: Theme.subtext; visible: text !== "" }
                }

                Column {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    width: parent.width
                    spacing: 12

                    Column {
                        width: parent.width
                        spacing: 6
                        Bar {
                            width: parent.width
                            value: Media.length > 0 ? Media.position / Media.length : 0
                            seekable: Media.player && Media.player.canSeek
                            onSeek: f => Media.seek(f)
                        }
                        Item {
                            width: parent.width
                            height: 16
                            Txt { anchors.left: parent.left; text: Media.time(Media.position); color: Theme.subtext; font.family: Theme.mono; font.pixelSize: 11 }
                            Txt { anchors.right: parent.right; text: Media.time(Media.length); color: Theme.subtext; font.family: Theme.mono; font.pixelSize: 11 }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: Theme.iShuffle
                            visible: Media.player && Media.player.shuffleSupported
                            checked: Media.player && Media.player.shuffle
                            onClicked: Media.player.shuffle = !Media.player.shuffle
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: Theme.iPrev; glyphSize: 22; implicitWidth: 42; implicitHeight: 42
                            enabledState: Media.player && Media.player.canGoPrevious
                            onClicked: Media.previous()
                        }
                        IconButton {
                            glyph: Media.playing ? Theme.iPause : Theme.iPlay
                            glyphSize: 28; implicitWidth: 58; implicitHeight: 58
                            primary: true
                            onClicked: Media.toggle()
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: Theme.iNext; glyphSize: 22; implicitWidth: 42; implicitHeight: 42
                            enabledState: Media.player && Media.player.canGoNext
                            onClicked: Media.next()
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Media.player && Media.player.loopSupported
                            readonly property int loop: Media.player ? Media.player.loopState : MprisLoopState.None
                            glyph: loop === MprisLoopState.Track ? Theme.iRepeatOne : Theme.iRepeat
                            checked: loop !== MprisLoopState.None
                            onClicked: Media.player.loopState = loop === MprisLoopState.None ? MprisLoopState.Playlist
                                : loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
                        }
                    }
                }
            }

            // ---- lyrics
            Rectangle {
                width: parent.width - 220 - 270 - 2 * parent.spacing
                height: parent.height
                radius: Theme.radiusSmall
                color: Qt.rgba(0, 0, 0, 0.18)
                border.width: 1
                border.color: Theme.border

                Row {
                    id: lyricsHead
                    x: 14; y: 10
                    spacing: 6
                    Icon { text: Theme.iLyrics; size: 14; color: Theme.accent; height: 18 }
                    Txt { text: "Lyrics"; font.pixelSize: 12; font.weight: Font.DemiBold; height: 18 }
                    Txt {
                        visible: Lyrics.status === "ok" && !Lyrics.synced
                        text: "· not synced"
                        color: Theme.dim
                        font.pixelSize: 11
                        height: 18
                    }
                }
                LyricsView {
                    anchors.fill: parent
                    anchors.topMargin: 36
                    anchors.margins: 12
                    fontSize: 14
                }
            }
        }

        Column {
            visible: !Media.hasPlayer
            anchors.centerIn: parent
            spacing: 10
            Icon { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.iMusic; size: 48; color: Theme.dim }
            Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing playing"; font.pixelSize: 16; color: Theme.subtext }
            Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "Play something in any app and it shows up here"; color: Theme.dim }
        }
    }
}
