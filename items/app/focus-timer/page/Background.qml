import QtQuick
import Quickshell

Scope {
    // Keep the deadline and completion notification alive with the panel closed.
    Component.onCompleted: FocusTimer.seconds
}
