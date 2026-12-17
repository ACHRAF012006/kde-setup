// Keep desktop numbers stable. Only trim the empty end of the row.
function trimDesktops() {
    const list = workspace.desktops.slice();
    const current = workspace.currentDesktop.id;
    const used = new Set([current]);
    for (const w of workspace.windowList()) {
        if (!w.onAllDesktops) {
            for (const d of w.desktops) used.add(d.id);
        }
    }
    for (let i = list.length - 1; i > 0; --i) {
        const d = list[i];
        if (used.has(d.id) || d.id === workspace.currentDesktop.id ||
            !/^Desktop [0-9]+$/.test(d.name)) break;
        workspace.removeDesktop(d);
    }
}

// Wait for window moves and the desktop animation to settle.
let restoring = true;
const cleanup = new QTimer();
cleanup.singleShot = true;
cleanup.timeout.connect(trimDesktops);
function scheduleCleanup() { if (!restoring) cleanup.start(900); }
workspace.currentDesktopChanged.connect(scheduleCleanup);
workspace.windowRemoved.connect(scheduleCleanup);
function watchWindow(w) {
    w.desktopsChanged.connect(scheduleCleanup);
}
workspace.windowList().forEach(watchWindow);
workspace.windowAdded.connect(watchWindow);

// Allow time for session restore before the first automatic cleanup.
const startup = new QTimer();
startup.singleShot = true;
startup.timeout.connect(function() { restoring = false; scheduleCleanup(); });
startup.start(20000);

let lastCreation = 0;
function moveDesktop(step) {
    const desktops = workspace.desktops;
    const index = desktops.findIndex(d => d.id === workspace.currentDesktop.id);
    if (index < 0 || index + step < 0) return;
    const target = index + step;
    if (target < desktops.length) {
        workspace.currentDesktop = desktops[target];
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
    if (workspace.desktops.length === count + 1)
        workspace.currentDesktop = workspace.desktops[count];
}
registerShortcut("GrowDesktopLeft", "Switch left (stop at desktop 1)", "Ctrl+Meta+Left", () => moveDesktop(-1));
registerShortcut("GrowDesktopRight", "Switch or create desktop to the right", "Ctrl+Meta+Right", () => moveDesktop(1));
