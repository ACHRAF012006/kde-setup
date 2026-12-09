import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Tray icon: opens the Brightness page of the tray panel. Scroll = brightness.
// Shown when a screen's brightness can be changed or night light is on; otherwise in the tray's hidden part.
PlasmoidItem {
    id: root
    property bool screens: false
    property bool night: false
    property int percent: -1

    readonly property string iconName: night ? "redshift-status-on" : "brightness-high"
    Plasmoid.icon: iconName
    Plasmoid.status: screens || night ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    toolTipMainText: "Brightness"
    toolTipSubText: (percent >= 0 ? percent + "%" : "") + (night ? (percent >= 0 ? " · " : "") + "Night light on" : "")
    preferredRepresentation: compactRepresentation
    fullRepresentation: Item {}
    onExpandedChanged: if (expanded) {
        expanded = false
        runner.run("qs -c achref-tray ipc call panel open brightness ''")
    }

    P5Support.DataSource {
        engine: "executable"
        connectedSources: ["n=$(qdbus6 org.kde.ScreenBrightness /org/kde/ScreenBrightness org.kde.ScreenBrightness.DisplaysDBusNames 2>/dev/null | head -1); "
            + "[ -n \"$n\" ] && echo B $(qdbus6 org.kde.ScreenBrightness /org/kde/ScreenBrightness/$n org.kde.ScreenBrightness.Display.Brightness) $(qdbus6 org.kde.ScreenBrightness /org/kde/ScreenBrightness/$n org.kde.ScreenBrightness.Display.MaxBrightness); "
            + "echo N $(kreadconfig6 --file kwinrc --group NightColor --key Active --default false)"]
        interval: 3000
        onNewData: (source, data) => {
            let s = false
            for (const line of (data["stdout"] || "").split("\n")) {
                const f = line.trim().split(" ")
                if (f[0] === "B" && Number(f[2]) > 0) { s = true; root.percent = Math.round(Number(f[1]) / Number(f[2]) * 100) }
                else if (f[0] === "N") root.night = f[1] === "true"
            }
            root.screens = s
            if (!s) root.percent = -1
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
        Kirigami.Icon {
            anchors.fill: parent
            source: root.iconName
            active: area.containsMouse
        }
        onClicked: runner.run("qs -c achref-tray ipc call panel toggle brightness '" + Screen.name + "'")
        onWheel: w => runner.run("qdbus6 org.kde.ScreenBrightness /org/kde/ScreenBrightness org.kde.ScreenBrightness.AdjustBrightnessRatio "
                                 + (w.angleDelta.y > 0 ? "0.05" : "-0.05") + " 0")
    }
}
