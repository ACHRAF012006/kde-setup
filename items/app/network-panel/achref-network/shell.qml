// Network panel: opened from its tray icon.
//   qs -c achref-network ipc call panel toggle <screen name>   (or open / close)
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    Variants {
        model: Quickshell.screens
        Panel {}
    }
    Binding { target: Net; property: "active"; value: PanelState.open }

    IpcHandler {
        target: "panel"
        function toggle(screen: string): void { PanelState.toggle(screen) }
        function open(screen: string): void { PanelState.show(screen) }
        function close(): void { PanelState.open = false }
    }
}
