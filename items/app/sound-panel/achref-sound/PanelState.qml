pragma Singleton
import QtQuick
import Quickshell

// Is the panel open, and on which screen (its name, "" = the first screen)
Singleton {
    property bool open: false
    property string screen: ""
    function toggle(name) {
        if (open && (name === "" || name === screen)) { open = false; return }
        if (name !== "") screen = name
        open = true
    }
    function show(name) { if (name !== "") screen = name; open = true }
}
