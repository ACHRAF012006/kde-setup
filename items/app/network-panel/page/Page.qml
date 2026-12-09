// Network's page in the tray panel: the connection, its details, Wi-Fi and saved connections.
import QtQuick
import qs

Item {
    readonly property string title: "Network"
    readonly property string glyph: Theme.iNet
    readonly property var settings: ["kcmshell6", "kcm_networkmanagement"]
    implicitHeight: content.implicitHeight
    NetworkPage { id: content; width: parent.width }
    // traffic and details are only measured while the page is on screen
    Component.onCompleted: Net.active = true
    Component.onDestruction: Net.active = false
}
