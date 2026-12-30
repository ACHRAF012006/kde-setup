// achref's dashboard for KDE Plasma: hover the notch at the top centre of the screen.
// Shortcut: qs -c achref-dashboard ipc call dashboard toggle
import QtQuick
import Quickshell
import Quickshell.Io
import "DashboardLayout.js" as LayoutSpec

ShellRoot {
    id: shell
    property string fullscreenOutput: ""
    property bool tracksFullscreen: false

    // A Wayland placeholder has no connector name. Never attach a panel to it.
    readonly property var outputs: Quickshell.screens.filter(s => s.name && s.width > 0 && s.height > 0)
    property bool remapping: false
    function remapDisplays() {
        shell.remapping = true
        // Let the old surfaces leave the compositor before rebuilding them.
        restoreSurfaces.restart()
    }
    Timer { id: restoreSurfaces; interval: 100; onTriggered: shell.remapping = false }
    Timer { id: wakeDelay; interval: 850; onTriggered: shell.remapDisplays() }
    Process {
        running: true
        command: ["python3", Quickshell.shellPath("fullscreen.py")]
        stdout: SplitParser {
            onRead: data => {
                const event = JSON.parse(data)
                if (typeof event === "string") {
                    shell.fullscreenOutput = event
                    shell.tracksFullscreen = true
                } else if (event.desktop) {
                    for (const w of dashboards.instances)
                        w.slideDesktop(event.desktop === "right" ? 1 : -1)
                } else if (event.resume) {
                    wakeDelay.restart()
                } else if (event.toggle !== undefined) {
                    const windows = dashboards.instances
                    const target = windows.find(w => w.modelData.name === event.toggle) || windows[0]
                    if (target) target.toggle(true)
                } else if (event.banner) {
                    if (Stats.showNotifications && !Osd.active)
                        Osd.show("notification", Theme.icon(0xF009A), "New notification")
                } else if (event.osd) {
                    Osd.showSystem(event.icon, event.text, event.percent, event.maximum)
                }
            }
        }
        onExited: {
            shell.fullscreenOutput = ""
            shell.tracksFullscreen = false
        }
    }

    Variants {
        id: dashboards
        model: !Stats.configLoaded || shell.remapping ? [] : shell.outputs
        Dashboard {
            tracksFullscreen: shell.tracksFullscreen
            fullscreen: shell.tracksFullscreen && !!shell.fullscreenOutput && shell.fullscreenOutput === modelData.name
        }
    }

    Binding {
        target: Ui
        property: "shown"
        value: dashboards.instances.some(w => w.open)
    }

    Binding {
        target: Ui
        property: "notchVisible"
        value: dashboards.instances.some(w => !w.open && w.shown && !w.osdShown)
    }

    Binding {
        target: Stats
        property: "active"
        value: dashboards.instances.some(w => w.open)
    }

    IpcHandler {
        target: "timer"
        function refresh(): void { FocusTimer.refreshAvailability() }
    }

    IpcHandler {
        target: "dashboard"
        function refreshDisplays(): void { wakeDelay.restart() }
        function displayCount(): int { return dashboards.instances.length }
        function raiseMedia(): void { Media.raise() }
        function mediaInfo(): string { return JSON.stringify({ player: Media.hasPlayer ? Media.player.identity : null, title: Media.title, canRaise: Media.canRaise }) }
        function toggle(): void { if (dashboards.instances.length > 0) dashboards.instances[0].toggle(true) }
        function open(): void { const w = dashboards.instances[0]; if (w && !w.open) w.toggle() }
        function close(): void { for (const w of dashboards.instances) w.open = false }
        function popup(kind: string, title: string, detail: string, value: string, valueText: string): void { Osd.popup(kind, title, detail, Number(value), valueText) }
        function tab(index: int): void {
            const window = dashboards.instances[0]
            const entry = LayoutSpec.tabs[index]
            if (window && entry) window.selectTab(entry.key)
        }
    }
}
