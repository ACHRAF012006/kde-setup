import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as K
import org.kde.plasma.private.mpris as M
import org.kde.plasma.private.volume as Audio

PlasmoidItem {
    id: root
    M.Mpris2Model { id: players }
    readonly property var player: players.currentPlayer
    readonly property bool playing: !!player && player.playbackStatus === M.PlaybackStatus.Playing
    readonly property string title: player ? player.track || player.identity || "Music" : "Not playing"
    readonly property string artist: player ? player.artist || "" : ""
    readonly property color ink: K.Theme.textColor
    readonly property color accent: K.Theme.backgroundColor.hslLightness < 0.5 ? "#65e2cf" : "#007969"
    readonly property int span: Math.min(256, Math.max(144, Math.floor(Screen.width * 0.16)))
    Layout.minimumWidth: span
    Layout.preferredWidth: span
    Layout.maximumWidth: span
    Layout.fillWidth: false
    preferredRepresentation: fullRepresentation
    toolTipMainText: title
    toolTipSubText: artist || (player ? player.identity : "Start playback in a music app or browser")
    Audio.VolumeMonitor {
        id: meter
        target: root.playing ? Audio.Server.defaultSink : null
    }
    fullRepresentation: Item {
        Layout.minimumWidth: root.span
        Layout.preferredWidth: root.span
        Layout.maximumWidth: root.span
        clip: true
        Rectangle {
            id: pill
            anchors.centerIn: parent
            width: Math.max(0, parent.width - 20)
            height: Math.min(26, parent.height)
            radius: height / 2
            color: K.Theme.backgroundColor.hslLightness < 0.5 ? (hover.hovered ? "#ec303036" : "#e5282930") : (hover.hovered ? "#faffffff" : "#daffffff")
            border.color: Qt.alpha(root.ink, 0.10)
            Behavior on color { ColorAnimation { duration: 140 } }
            HoverHandler { id: hover }
            readonly property bool controls: hover.hovered && !!root.player
            Rectangle {
                id: cover
                anchors.left: parent.left
                anchors.leftMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 19; height: 19; radius: 6
                color: Qt.alpha(root.accent, 0.15)
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: "♫"
                    font.pixelSize: 13
                    color: root.accent
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: root.player ? root.player.artUrl : ""
                    asynchronous: true
                    sourceSize: Qt.size(64,64)
                    fillMode: Image.PreserveAspectCrop
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: coverMask }
                }
                Rectangle {
                    id: coverMask
                    anchors.fill: parent
                    radius: 6
                    visible: false
                    layer.enabled: true
                }
            }
            Item {
                anchors.left: cover.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.rightMargin: pill.controls ? 85 : 42
                height: parent.height
                clip: true
                Behavior on anchors.rightMargin { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Text {
                    id: name
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width * (root.artist && !pill.controls ? 0.66 : 1))
                    text: root.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.ink
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.left: name.right
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !!root.artist && !pill.controls
                    text: "  ·  " + root.artist
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Qt.alpha(root.ink, 0.64)
                    font.pixelSize: 11
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !!root.player
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.player.canPlay || root.player.canPause) root.player.PlayPause()
                }
            }
            Row {
                id: wave
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                height: 16
                spacing: 2
                opacity: pill.controls ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 100 } }
                property var peaks: [0,0,0,0,0]
                Timer {
                    interval: 66
                    running: root.playing && wave.visible && !pill.controls && K.Units.longDuration > 0
                    repeat: true
                    onTriggered: {
                        const v = Math.min(1, Math.sqrt(Math.max(0, meter.volume)) * 1.4)
                        wave.peaks = [v].concat(wave.peaks.slice(0,4))
                    }
                }
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        width: 3; radius: 1.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.playing ? root.accent : Qt.alpha(root.ink, 0.44)
                        height: root.playing ? 3 + [7,11,13,10,6][index] * wave.peaks[index] : [3,7,10,6,3][index]
                        Behavior on height { NumberAnimation { duration: 85 } }
                    }
                }
            }
            Row {
                anchors.right: parent.right
                anchors.rightMargin: 5
                anchors.verticalCenter: parent.verticalCenter
                opacity: pill.controls ? 1 : 0
                enabled: pill.controls
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        width: 25; height: 24; radius: 12
                        color: Qt.alpha(root.ink, mouse.containsMouse ? 0.14 : 0)
                        enabled: !!root.player && (index === 0 ? root.player.canGoPrevious : index === 2 ? root.player.canGoNext : root.player.canPlay || root.player.canPause)
                        opacity: enabled ? 1 : 0.32
                        K.Icon {
                            anchors.centerIn: parent
                            width: 15; height: 15
                            source: index === 0 ? "media-skip-backward" : index === 2 ? "media-skip-forward" : root.playing ? "media-playback-pause" : "media-playback-start"
                        }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onClicked: {
                                if (index === 0) root.player.Previous()
                                else if (index === 2) root.player.Next()
                                else root.player.PlayPause()
                            }
                        }
                    }
                }
            }
        }
    }
}
