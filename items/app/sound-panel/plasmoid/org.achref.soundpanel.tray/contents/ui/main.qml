import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Tray icon: opens the Sound Mixer. Scroll = volume, middle-click = mute.
PlasmoidItem {
    id: root
    property real volume: 0
    property bool muted: false
    readonly property string iconName: muted || volume <= 0.001 ? "audio-volume-muted"
        : volume < 0.34 ? "audio-volume-low" : volume < 0.67 ? "audio-volume-medium" : "audio-volume-high"

    Plasmoid.icon: iconName
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: "Sound"
    toolTipSubText: muted ? "Muted" : Math.round(volume * 100) + "%"
    preferredRepresentation: compactRepresentation
    // the real panel is the Quickshell one; this only exists so Plasma has something to fall back to
    fullRepresentation: Item {}
    // the tray may expand us instead of passing the click on: open the panel then
    onExpandedChanged: if (expanded) {
        expanded = false
        runner.run("qs -c achref-network ipc call panel close >/dev/null 2>&1; qs -c achref-sound ipc call panel open ''")
    }

    // current volume of the default output
    P5Support.DataSource {
        engine: "executable"
        connectedSources: ["wpctl get-volume @DEFAULT_AUDIO_SINK@"]
        interval: 1000
        onNewData: (source, data) => {
            const out = data["stdout"] || ""
            const m = out.match(/Volume:\s*([\d.]+)/)
            if (m) root.volume = Number(m[1])
            root.muted = out.indexOf("MUTED") >= 0
        }
    }
    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: source => disconnectSource(source)
        function run(cmd) { connectSource(cmd + " # " + Date.now()) }
    }

    compactRepresentation: MouseArea {
        id: area
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        Kirigami.Icon {
            anchors.fill: parent
            source: root.iconName
            active: area.containsMouse
        }
        onClicked: m => {
            if (m.button === Qt.MiddleButton) runner.run("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")
            else runner.run("qs -c achref-network ipc call panel close >/dev/null 2>&1; qs -c achref-sound ipc call panel toggle '" + Screen.name + "'")
        }
        onWheel: w => runner.run("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%" + (w.angleDelta.y > 0 ? "+" : "-"))
    }
}
