import QtQuick
import Quickshell
import Quickshell.Io

// Little music bars. Real audio levels from cava when it's installed, a gentle animation otherwise.
Item {
    id: beats
    property bool running: false
    property color color: Theme.accent
    readonly property int count: 5
    property var levels: [0, 0, 0, 0, 0]
    property bool haveCava: false

    implicitWidth: count * 4 + (count - 1) * 3
    implicitHeight: 16

    Process {
        id: check
        running: true
        command: ["sh", "-c", "command -v cava"]
        onExited: code => beats.haveCava = code === 0
    }

    Process {
        id: cava
        running: beats.running && beats.haveCava
        command: ["sh", "-c", "exec cava -p \"${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/achref-dashboard/cava.conf\""]
        stdout: SplitParser {
            onRead: data => {
                const v = data.split(";").filter(x => x !== "").map(x => Number(x) / 100)
                if (v.length >= beats.count) beats.levels = v.slice(0, beats.count)
            }
        }
    }

    // fallback: smooth random bars while playing
    Timer {
        interval: 140
        repeat: true
        running: beats.running && !beats.haveCava
        onTriggered: {
            const out = []
            for (let i = 0; i < beats.count; i++) out.push(0.25 + Math.random() * 0.75 * (i === 0 || i === beats.count - 1 ? 0.7 : 1))
            beats.levels = out
        }
    }
    onRunningChanged: if (!running) levels = [0, 0, 0, 0, 0]

    Row {
        anchors.centerIn: parent
        spacing: 3
        Repeater {
            model: beats.count
            Rectangle {
                required property int index
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                radius: 2
                color: beats.color
                height: Math.max(4, beats.height * Math.min(1, beats.levels[index] || 0))
                Behavior on height { NumberAnimation { duration: beats.haveCava ? 60 : 140; easing.type: Easing.OutQuad } }
            }
        }
    }
}
