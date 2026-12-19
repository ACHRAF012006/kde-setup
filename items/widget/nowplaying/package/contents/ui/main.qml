import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as K

PlasmoidItem {
    id: root
    // Optional adapters isolate version-specific Plasma imports.
    Loader { id: playback; source: "Playback.qml" }
    Loader { id: meter; active: root.playing; source: "Meter.qml" }
    readonly property var player: playback.item ? playback.item.player : null
    readonly property bool playing: !!playback.item && playback.item.playing
    readonly property string title: player ? player.track || player.identity || "Music" : (playback.status === Loader.Error ? "Media unavailable" : "Not playing")
    readonly property string artist: player ? player.artist || "" : ""
    readonly property color ink: K.Theme.textColor
    readonly property bool dark: K.Theme.backgroundColor.hslLightness < 0.5
    readonly property color fallback: dark ? "#54deff" : "#087eac"
    readonly property int span: Math.min(256, Math.max(144, Math.floor(Screen.width * 0.16)))
    Layout.minimumWidth: span
    Layout.preferredWidth: span
    Layout.maximumWidth: span
    Layout.fillWidth: false
    preferredRepresentation: fullRepresentation
    toolTipMainText: title
    toolTipSubText: artist || (player ? player.identity : "Start playback in a music app or browser")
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
            K.ImageColors { id: paletteArt; source: art.status === Image.Ready ? art.source : "" }
            readonly property bool tinted: art.status === Image.Ready && paletteArt.palette.length > 0
            property color accent: {
                if (!tinted) return root.fallback
                const c = paletteArt.highlight
                if (c.hslSaturation < 0.14) return root.dark ? "#c4c8cf" : "#59606b"
                return Qt.hsla(c.hslHue, Math.max(0.55, c.hslSaturation), root.dark ? 0.68 : 0.37, 1)
            }
            Behavior on accent { ColorAnimation { duration: 400 } }
            color: root.dark ? "#ef191b21" : "#f5fafafd"
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                border.color: Qt.alpha(pill.accent, hover.hovered ? 0.47 : 0.24)
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.alpha(pill.accent, 0.025) }
                    GradientStop { position: 1; color: Qt.alpha(pill.accent, pill.tinted ? 0.23 : 0.09) }
                }
            }
            HoverHandler { id: hover }
            readonly property bool controls: hover.hovered && !!root.player
            Rectangle {
                id: cover
                anchors.left: parent.left
                anchors.leftMargin: -4
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(30, pill.parent.height); height: width; radius: 6
                color: Qt.alpha(pill.accent, 0.15)
                Text {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: "♫"
                    font.pixelSize: 13
                    color: pill.accent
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
                anchors.leftMargin: 7
                anchors.right: parent.right
                anchors.rightMargin: pill.controls ? 85 : wave.width + 18
                height: parent.height
                clip: true
                Behavior on anchors.rightMargin { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Text {
                    id: name
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    text: root.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.ink
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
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
                height: 17
                spacing: 2
                opacity: pill.controls ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 100 } }
                readonly property int count: pill.width >= 210 ? 14 : (pill.width >= 165 ? 10 : 6)
                property var peaks: []
                Timer {
                    interval: 34
                    running: !!meter.item && root.playing && wave.visible && !pill.controls && K.Units.longDuration > 0
                    repeat: true
                    onTriggered: {
                        const v = Math.min(1, Math.sqrt(Math.max(0, meter.item.level || 0)) * 1.4)
                        wave.peaks = [v].concat(wave.peaks.slice(0, wave.count - 1))
                    }
                    onRunningChanged: if (!running) wave.peaks = []
                }
                Repeater {
                    model: wave.count
                    Rectangle {
                        required property int index
                        width: 3; radius: 1.5
                        anchors.bottom: parent.bottom
                        height: 3 + 14 * (wave.peaks[index] || 0)
                        gradient: Gradient {
                            GradientStop { position: 0; color: pill.accent }
                            GradientStop { position: 1; color: pill.tinted ? Qt.darker(pill.accent, 1.45) : "#386aff" }
                        }
                        Behavior on height { NumberAnimation { duration: 60 } }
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
