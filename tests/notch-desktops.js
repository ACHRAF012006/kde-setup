// Run with Node. Simulate KWin desktop changes without opening any windows.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const desktops = [{id: "first"}, {id: "second"}];
let changed;
const signal = {connect() {}};
const workspace = {
    desktops, currentDesktop: desktops[0], windowList: () => [],
    currentDesktopChanged: {connect(fn) { changed = fn; }},
    windowAdded: signal, windowActivated: signal
};
const moves = [];
vm.runInNewContext(fs.readFileSync(__dirname + "/../items/app/dashboard/achref-dashboard/fullscreen.js", "utf8"), {
    workspace,
    callDBus(service, path, iface, method, argument) {
        if (method === "switchDesktop") moves.push(argument);
    }
});
changed();
workspace.currentDesktop = desktops[1];
changed();
workspace.currentDesktop = desktops[0];
changed();
assert.deepEqual(moves, ["right", "left"]);
