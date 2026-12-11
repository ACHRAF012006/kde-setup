pragma Singleton
import QtQuick
import Quickshell

// Which page is open (sound, network, power…), and on which screen ("" = the first one).
Singleton {
    property bool open: false
    property string page: ""
    property string screen: ""
    function toggle(name, scr) {
        if (open && page === name && (scr === "" || scr === screen)) { open = false; return }
        show(name, scr)
    }
    function show(name, scr) {
        page = name
        if (scr !== "") screen = scr
        open = true
    }
}
