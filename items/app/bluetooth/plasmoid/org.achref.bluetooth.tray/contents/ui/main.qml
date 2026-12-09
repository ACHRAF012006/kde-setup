import QtQuick
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

// Tray icon: opens the Bluetooth page of the tray panel. Hidden when there's no Bluetooth adapter.
PlasmoidItem {
    id: root
    property bool adapter: false
    property bool powered: false
    property int connected: 0

    readonly property string iconName: !powered ? "network-bluetooth-inactive"
        : connected > 0 ? "network-bluetooth-activated" : "network-bluetooth"
    Plasmoid.icon: iconName
    Plasmoid.status: adapter ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    toolTipMainText: "Bluetooth"
    toolTipSubText: !adapter ? "No adapter" : !powered ? "Off" : connected > 0 ? connected + " connected" : "On"
    preferredRepresentation: compactRepresentation
    fullRepresentation: Item {}
    onExpandedChanged: if (expanded) {
        expanded = false
        runner.run("qs -c achref-tray ipc call panel open bluetooth ''")
    }

    P5Support.DataSource {
        engine: "executable"
        connectedSources: ["a=$(ls /sys/class/bluetooth 2>/dev/null | grep -m1 '^hci'); [ -z \"$a\" ] && { echo NONE; exit; }; "
            + "echo POWERED $(timeout 2 busctl get-property org.bluez /org/bluez/$a org.bluez.Adapter1 Powered 2>/dev/null); "
            + "echo CONNECTED $(timeout 2 bluetoothctl devices Connected 2>/dev/null | grep -c '^Device')"]
        interval: 4000
        onNewData: (source, data) => {
            const out = data["stdout"] || ""
            root.adapter = out.indexOf("NONE") < 0 && out.length > 0
            root.powered = /POWERED b true/.test(out)
            const c = out.match(/CONNECTED (\d+)/)
            root.connected = c ? Number(c[1]) : 0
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
            if (m.button === Qt.MiddleButton) runner.run("bluetoothctl power " + (root.powered ? "off" : "on"))
            else runner.run("qs -c achref-tray ipc call panel toggle bluetooth '" + Screen.name + "'")
        }
    }
}
