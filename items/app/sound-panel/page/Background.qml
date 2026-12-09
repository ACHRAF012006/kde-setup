// Loaded by the tray program at start and kept running (pages themselves only exist while the
// panel is open): restores and saves each app's volume.
import QtQuick
import Quickshell

Scope {
    Component.onCompleted: AppVolumes.saved     // start the singleton
}
