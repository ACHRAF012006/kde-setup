import QtQuick
import Quickshell.Services.Pipewire

// One volume control: mute button, a slider that also shows the live sound level, and the percentage.
// Drag or click the slider, or scroll over it.
Item {
    id: vs
    property var node: null              // a PwNode (tracked by the page that lists it)
    property bool input: false
    property real maxVolume: 1.0

    readonly property var audio: node ? node.audio : null
    readonly property real volume: audio ? audio.volume : 0
    readonly property bool muted: audio ? audio.muted : false
    property bool dragging: false
    property real dragVolume: 0
    readonly property real shown: Math.max(0, Math.min(maxVolume, dragging ? dragVolume : volume))

    implicitHeight: 30

    function setVolume(v) {
        if (!audio) return
        v = Math.max(0, Math.min(maxVolume, v))
        if (audio.muted && v > 0) audio.muted = false
        audio.volume = v
    }

    // live level of what's playing (or of the mic)
    PwNodePeakMonitor {
        id: peak
        node: vs.node
        enabled: vs.visible && !vs.muted && vs.node !== null
    }
    property real level: 0
    Timer {
        interval: 50
        repeat: true
        running: peak.enabled
        onTriggered: vs.level = vs.level * 0.6 + Math.min(1, peak.peak) * 0.4
    }

    IconButton {
        id: muteBtn
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 30; implicitHeight: 30
        square: true
        glyphSize: 15
        checked: vs.muted
        glyph: vs.input ? (vs.muted ? Theme.iMicOff : Theme.iMic)
             : vs.muted || vs.shown <= 0.001 ? Theme.iVolMute
             : vs.shown < 0.34 ? Theme.iVolLow : vs.shown < 0.67 ? Theme.iVolMed : Theme.iVolHigh
        onClicked: if (vs.audio) vs.audio.muted = !vs.audio.muted
    }

    Txt {
        id: pct
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        horizontalAlignment: Text.AlignRight
        text: Math.round(vs.shown * 100) + "%"
        font.family: Theme.mono
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: vs.muted ? Theme.dim : Theme.text
    }

    Item {
        id: track
        anchors.left: muteBtn.right
        anchors.leftMargin: 12
        anchors.right: pct.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        height: 22
        readonly property real frac: vs.shown / vs.maxVolume

        Rectangle {
            id: groove
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 6
            radius: 3
            color: Theme.track
        }
        Rectangle {
            id: fill
            anchors.verticalCenter: parent.verticalCenter
            height: 6
            radius: 3
            width: Math.max(6, track.width * track.frac)
            color: vs.muted ? Theme.dim : Theme.accent
            Behavior on width { enabled: !vs.dragging; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.animFast } }

            // the live level, as a brighter band inside the fill
            Rectangle {
                height: parent.height
                radius: 3
                width: parent.width * vs.level
                color: Qt.rgba(1, 1, 1, 0.45)
                visible: !vs.muted
            }
        }
        Rectangle {
            id: knob
            width: 14; height: 14; radius: 7
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(track.width - width, track.width * track.frac - width / 2))
            color: "#ffffff"
            border.width: 3
            border.color: vs.muted ? Theme.dim : Theme.accent
            scale: area.containsMouse || vs.dragging ? 1.2 : 1
            Behavior on scale { NumberAnimation { duration: Theme.animFast } }
            Behavior on x { enabled: !vs.dragging; NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            id: area
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            function at(m) { return Math.max(0, Math.min(1, (m.x - 4) / track.width)) * vs.maxVolume }
            onPressed: m => { vs.dragging = true; vs.dragVolume = at(m); vs.setVolume(vs.dragVolume) }
            onPositionChanged: m => { if (pressed) { vs.dragVolume = at(m); vs.setVolume(vs.dragVolume) } }
            onReleased: vs.dragging = false
            onCanceled: vs.dragging = false
            onWheel: w => vs.setVolume(Math.round((vs.volume + (w.angleDelta.y > 0 ? 0.05 : -0.05)) * 20) / 20)
        }
    }
}
