import QtQuick
import QtQuick.Effects

Item {
    id: mm

    // album colours behind the card
    Image {
        id: bgArt
        anchors.fill: parent
        anchors.margins: -Theme.pad
        source: Media.art
        fillMode: Image.PreserveAspectCrop
        visible: false
        sourceSize: Qt.size(96, 96)
    }
    MultiEffect {
        anchors.fill: bgArt
        source: bgArt
        visible: bgArt.status === Image.Ready && Media.hasPlayer
        blurEnabled: true
        blur: 1
        blurMax: 48
        opacity: 0.25
        maskEnabled: true
        maskSource: bgMask
    }
    Item {
        id: bgMask
        anchors.fill: bgArt
        layer.enabled: true
        visible: false
        Rectangle { anchors.fill: parent; anchors.margins: 1; radius: Theme.radiusSmall }
    }

    Row {
        visible: Media.hasPlayer
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 12
        AlbumArt { width: 60; height: 60; clickToRaise: true }
        Column {
            width: parent.width - 72
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Txt { width: parent.width; text: Media.title; font.pixelSize: 14; font.weight: Font.DemiBold }
            Txt { width: parent.width; text: Media.artist; color: Theme.subtext; font.pixelSize: 12; visible: text !== "" }
        }
    }

    // current lyric line
    Txt {
        id: lyric
        visible: Media.hasPlayer
        anchors.left: parent.left
        anchors.right: parent.right
        y: 68
        height: 20
        horizontalAlignment: Text.AlignHCenter
        text: Lyrics.synced && Lyrics.currentLine ? Lyrics.currentLine : ""
        color: Theme.accent
        font.pixelSize: 12
        font.italic: true
        Behavior on text {
            SequentialAnimation {
                NumberAnimation { target: lyric; property: "opacity"; to: 0; duration: 120 }
                PropertyAction {}
                NumberAnimation { target: lyric; property: "opacity"; to: 1; duration: 200 }
            }
        }
    }

    Column {
        visible: Media.hasPlayer
        anchors.bottom: parent.bottom
        width: parent.width
        spacing: 6
        Bar {
            width: parent.width
            implicitHeight: 4
            value: Media.length > 0 ? Media.position / Media.length : 0
            seekable: Media.player && Media.player.canSeek
            onSeek: f => Media.seek(f)
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            IconButton { glyph: Theme.iPrev; enabledState: Media.player && Media.player.canGoPrevious; onClicked: Media.previous() }
            IconButton { glyph: Media.playing ? Theme.iPause : Theme.iPlay; primary: true; onClicked: Media.toggle() }
            IconButton { glyph: Theme.iNext; enabledState: Media.player && Media.player.canGoNext; onClicked: Media.next() }
        }
    }
    Column {
        visible: !Media.hasPlayer
        anchors.centerIn: parent
        spacing: 6
        Icon { anchors.horizontalCenter: parent.horizontalCenter; text: Theme.iMusic; size: 30; color: Theme.dim }
        Txt { anchors.horizontalCenter: parent.horizontalCenter; text: "Nothing playing"; color: Theme.dim }
    }
}
