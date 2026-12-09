import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Tray icon: opens the Battery page of the tray panel. Shown when there's a battery;
// on a desktop it waits in the tray's hidden part (power mode and keep awake are there).
PlasmoidItem {
    id: root
    property bool hasBattery: false
    property int percent: 0
    property string state: ""

    readonly property bool charging: state === "charging" || state === "fully-charged" || state === "pending-charge"
    readonly property string iconName: !hasBattery ? "speedometer"
        : "battery-" + String(Math.min(100, Math.round(percent / 10) * 10)).padStart(3, "0") + (charging ? "-charging" : "")

    Plasmoid.icon: iconName
    Plasmoid.status: hasBattery ? (percent <= 10 && !charging ? PlasmaCore.Types.NeedsAttentionStatus : PlasmaCore.Types.ActiveStatus)
                                : PlasmaCore.Types.PassiveStatus
    toolTipMainText: hasBattery ? "Battery " + percent + "%" : "Power"
    toolTipSubText: hasBattery ? state.replace(/-/g, " ") : "Power mode and keep awake"
    preferredRepresentation: compactRepresentation
    fullRepresentation: Item {}
    onExpandedChanged: if (expanded) {
        expanded = false
        runner.run("qs -c achref-tray ipc call panel open battery ''")
    }

    P5Support.DataSource {
        engine: "executable"
        connectedSources: ["upower -i /org/freedesktop/UPower/devices/DisplayDevice"]
        interval: 15000
        onNewData: (source, data) => {
            const out = data["stdout"] || ""
            const p = out.match(/percentage:\s*([\d.]+)%/)
            const s = out.match(/\n\s*state:\s*(\S+)/)
            const present = /power supply:\s*yes/.test(out) && /battery/.test(out)
            root.hasBattery = present && !!p
            root.percent = p ? Math.round(Number(p[1])) : 0
            root.state = s ? s[1] : ""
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
        onClicked: runner.run("qs -c achref-tray ipc call panel toggle battery '" + Screen.name + "'")
    }
}
