import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Tray icon: opens the Network Panel.
PlasmoidItem {
    id: root
    property string kind: "none"        // wifi | wired | none
    property int signal: 0
    property string connectivity: "unknown"
    property string name: ""

    readonly property string iconName: kind === "wifi"
        ? "network-wireless-signal-" + (signal > 75 ? "excellent" : signal > 50 ? "good" : signal > 25 ? "ok" : "weak")
        : kind === "wired" ? (connectivity === "full" ? "network-wired-activated" : "network-wired-no-route")
        : "network-offline"

    Plasmoid.icon: iconName
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: "Network"
    toolTipSubText: kind === "none" ? "Disconnected" : name + (connectivity === "full" ? "" : " (no internet)")
    preferredRepresentation: compactRepresentation
    // the real panel is the Quickshell one; this only exists so Plasma has something to fall back to
    fullRepresentation: Item {}
    // the tray may expand us instead of passing the click on: open the panel then
    onExpandedChanged: if (expanded) {
        expanded = false
        runner.run("qs -c achref-sound ipc call panel close >/dev/null 2>&1; qs -c achref-network ipc call panel open ''")
    }

    P5Support.DataSource {
        engine: "executable"
        connectedSources: ["nmcli -t -f TYPE,STATE,CONNECTION device; echo CONN $(nmcli networking connectivity); nmcli -t -f IN-USE,SIGNAL device wifi list --rescan no | grep '^\\*' | sed 's/^/SIG /'"]
        interval: 4000
        onNewData: (source, data) => {
            let wifi = "", wired = "", sig = 0, conn = "unknown"
            for (const line of (data["stdout"] || "").split("\n")) {
                if (line.startsWith("CONN ")) { conn = line.slice(5).trim(); continue }
                if (line.startsWith("SIG ")) { sig = Number(line.split(":")[1]) || 0; continue }
                const f = line.split(":")
                if (f[1] !== "connected") continue
                if (f[0] === "wifi" && !wifi) wifi = f.slice(2).join(":")
                else if ((f[0] === "ethernet" || f[0] === "vlan") && !wired) wired = f.slice(2).join(":")
            }
            root.kind = wifi ? "wifi" : wired ? "wired" : "none"
            root.name = wifi || wired
            root.signal = sig
            root.connectivity = conn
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
            fallback: "network-wired"
            active: area.containsMouse
        }
        onClicked: runner.run("qs -c achref-sound ipc call panel close >/dev/null 2>&1; qs -c achref-network ipc call panel toggle '" + Screen.name + "'")
    }
}
