import QtQuick
import QtQuick.Window
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root
    Plasmoid.icon: "chronometer"
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    toolTipMainText: "Focus Timer"
    preferredRepresentation: compactRepresentation
    fullRepresentation: Item {}

    function openTimer(action, output) {
        const screen = /^[a-zA-Z0-9_.:-]+$/.test(output) ? output : ""
        runner.connectSource("qs -c achref-tray ipc call panel " + action + " focus_timer '" + screen + "' # " + Date.now())
    }

    onExpandedChanged: if (expanded) {
        expanded = false
        openTimer("open", "")
    }

    P5Support.DataSource {
        id: runner
        engine: "executable"
        onNewData: source => disconnectSource(source)
    }

    compactRepresentation: QQC2.AbstractButton {
        id: trigger
        Accessible.name: "Focus Timer"
        onClicked: root.openTimer("toggle", Screen.name)
        background: Kirigami.Icon {
            source: "chronometer"
            active: trigger.hovered || trigger.activeFocus
        }
    }
}
