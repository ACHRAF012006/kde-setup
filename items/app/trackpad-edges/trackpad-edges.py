#!/usr/bin/env python3
"""Trackpad Edges: edge gestures for laptop touchpads on KDE Plasma (Wayland).

  right edge, slide up/down  -> volume
  left edge,  slide up/down  -> screen brightness
  bottom edge, slide sideways -> scrub the playing media (full width = 20% of its length)
  three-finger tap            -> turn the edge gestures off / on

How: the real touchpad is grabbed and every event is copied to a virtual touchpad with the
same name and ids, so libinput/KWin see a normal touchpad with your usual settings. A touch
that starts at an edge and moves along it is kept back and turned into a gesture instead.
Taps, clicks and moves away from the edge are passed through unchanged.

Settings (optional): ~/.config/trackpad-edges.json, see DEFAULTS below.
"""
import json
import math
import select
import os
import shutil
import subprocess
import sys
import time

import evdev
from evdev import ecodes as E

DEFAULTS = {
    "side_mm": 7.0,          # width of the left/right edge strips
    "bottom_mm": 5.0,        # height of the bottom edge strip
    "decide_mm": 2.5,        # finger travel before deciding gesture vs normal use
    "volume_per_height": 1.0,      # sliding the full pad height changes volume by 100%
    "brightness_per_height": 1.0,  # ... and brightness by 100%
    "scrub_per_width": 0.20,       # sliding the full pad width moves 20% of the media length
    "left": "brightness",
    "right": "volume",
    "bottom": "media",
}
DEBUG = "--debug" in sys.argv
HERE = os.path.dirname(os.path.realpath(__file__))
FINGER_TOOLS = {E.BTN_TOOL_FINGER: 1, E.BTN_TOOL_DOUBLETAP: 2, E.BTN_TOOL_TRIPLETAP: 3,
                E.BTN_TOOL_QUADTAP: 4, E.BTN_TOOL_QUINTTAP: 5}


def log(*a):
    if DEBUG:
        print(*a, flush=True)


def load_config():
    cfg = dict(DEFAULTS)
    path = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")), "trackpad-edges.json")
    try:
        with open(path) as f:
            cfg.update({k: v for k, v in json.load(f).items() if k in DEFAULTS})
    except FileNotFoundError:
        pass
    except Exception as ex:
        print(f"Ignoring {path}: {ex}", file=sys.stderr)
    return cfg


# ---------------------------------------------------------------------------- desktop side
class Desktop:
    # Note: proxies use introspect=False. Without an event loop python-dbus never finishes its
    # introspection, and "ignore_reply" calls made meanwhile are queued forever (never sent).
    def __init__(self):
        import dbus
        self.dbus = dbus
        self.bus = dbus.SessionBus()
        self._proc = None

    def _osd(self, method, *args):
        try:
            osd = self.bus.get_object("org.kde.plasmashell", "/org/kde/osdService", introspect=False)
            getattr(osd, method)(*args, dbus_interface="org.kde.osdService", ignore_reply=True)
        except Exception as ex:
            log("osd:", ex)

    def _run(self, cmd):
        # one helper process at a time; skip an update rather than pile them up
        if self._proc and self._proc.poll() is None:
            return False
        self._proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True

    # ---- volume (PipeWire via wpctl, Plasma's volume popup)
    def get_volume(self):
        out = subprocess.run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], capture_output=True, text=True).stdout
        try:
            return float(out.split()[1]), "[MUTED]" in out
        except (IndexError, ValueError):
            return 0.5, False

    def set_volume(self, v, unmute):
        cmd = ["sh", "-c", ("wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; " if unmute else "") +
               f"wpctl set-volume @DEFAULT_AUDIO_SINK@ {v:.3f}"]
        if self._run(cmd):
            self._osd("volumeChanged", self.dbus.Int32(round(v * 100)), self.dbus.Int32(100))
            return True
        return False

    # ---- brightness (PowerDevil; it shows its own popup)
    def adjust_brightness(self, delta):
        try:
            sb = self.bus.get_object("org.kde.ScreenBrightness", "/org/kde/ScreenBrightness", introspect=False)
            sb.AdjustBrightnessRatio(self.dbus.Double(delta), self.dbus.UInt32(0),
                                     dbus_interface="org.kde.ScreenBrightness", ignore_reply=True)
        except Exception as ex:
            log("brightness:", ex)

    # ---- media (MPRIS)
    def find_player(self):
        """The playing player with the most info (browsers list the same video twice)."""
        best, best_score = None, -1
        for name in self.bus.list_names():
            if not str(name).startswith("org.mpris.MediaPlayer2."):
                continue
            try:
                obj = self.bus.get_object(name, "/org/mpris/MediaPlayer2", introspect=False)
                props = obj.GetAll("org.mpris.MediaPlayer2.Player", dbus_interface="org.freedesktop.DBus.Properties")
            except Exception:
                continue
            md = props.get("Metadata", {})
            length = int(md.get("mpris:length", 0) or 0)
            if not props.get("CanSeek", False) or length <= 0:
                continue
            score = (100 if props.get("PlaybackStatus") == "Playing" else 0) \
                + (4 if md.get("xesam:title") else 0) + (2 if md.get("xesam:artist") else 0) + (2 if md.get("mpris:artUrl") else 0)
            if score > best_score:
                best_score = score
                best = {"name": name, "obj": obj, "trackid": self.dbus.ObjectPath(str(md.get("mpris:trackid") or "/org/mpris/MediaPlayer2/TrackList/NoTrack")),
                        "length": length / 1e6, "position": int(props.get("Position", 0)) / 1e6}
        return best

    def seek(self, player, seconds):
        try:
            player["obj"].SetPosition(player["trackid"], self.dbus.Int64(int(seconds * 1e6)),
                                      dbus_interface="org.mpris.MediaPlayer2.Player", ignore_reply=True)
        except Exception as ex:
            log("seek:", ex)

    def show_text(self, icon, text):
        self._osd("showText", icon, text)


def fmt(sec):
    sec = max(0, int(sec))
    h, m, s = sec // 3600, sec % 3600 // 60, sec % 60
    return f"{h}:{m:02d}:{s:02d}" if h else f"{m}:{s:02d}"


STATE = os.path.join(os.environ.get("XDG_STATE_HOME", os.path.expanduser("~/.local/state")), "trackpad-edges-off")


def read_enabled():
    return not os.path.exists(STATE)


def write_enabled(on):
    try:
        if on:
            os.remove(STATE)
        else:
            os.makedirs(os.path.dirname(STATE), exist_ok=True)
            open(STATE, "w").close()
    except OSError:
        pass


# ---------------------------------------------------------------------------- gestures
class Gesture:
    def __init__(self, kind, desk, cfg, pad):
        self.kind, self.desk, self.cfg, self.pad = kind, desk, cfg, pad
        self.last_sent = 0.0
        if kind == "volume":
            self.v0, self.muted = desk.get_volume()
            self.sent = self.v0
        elif kind == "brightness":
            self.applied = 0.0
        elif kind == "media":
            self.player = desk.find_player()
            self.target = self.player["position"] if self.player else 0
            self.sent = self.target
            if not self.player:
                desk.show_text("media-playback-stopped", "Nothing to scrub")
        log("gesture start", kind)

    def update(self, dx_mm, dy_mm, final=False):
        now = time.monotonic()
        up = -dy_mm / self.pad["height_mm"]          # fraction of pad height, up = positive
        right = dx_mm / self.pad["width_mm"]         # fraction of pad width, right = positive
        if self.kind == "volume":
            v = min(1.0, max(0.0, self.v0 + up * self.cfg["volume_per_height"]))
            if abs(v - self.sent) >= 0.01 or (final and v != self.sent):
                if self.desk.set_volume(v, self.muted and v > self.v0):
                    self.sent = v
        elif self.kind == "brightness":
            want = up * self.cfg["brightness_per_height"]
            if abs(want - self.applied) >= 0.01 and (now - self.last_sent > 0.03 or final):
                self.desk.adjust_brightness(want - self.applied)
                self.applied = want
                self.last_sent = now
        elif self.kind == "media" and self.player:
            L = self.player["length"]
            self.target = min(max(0.0, self.player["position"] + right * self.cfg["scrub_per_width"] * L), max(0.0, L - 1))
            # smooth: frequent small seeks, like dragging the timeline
            if (abs(self.target - self.sent) >= 0.25 and now - self.last_sent > 0.07) or final:
                self.desk.seek(self.player, self.target)
                delta = self.target - self.player["position"]
                sign = "+" if delta >= 0 else "−"
                self.desk.show_text("media-seek-forward" if delta >= 0 else "media-seek-backward",
                                    f"{fmt(self.target)} / {fmt(L)}   ({sign}{fmt(abs(delta))})")
                self.sent = self.target
                self.last_sent = now

    def end(self, dx_mm, dy_mm):
        self.update(dx_mm, dy_mm, final=True)
        log("gesture end", self.kind)


# ---------------------------------------------------------------------------- touchpad filter
def is_virtual(path):
    try:
        return "/virtual/" in os.path.realpath(f"/sys/class/input/{os.path.basename(path)}/device")
    except OSError:
        return True


def udev_is_touchpad(path):
    """Ask udev whether an event node is a touchpad (works without access to the device)."""
    try:
        out = subprocess.run(["udevadm", "info", "-q", "property", "-n", path],
                             capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.TimeoutExpired):
        return False
    return "ID_INPUT_TOUCHPAD=1" in out.splitlines()


def find_touchpad():
    """Open the real touchpad. Raises PermissionError when there is one but we can't read it."""
    import glob
    blocked = False
    for path in sorted(glob.glob("/dev/input/event*")):
        if is_virtual(path) or not udev_is_touchpad(path):
            continue
        if not os.access(path, os.R_OK | os.W_OK):
            blocked = True
            continue
        try:
            dev = evdev.InputDevice(path)
        except PermissionError:
            blocked = True
            continue
        except OSError:
            continue
        caps = dev.capabilities()
        if E.ABS_MT_POSITION_X in [a for a, _ in caps.get(E.EV_ABS, [])] and E.BTN_TOOL_FINGER in caps.get(E.EV_KEY, []):
            return dev
        dev.close()
    if blocked:
        raise PermissionError("touchpad not readable")
    return None


class Filter:
    def __init__(self, dev, cfg, desk):
        self.dev, self.cfg, self.desk = dev, cfg, desk
        ax, ay = dev.absinfo(E.ABS_X), dev.absinfo(E.ABS_Y)
        rx, ry = ax.resolution or 0, ay.resolution or 0
        self.ax, self.ay = ax, ay
        # millimetres per unit; without a resolution assume a 100 x 65 mm pad
        self.mmx = 1 / rx if rx else 100 / max(1, ax.max - ax.min)
        self.mmy = 1 / ry if ry else 65 / max(1, ay.max - ay.min)
        self.pad = {"width_mm": (ax.max - ax.min) * self.mmx, "height_mm": (ay.max - ay.min) * self.mmy}
        log("pad", dev.name, self.pad)
        self.ui = evdev.UInput.from_device(dev, name=dev.name, vendor=dev.info.vendor, product=dev.info.product,
                                           version=dev.info.version, bustype=dev.info.bustype,
                                           input_props=dev.input_props())
        self.x = self.y = 0
        self.touching = False
        self.fingers = 0
        self.clicked = False
        self.mode = "pass"        # pass | pending | gesture | three
        self.buffer = []
        self.zones = set()
        self.start = (0, 0)
        self.t0 = 0.0
        self.gesture = None
        self.enabled = read_enabled()
        self.touch_t0 = 0.0         # when the current touch began (first finger)
        self.three_start = (0, 0)
        self.release_at = None      # pending synthetic release after a swallowed 3-finger tap
        # what libinput has seen, so a swallowed touch can be released cleanly
        self.fwd_slot = 0
        self.fwd_ids = {}           # slot -> tracking id
        self.fwd_keys = {}          # BTN_TOUCH / BTN_TOOL_* -> 0/1

    def zones_at(self, x, y):
        left_mm = (x - self.ax.min) * self.mmx
        right_mm = (self.ax.max - x) * self.mmx
        bottom_mm = (self.ay.max - y) * self.mmy
        z = set()
        if left_mm <= self.cfg["side_mm"] and self.cfg["left"]:
            z.add("left")
        if right_mm <= self.cfg["side_mm"] and self.cfg["right"]:
            z.add("right")
        if bottom_mm <= self.cfg["bottom_mm"] and self.cfg["bottom"]:
            z.add("bottom")
        return z

    def forward(self, frame):
        for ev in frame:
            if ev.type == E.EV_ABS and ev.code == E.ABS_MT_SLOT:
                self.fwd_slot = ev.value
            elif ev.type == E.EV_ABS and ev.code == E.ABS_MT_TRACKING_ID:
                if ev.value < 0:
                    self.fwd_ids.pop(self.fwd_slot, None)
                else:
                    self.fwd_ids[self.fwd_slot] = ev.value
            elif ev.type == E.EV_KEY and (ev.code == E.BTN_TOUCH or ev.code in FINGER_TOOLS):
                self.fwd_keys[ev.code] = ev.value
            self.ui.write_event(ev)
        self.ui.syn()

    def release_all(self):
        """Lift every finger libinput still thinks is down (after swallowing the rest of a touch)."""
        self.release_at = None
        for slot in list(self.fwd_ids):
            self.ui.write(E.EV_ABS, E.ABS_MT_SLOT, slot)
            self.ui.write(E.EV_ABS, E.ABS_MT_TRACKING_ID, -1)
        self.fwd_ids.clear()
        for code, val in list(self.fwd_keys.items()):
            if val:
                self.ui.write(E.EV_KEY, code, 0)
                self.fwd_keys[code] = 0
        self.ui.syn()

    def toggle(self):
        self.enabled = not self.enabled
        write_enabled(self.enabled)
        self.desk.show_text("input-touchpad" if self.enabled else "touchpad-disabled",
                            "Trackpad edges on" if self.enabled else "Trackpad edges off")
        log("enabled:", self.enabled)

    def replay(self):
        for f in self.buffer:
            self.forward(f)
        self.buffer = []
        self.mode = "pass"

    def moved_mm(self):
        return (self.x - self.start[0]) * self.mmx, (self.y - self.start[1]) * self.mmy

    def frame(self, frame):
        if self.release_at is not None:
            self.release_all()          # a new touch arrived before the delayed release: send it now
        was_touching = self.touching
        prev_fingers = self.fingers
        for ev in frame:
            if ev.type == E.EV_ABS:
                if ev.code == E.ABS_X:
                    self.x = ev.value
                elif ev.code == E.ABS_Y:
                    self.y = ev.value
            elif ev.type == E.EV_KEY:
                if ev.code == E.BTN_TOUCH:
                    self.touching = ev.value != 0
                elif ev.code in FINGER_TOOLS:
                    if ev.value:
                        self.fingers = FINGER_TOOLS[ev.code]
                    elif self.fingers == FINGER_TOOLS[ev.code]:
                        self.fingers = 0
                elif ev.code == E.BTN_LEFT:
                    self.clicked = ev.value != 0

        if self.touching and not was_touching:
            self.touch_t0 = time.monotonic()

        if self.mode == "three":
            self.buffer.append(frame)
            moved = math.hypot((self.x - self.three_start[0]) * self.mmx, (self.y - self.three_start[1]) * self.mmy)
            quick = time.monotonic() - self.touch_t0 < 0.35
            if not self.touching and quick and moved < 3:
                # a three-finger tap: toggle, and hide it from libinput (no middle-click paste).
                # libinput saw the first finger(s) go down; release them once its tap timeout
                # (180 ms) has passed, so they don't turn into a click either.
                self.buffer, self.mode = [], "pass"
                self.toggle()
                self.release_at = max(time.monotonic(), self.touch_t0 + 0.26)
                return
            if moved >= 3 or self.fingers > 3 or self.clicked or not quick or not self.touching:
                self.replay()           # a 3-finger swipe or a long press: give it to libinput
            return

        if self.mode == "pass":
            if self.touching and self.fingers == 3 and prev_fingers < 3 and not self.clicked:
                self.mode, self.buffer, self.three_start = "three", [frame], (self.x, self.y)
                return
            if self.enabled and self.touching and not was_touching and self.fingers <= 1 and not self.clicked:
                self.zones = self.zones_at(self.x, self.y)
                if self.zones:
                    self.mode, self.buffer, self.start = "pending", [frame], (self.x, self.y)
                    self.t0 = time.monotonic()
                    return
            self.forward(frame)
            return

        if self.mode == "pending":
            self.buffer.append(frame)
            if not self.touching and time.monotonic() - self.t0 > 0.25:
                self.buffer, self.mode = [], "pass"   # finger rested on the edge and lifted: not a tap
                return
            if self.clicked or self.fingers > 1 or not self.touching:
                self.replay()           # a click, a second finger or a quick tap: normal touchpad use
                return
            dx, dy = self.moved_mm()
            if math.hypot(dx, dy) < self.cfg["decide_mm"]:
                return
            vertical = abs(dy) > abs(dx) * 1.2
            horizontal = abs(dx) > abs(dy) * 1.2
            kind = None
            if vertical and ("left" in self.zones or "right" in self.zones):
                kind = self.cfg["left"] if "left" in self.zones else self.cfg["right"]
            elif horizontal and "bottom" in self.zones:
                kind = self.cfg["bottom"]
            if not kind:
                self.replay()           # moving away from the edge: it's a normal move
                return
            self.buffer = []
            self.mode = "gesture"
            self.gesture = Gesture(kind, self.desk, self.cfg, self.pad)
            self.gesture.update(dx, dy)
            return

        if self.mode == "gesture":
            dx, dy = self.moved_mm()
            if not self.touching:
                self.gesture.end(dx, dy)
                self.gesture = None
                self.mode = "pass"      # the touch never reached libinput: nothing to undo
                return
            self.gesture.update(dx, dy)

    def run(self):
        self.dev.grab()
        frame = []
        try:
            while True:
                timeout = None if self.release_at is None else max(0.0, self.release_at - time.monotonic())
                ready, _, _ = select.select([self.dev.fd], [], [], timeout)
                if self.release_at is not None and time.monotonic() >= self.release_at:
                    self.release_all()
                if not ready:
                    continue
                for ev in self.dev.read():
                    if ev.type == E.EV_SYN and ev.code == E.SYN_REPORT:
                        self.frame(frame)
                        frame = []
                    elif ev.type == E.EV_SYN and ev.code == E.SYN_DROPPED:
                        frame = []
                    else:
                        frame.append(ev)
        finally:
            try:
                self.dev.ungrab()
            except OSError:
                pass
            self.ui.close()


# ---------------------------------------------------------------------------- setup + main
def ask_for_setup():
    """No access to the touchpad yet: offer the one-time setup in a notification."""
    setup = os.path.join(HERE, "setup-system.sh")
    if not shutil.which("notify-send"):
        print(f"No access to the touchpad. Run once: pkexec bash {setup}", file=sys.stderr)
        return False
    res = subprocess.run(["notify-send", "-a", "Trackpad Edges", "-i", "input-touchpad", "-u", "critical",
                          "--action=setup=Finish setup", "--wait",
                          "Trackpad Edges needs a one-time setup",
                          "It needs permission to read the touchpad. Click Finish setup (asks for your password once)."],
                         capture_output=True, text=True)
    if res.returncode != 0 and not res.stdout.strip():
        return None                 # no notification service yet (early in login): ask again later
    if res.stdout.strip() != "setup":
        return False
    return subprocess.run(["pkexec", "bash", setup]).returncode == 0


def main():
    cfg = load_config()
    asked = False
    while True:
        try:
            dev = find_touchpad()
        except PermissionError:
            if not asked:
                result = ask_for_setup()
                asked = result is not None
                if result:
                    time.sleep(1)
                    continue
            print("No permission to read the touchpad; waiting for setup (pkexec bash setup-system.sh).", file=sys.stderr)
            time.sleep(30)
            continue
        if not dev:
            log("no touchpad found; retrying")
            time.sleep(5)
            continue
        try:
            Filter(dev, cfg, Desktop()).run()
        except OSError as ex:      # touchpad removed, resume from suspend, ...
            log("device error:", ex)
            time.sleep(1)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
