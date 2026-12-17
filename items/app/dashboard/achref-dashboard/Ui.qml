pragma Singleton
import QtQuick
import Quickshell

// Shared UI state
Singleton {
    property bool shown: false          // a dashboard is open (drives the card entrance animations)
    property bool notchVisible: true    // a closed notch is on screen (runs the beats / vinyl spin)

    signal closeRequested()             // e.g. after bringing the media app to the front
}
