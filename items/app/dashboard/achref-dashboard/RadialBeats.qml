import QtQuick
import Quickshell
import Quickshell.Io

// A ring of bars around a circle that move with the music.
// Real audio levels from cava (cava-ring.conf), a gentle animation otherwise.
// The 24 cava bands are mirrored: bass at the top, highs at the bottom, both sides alike.
Item {
    id: rb
    property bool running: false
    property real innerRadius: 90       // where the bars start
    property real maxLength: 34         // longest a bar gets
    property real minLength: 5          // length when silent
    property real barWidth: 4
    property color color: Qt.rgba(1, 1, 1, 0.85)
    readonly property int bands: 24
    readonly property int count: bands * 2
    property var levels: []
    property bool haveCava: false

    Process {
        running: true
        command: ["sh", "-c", "command -v cava"]
        onExited: code => rb.haveCava = code === 0
    }

    Process {
        running: rb.running && rb.haveCava
        command: ["sh", "-c", "exec cava -p \"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard/cava-ring.conf\""]
        stdout: SplitParser {
            onRead: data => {
                const v = data.split(";").filter(x => x !== "").map(x => Number(x) / 100)
                if (v.length >= rb.bands) rb.levels = v.slice(0, rb.bands)
            }
        }
    }

    // fallback without cava: a slow wave
    Timer {
        interval: 120
        repeat: true
        running: rb.running && !rb.haveCava
        property real t: 0
        onTriggered: {
            t += 0.35
            const out = []
            for (let i = 0; i < rb.bands; i++)
                out.push(0.2 + 0.5 * Math.abs(Math.sin(t + i * 0.45)) * (1 - i / rb.bands * 0.6) + Math.random() * 0.15)
            rb.levels = out
        }
    }
    onRunningChanged: if (!running) levels = []

    Repeater {
        model: rb.count
        Item {
            required property int index
            readonly property int band: index < rb.bands ? index : rb.count - 1 - index
            readonly property real level: Math.min(1, rb.levels[band] || 0)
            anchors.fill: parent
            rotation: (index + 0.5) * 360 / rb.count

            Rectangle {
                width: rb.barWidth
                radius: width / 2
                height: rb.minLength + (rb.maxLength - rb.minLength) * parent.level
                x: (parent.width - width) / 2
                y: parent.height / 2 - rb.innerRadius - height
                color: rb.color
                opacity: 0.45 + 0.55 * parent.level
                Behavior on height { NumberAnimation { duration: rb.haveCava ? 70 : 120; easing.type: Easing.OutQuad } }
            }
        }
    }
}
