import QtQuick
import QtQuick.Layouts
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as K

Item {
    id: backdrop
    required property Item host
    readonly property Item grid: host.parent?.parent ?? null
    readonly property var panel: grid?.parent?.parent?.plasmoid ?? null
    readonly property bool active: panel?.pluginName === "org.kde.panel" && panel.location === PlasmaCore.Types.TopEdge
    parent: grid?.parent ?? null
    visible: active
    anchors.fill: parent
    z: -1
    function widget(name) {
        return grid?.children.find(c => c.applet?.plasmoid?.pluginName === name) ?? null
    }
    readonly property Item launcher: widget("org.kde.plasma.kickoff")
    readonly property Item counter: widget("local.workspace.counter")
    readonly property Item tasks: widget("org.kde.plasma.icontasks")
    readonly property Item tray: widget("org.kde.plasma.systemtray")
    readonly property Item desktop: widget("org.kde.plasma.showdesktop")
    Binding {
        target: backdrop.active ? backdrop.panel : null
        property: "backgroundHints"
        value: PlasmaCore.Types.NoBackground
        when: backdrop.active
    }
    component Capsule: Rectangle {
        required property Item first
        property Item last: first
        property real leftInset: -2
        property real rightInset: -2
        readonly property real edge: last ? last.x + last.width : 0
        visible: !!first && !!last && width > 0
        x: (first?.x ?? 0) + leftInset
        width: Math.max(0, edge - (first?.x ?? 0) - leftInset - rightInset)
        height: Math.min(26, backdrop.grid?.height ?? 0)
        y: Math.round(((backdrop.grid?.height ?? 0) - height)/2)
        radius: height / 2
        color: K.Theme.backgroundColor.hslLightness < 0.5 ? "#e5282930" : "#daffffff"
        border.color: Qt.alpha(K.Theme.textColor, 0.10)
    }
    Capsule {
        first: backdrop.launcher ?? backdrop.counter
        last: backdrop.counter
        rightInset: 4
    }
    Capsule {
        first: backdrop.tasks
        width: first ? Math.max(0, Math.min(first.width, first.Layout.preferredWidth) + 4) : 0
    }
    Capsule { first: backdrop.tray; last: backdrop.desktop ?? backdrop.tray }
}
