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

workspace.windowList().forEach(watchWindow);
workspace.windowAdded.connect(watchWindow);
workspace.windowActivated.connect(reportFullscreen);
reportFullscreen();
