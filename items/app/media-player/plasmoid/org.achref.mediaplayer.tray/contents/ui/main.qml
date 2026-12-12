import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    Plasmoid.icon: "multimedia-player"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: "Media Player"
    preferredRepresentation: compactRepresentation
    fullRepresentation: Item {}

    onExpandedChanged: if (expanded) {
        expanded = false
        runner.open("open", "")
    }

    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: source => disconnectSource(source)
        function open(action, screen) {
            const output = /^[a-zA-Z0-9_.-]+$/.test(screen) ? screen : ""
            connectSource("qs -c achref-tray ipc call panel " + action + " media_player '" + output + "' # " + Date.now())
        }
    }

    compactRepresentation: QQC2.AbstractButton {
        id: button
        Accessible.name: "Media Player"
        contentItem: Kirigami.Icon {
            source: "multimedia-player"
            active: button.hovered || button.visualFocus
        }
        onClicked: runner.open("toggle", Screen.name)
    }
}
