function reportFullscreen() {
    const window = workspace.activeWindow;
    const output = window && window.fullScreen && !window.minimized ? window.output : null;
    callDBus("org.achref.Notch", "/Fullscreen", "org.achref.Notch.Fullscreen",
             "setOutput", output ? output.name : "");
}

function watchWindow(window) {
    window.fullScreenChanged.connect(reportFullscreen);
    window.outputChanged.connect(reportFullscreen);
    window.minimizedChanged.connect(reportFullscreen);
}

// Layer-shell surfaces are shared by all desktops. Signal actual switches only.
let previousDesktop = workspace.currentDesktop.id;
workspace.currentDesktopChanged.connect(function () {
    const desktops = workspace.desktops;
    const from = desktops.findIndex(d => d.id === previousDesktop);
    previousDesktop = workspace.currentDesktop.id;
    const to = desktops.findIndex(d => d.id === previousDesktop);
    if (from >= 0 && to >= 0 && from !== to)
        callDBus("org.achref.Notch", "/Fullscreen", "org.achref.Notch.Fullscreen",
                 "switchDesktop", to > from ? "right" : "left");
});

workspace.windowList().forEach(watchWindow);
workspace.windowAdded.connect(function (window) {
    watchWindow(window);
    if (window.notification || window.criticalNotification)
        callDBus("org.achref.Notch", "/Fullscreen", "org.achref.Notch.Fullscreen", "notifyBanner");
});
workspace.windowActivated.connect(reportFullscreen);
reportFullscreen();
