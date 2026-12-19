// Run with Node. Exercise the KWin script without touching real desktops.
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const event = {connect() {}};
const first = {id: "a", name: "Desktop 1"};
const manual = {id: "b", name: "Desktop 2"};
let windows = [], serial = 0, now = 0;
const workspace = {
    currentDesktop: first, desktops: [first, manual],
    currentDesktopChanged: event, windowRemoved: event, windowAdded: event,
    windowList() { return windows; },
    createDesktop(index, name) { this.desktops.push({id: ++serial, name}); },
    removeDesktop(d) { this.desktops.splice(this.desktops.indexOf(d), 1); }
};
const context = {
    workspace, QTimer: class { start() {} timeout = event; }, Date: {now: () => now += 500},
    registerShortcut() {}
};
vm.runInNewContext(fs.readFileSync(__dirname + "/main.js", "utf8"), context);
context.moveDesktop(-1);
assert.equal(workspace.currentDesktop, first);
context.moveDesktop(1);
context.moveDesktop(1);
const created = workspace.currentDesktop;
context.trimDesktops();
assert.equal(workspace.desktops.length, 3);
windows = [{desktops: [created]}];
context.moveDesktop(-1);
context.trimDesktops();
assert.equal(workspace.desktops.length, 3);
windows = [{onAllDesktops: true}];
context.trimDesktops();
assert.deepEqual(workspace.desktops, [first, manual]);
context.moveDesktop(1);
workspace.currentDesktop.name = "Work";
context.moveDesktop(-1);
context.trimDesktops();
assert.equal(workspace.desktops.length, 3);

workspace.currentDesktop = workspace.desktops.at(-1);
context.moveDesktop(1,true);
assert.equal(workspace.desktops.length,3);
workspace.activeWindow={desktops:[workspace.currentDesktop]};
workspace.slotWindowToDesktopRight=function() {
    this.currentDesktop=this.desktops[this.desktops.indexOf(this.currentDesktop)+1];
    this.activeWindow.desktops=[this.currentDesktop];
};
context.moveDesktop(1,true);
assert.equal(workspace.desktops.length,4);
assert.equal(workspace.activeWindow.desktops[0],workspace.desktops[3]);
