// Only auto-created desktops are eligible. Keep manual and renamed desktops.
const generated = new Map();
function trimDesktops() {
    const list = workspace.desktops.slice();
    const current = workspace.currentDesktop.id;
    const used = new Set([current]);
    for (const w of workspace.windowList()) {
        if (!w.onAllDesktops && !w.desktopWindow && !w.dock && !w.deleted) {
            for (const d of w.desktops) used.add(d.id);
        }
    }
    for (let i = list.length - 1; i > 0; --i) {
        const d = list[i];
        if (used.has(d.id) || generated.get(d.id) !== d.name) continue;
        generated.delete(d.id);
        workspace.removeDesktop(d);
    }
}

// Wait for window moves and the desktop animation to settle.
const cleanup = new QTimer();
cleanup.singleShot = true;
cleanup.timeout.connect(trimDesktops);
function scheduleCleanup() { cleanup.start(900); }
workspace.currentDesktopChanged.connect(scheduleCleanup);
workspace.windowRemoved.connect(scheduleCleanup);
function watchWindow(w) {
    w.desktopsChanged.connect(scheduleCleanup);
}
workspace.windowList().forEach(watchWindow);
workspace.windowAdded.connect(watchWindow);

let lastCreation = 0;
function moveDesktop(step, withWindow = false) {
    const w = withWindow ? workspace.activeWindow : null;
    if (withWindow && (!w || w.desktopWindow || w.dock || w.onAllDesktops)) return;
    function go(d) {
        if (!withWindow) workspace.currentDesktop = d;
        else if (workspace.activeWindow === w) workspace.slotWindowToDesktopRight();
        scheduleCleanup();
    }
    const desktops = workspace.desktops;
    const index = desktops.findIndex(d => d.id === workspace.currentDesktop.id);
    if (index < 0 || index + step < 0) return;
    const target = index + step;
    if (target < desktops.length) {
        go(desktops[target]);
        return;
    }
    // Ignore bursts of key repeat at the right edge.
    const now = Date.now();
    if (now - lastCreation < 300) return;
    lastCreation = now;
    const count = desktops.length;
    let number = count + 1;
    while (desktops.some(d => d.name === "Desktop " + number)) ++number;
    workspace.createDesktop(count, "Desktop " + number);
    if (workspace.desktops.length === count + 1) {
        const created = workspace.desktops[count];
        generated.set(created.id, created.name);
        go(created);
    }
}
registerShortcut("GrowDesktopLeft", "Switch left (stop at desktop 1)", "Ctrl+Meta+Left", () => moveDesktop(-1));
registerShortcut("GrowDesktopRight", "Switch or create desktop to the right", "Ctrl+Meta+Right", () => moveDesktop(1));
registerShortcut("GrowWindowRight", "Move window right or create desktop", "Ctrl+Shift+Meta+Right", () => moveDesktop(1, true));
