// Run with Node. Simulate KWin desktop changes without opening any windows.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const desktops = [{id: "first"}, {id: "second"}];
let changed, added;
const events = [];
const signal = {connect() {}};
const workspace = {
    desktops, currentDesktop: desktops[0], windowList: () => [],
    currentDesktopChanged: {connect(fn) { changed = fn; }},
    windowAdded: {connect(fn) { added = fn; }}, windowActivated: signal
};
const moves = [];
vm.runInNewContext(fs.readFileSync(__dirname + "/../items/app/dashboard/achref-dashboard/fullscreen.js", "utf8"), {
    workspace,
    callDBus(service, path, iface, method, argument) {
        if (method === "notifyBanner") events.push(method);
        if (method === "switchDesktop") moves.push(argument);
    }
});
changed();
workspace.currentDesktop = desktops[1];
changed();
workspace.currentDesktop = desktops[0];
changed();
assert.deepEqual(moves, ["right", "left"]);

const windowSignals = {fullScreenChanged: signal, outputChanged: signal, minimizedChanged: signal};
added(windowSignals);
added({...windowSignals, notification: true});
added({...windowSignals, criticalNotification: true});
assert.deepEqual(events, ["notifyBanner", "notifyBanner"]);
let callback;
vm.runInNewContext(fs.readFileSync(__dirname + "/../items/app/dashboard/achref-dashboard/shortcut.js", "utf8"), {
    workspace: {activeScreen: {name: "DP-1"}},
    registerShortcut(id, title, key, fn) {
        assert.equal(key, "Meta+Shift+N");
        callback = fn;
    },
    callDBus(service, path, iface, method, output) { events.push([method, output]); }
});
callback();
assert.deepEqual(events.at(-1), ["toggleNotch", "DP-1"]);
