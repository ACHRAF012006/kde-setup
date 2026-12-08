pragma Singleton
import QtQuick
import Quickshell

// Shared UI state
Singleton {
    property bool shown: false          // a dashboard is open (drives the card entrance animations)
    property bool notchVisible: true    // a closed notch is on screen (runs the beats / vinyl spin)
    property bool flyingClock: false    // the clock is flying from the notch to the clock card

    // the volume / network panels opened from the tray icons
    property bool ccOpen: false
    property string ccPage: "audio"      // audio | network
    property string ccScreen: ""         // screen name it opens on ("" = first screen)
    function openPanel(page, screen) {
        if (ccOpen && ccPage === page && (screen === "" || screen === ccScreen)) { ccOpen = false; return }
        ccPage = page
        if (screen !== "") ccScreen = screen
        ccOpen = true
    }

    signal closeRequested()             // e.g. after bringing the media app to the front
}
