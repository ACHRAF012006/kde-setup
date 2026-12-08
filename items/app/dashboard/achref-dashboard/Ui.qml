pragma Singleton
import QtQuick
import Quickshell

// Shared UI state
Singleton {
    property bool shown: false          // a dashboard is open (drives the card entrance animations)
    property bool notchVisible: true    // a closed notch is on screen (runs the beats / vinyl spin)
    property bool flyingClock: false    // the clock is flying from the notch to the clock card

    property bool quietVolume: false    // no volume pop-up (the Sound Panel is open and shows it)

    signal closeRequested()             // e.g. after bringing the media app to the front
}
