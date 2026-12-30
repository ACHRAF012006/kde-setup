registerShortcut("achref-notch-toggle", "Toggle Notch", "Meta+Shift+N", function () {
    callDBus("org.achref.Notch", "/Fullscreen", "org.achref.Notch.Fullscreen",
             "toggleNotch", workspace.activeScreen ? workspace.activeScreen.name : "");
});
