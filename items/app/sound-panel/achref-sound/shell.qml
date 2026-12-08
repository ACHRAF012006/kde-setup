// Sound panel: opened from its tray icon.
//   qs -c achref-sound ipc call panel toggle <screen name>   (or open / close)
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    Variants {
        model: Quickshell.screens
        Panel {}
    }
    // the Top Notch Dashboard (if installed) skips its volume pop-up while this is open
    Connections {
        target: PanelState
        function onOpenChanged() {
            Quickshell.execDetached(["qs", "-c", "achref-dashboard", "ipc", "call", "dashboard", "quietVolume", PanelState.open ? "true" : "false"])
        }
    }

    IpcHandler {
        target: "panel"
        function toggle(screen: string): void { PanelState.toggle(screen) }
        function open(screen: string): void { PanelState.show(screen) }
        function close(): void { PanelState.open = false }
    }
}
