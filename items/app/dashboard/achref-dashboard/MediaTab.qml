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
        opacity: 0.38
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

            // ---- spinning vinyl cover with a ring of audio bars
            Item {
                id: vis
                width: 262; height: 262
                anchors.verticalCenter: parent.verticalCenter

                // soft glow in the album's colours
                Image {
                    id: glowSrc
                    anchors.centerIn: parent
                    width: 200; height: 200
                    source: Media.art
                    fillMode: Image.PreserveAspectCrop
                    visible: false
                    sourceSize: Qt.size(64, 64)
                }
                MultiEffect {
                    anchors.fill: glowSrc
                    source: glowSrc
                    visible: glowSrc.status === Image.Ready
                    blurEnabled: true
                    blur: 1
                    blurMax: 48
                    opacity: Media.playing ? 0.55 : 0.25
                    maskEnabled: true
                    maskSource: glowMask
                    Behavior on opacity { NumberAnimation { duration: Theme.duration(400) } }
                }
                Item {
                    id: glowMask
                    anchors.fill: glowSrc
                    layer.enabled: true
                    visible: false
                    Rectangle { anchors.fill: parent; radius: width / 2 }
                }

                RadialBeats {
                    anchors.fill: parent
                    innerRadius: 92
                    maxLength: 36
                    running: !Theme.reduceMotion && tab.visible && Ui.shown && Media.playing
                    opacity: Media.playing ? 1 : 0.35
                    Behavior on opacity { NumberAnimation { duration: Theme.duration(400) } }
                }

                // dark rim, like the edge of a record
                Rectangle {
                    anchors.centerIn: parent
                    width: 174; height: 174; radius: width / 2
                    color: Qt.rgba(0, 0, 0, 0.45)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.10)
                }

                AlbumArt {
                    id: coverArt
                    clickToRaise: true
                    anchors.centerIn: parent
                    width: 164; height: 164
                    radius: width / 2
                    // spins while playing, stops where it is when paused
                    NumberAnimation on rotation {
                        from: 0; to: 360
                        duration: 14000
                        loops: Animation.Infinite
                        running: !Theme.reduceMotion && tab.visible && Ui.shown && Media.hasPlayer
                        paused: running && !Media.playing
                    }
                }

                // the record's centre hole
                Rectangle {
                    anchors.centerIn: parent
                    width: 30; height: 30; radius: width / 2
                    color: Qt.rgba(0.08, 0.08, 0.08, 0.85)
                    border.width: 3
                    border.color: Qt.rgba(1, 1, 1, 0.18)
                    Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Qt.rgba(0, 0, 0, 0.9) }
                }
            }

            // ---- info + controls
            Item {
                id: info
                width: 272
                height: parent.height

                // 0:33 -> 00:33, like a digital display
                function clock(sec) { const t = Media.time(sec); return t.length === 4 ? "0" + t : t }

                Column {
                    id: heading
                    anchors.top: parent.top
                    anchors.topMargin: 10
                    width: parent.width
                    spacing: 6
                    Txt {
                        width: parent.width
                        text: Media.title
                        font.family: Theme.mono
                        font.pixelSize: 19
                        font.weight: Font.Bold
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Txt {
                        width: parent.width
                        visible: Media.artist !== ""
                        text: "By " + Media.artist
                        font.family: Theme.mono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.subtext
                    }
                }

                // where it plays: audio output and the app
                Flow {
                    anchors.top: heading.bottom
                    anchors.topMargin: 12
                    width: parent.width
                    spacing: 6

                    Pill {
                        maxWidth: info.width
                        visible: Media.outputName !== ""
                        glyph: Media.outputBluetooth ? Theme.iBt : Theme.iSpeaker
                        label: Media.outputName
                    }
                    // with several players, click to switch to the next one
                    Pill {
                        maxWidth: info.width
                        readonly property int n: Media.players.length
                        label: "Via " + (Media.player ? Media.player.identity : "") + (n > 1 ? "  " + (Media.players.indexOf(Media.player) + 1) + "/" + n : "")
                        glyph: n > 1 ? Theme.iSwap : ""
                        clickable: n > 1
                        onClicked: Media.chosen = Media.players[(Media.players.indexOf(Media.player) + 1) % n]
                    }
                }

                Column {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    width: parent.width
                    spacing: 14

                    Column {
                        width: parent.width
                        spacing: 8
                        Bar {
                            id: progress
                            width: parent.width
                            implicitHeight: 6
                            knob: true
                            color: Qt.rgba(1, 1, 1, 0.85)
                            value: Media.length > 0 ? Media.position / Media.length : 0
                            seekable: Media.player && Media.player.canSeek
                            onSeek: f => Media.seek(f)
                        }
                        Item {
                            width: parent.width
                            height: 16
                            Txt {
                                anchors.left: parent.left
                                text: info.clock(progress.dragging ? progress.dragValue * Media.length : Media.position)
                                color: Theme.subtext; font.family: Theme.mono; font.pixelSize: 11; font.weight: Font.DemiBold
                            }
                            Txt {
                                anchors.right: parent.right
                                text: info.clock(Media.length)
                                color: Theme.subtext; font.family: Theme.mono; font.pixelSize: 11; font.weight: Font.DemiBold
                            }
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            square: true; glyphSize: 15; implicitWidth: 32; implicitHeight: 32
                            glyph: Theme.iShuffle
                            visible: Media.player && Media.player.shuffleSupported
                            checked: Media.player && Media.player.shuffle
                            onClicked: Media.player.shuffle = !Media.player.shuffle
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            square: true; glyph: Theme.iPrev; glyphSize: 20; implicitWidth: 40; implicitHeight: 40
                            enabledState: Media.player && Media.player.canGoPrevious
                            onClicked: Media.previous()
                        }
                        IconButton {
                            square: true
                            glyph: Media.playing ? Theme.iPause : Theme.iPlay
                            glyphSize: 26; implicitWidth: 50; implicitHeight: 50
                            onClicked: Media.toggle()
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            square: true; glyph: Theme.iNext; glyphSize: 20; implicitWidth: 40; implicitHeight: 40
                            enabledState: Media.player && Media.player.canGoNext
                            onClicked: Media.next()
                        }
                        IconButton {
                            anchors.verticalCenter: parent.verticalCenter
                            square: true; glyphSize: 15; implicitWidth: 32; implicitHeight: 32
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
                width: parent.width - vis.width - info.width - 2 * parent.spacing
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
