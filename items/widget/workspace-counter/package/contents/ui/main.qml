import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as Tasks

PlasmoidItem {
    id: root
    PillLayer { host: root }
    Tasks.VirtualDesktopInfo { id: info }
    readonly property int current: Math.max(1, info.desktopIds.indexOf(info.currentDesktop) + 1)
    readonly property int total: Math.max(1, info.numberOfDesktops)
    readonly property int slotWidth: 80
    Layout.minimumWidth: slotWidth
    Layout.preferredWidth: slotWidth
    Layout.maximumWidth: slotWidth
    Layout.fillWidth: false
    preferredRepresentation: fullRepresentation
    toolTipMainText: "Workspace " + current + " of " + total
    toolTipSubText: "Ctrl+Super+← / → to switch • Super+W for overview"
    fullRepresentation: Item {
        Layout.minimumWidth: root.slotWidth
        Layout.preferredWidth: root.slotWidth
        Layout.maximumWidth: root.slotWidth
        clip: true
        Row {
            anchors.centerIn: parent
            spacing: 5
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: "#45d8c4"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.current).padStart(2, "0")
                color: Kirigami.Theme.textColor
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 11
                rotation: 18
                color: Qt.alpha(Kirigami.Theme.textColor, 0.35)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String(root.total).padStart(2, "0")
                color: Qt.alpha(Kirigami.Theme.textColor, 0.68)
                font.pixelSize: 12
            }
        }
    }
}
