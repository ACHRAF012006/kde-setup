// achref's dashboard for KDE Plasma: hover the notch at the top centre of the screen.
// Shortcut: qs -c achref-dashboard ipc call dashboard toggle
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    Variants {
        id: dashboards
        model: Quickshell.screens
        Dashboard {}
    }

    // volume mixer / network panel, opened from the tray icons
    Variants {
        model: Quickshell.screens
        ControlCenter {}
    }
    Binding {
        target: Net
        property: "active"
        value: Ui.ccOpen && Ui.ccPage === "network"
    }

    Binding {
        target: Ui
        property: "shown"
        value: dashboards.instances.some(w => w.open)
    }

    Binding {
        target: Ui
        property: "notchVisible"
        value: dashboards.instances.some(w => !w.open)
    }

    Binding {
        target: Stats
        property: "active"
        value: dashboards.instances.some(w => w.open) || (Ui.ccOpen && Ui.ccPage === "network")
    }

    IpcHandler {
        target: "dashboard"
        function raiseMedia(): void { Media.raise() }
        function mediaInfo(): string { return JSON.stringify({ player: Media.hasPlayer ? Media.player.identity : null, title: Media.title, canRaise: Media.canRaise }) }
        function toggle(): void { if (dashboards.instances.length > 0) dashboards.instances[0].toggle() }
        function open(): void { const w = dashboards.instances[0]; if (w && !w.open) w.toggle() }
        function close(): void { for (const w of dashboards.instances) w.open = false }
        // the tray icons call these: panel audio|network [screen name]
        function panel(page: string, screen: string): void { Ui.openPanel(page, screen) }
        function closePanel(): void { Ui.ccOpen = false }
        function tab(index: int): void { const w = dashboards.instances[0]; if (w) { w.tab = index; if (!w.open) w.toggle() } }
    }
}
