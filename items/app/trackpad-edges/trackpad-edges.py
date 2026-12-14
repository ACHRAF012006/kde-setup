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
import errno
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
    "absolute": True,              # volume/brightness follow where the finger is: bottom = 0%, top = 100%
    "end_zone": 0.12,              # the bottom and top 12% of the edge snap to 0% and 100%
    "flick_speed": 1.2,            # lifting off while moving faster than this (pad heights/s) towards an end...
    "flick_reach": 0.30,           # ...and within 30% of it finishes the move to 0% / 100%
    "volume_per_height": 1.0,      # (absolute off) sliding the full pad height changes volume by 100%
    "brightness_per_height": 1.0,  # (absolute off) ... and brightness by 100%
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
        self._popup_proc = None
        self._popup_pending = None
        self.notch = False

    # ---- pop-ups: the Notch's notch when it runs (it hides Plasma's), else Plasma's
    def check_notch(self):
        """Called at the start of each gesture: is the dashboard there to show our pop-ups?"""
        self.notch = False
        if shutil.which("qs"):
            try:
                out = subprocess.run(["qs", "-c", "achref-dashboard", "ipc", "show"],
                                     capture_output=True, text=True, timeout=1).stdout
                self.notch = "function popup(" in out
            except Exception:
                pass

    def popup(self, kind, title, detail="", value=-1.0, value_text="", final=False):
        """One notch pop-up; while the last one is still being sent, keep only the newest."""
        args = ["qs", "-c", "achref-dashboard", "ipc", "call", "dashboard", "popup",
                kind, title, detail, f"{value:.3f}", value_text]
        if self._popup_proc and self._popup_proc.poll() is None:
            if not final:
                self._popup_pending = args
                return
            try:
                self._popup_proc.wait(timeout=0.5)
            except subprocess.TimeoutExpired:
                pass
        self._popup_pending = None
        self._popup_proc = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def flush_popup(self):
        """Send the newest pop-up that had to wait (called on every touchpad frame)."""
        if self._popup_pending and not (self._popup_proc and self._popup_proc.poll() is None):
            args, self._popup_pending = self._popup_pending, None
            self._popup_proc = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def _osd(self, method, *args):
        try:
            osd = self.bus.get_object("org.kde.plasmashell", "/org/kde/osdService", introspect=False)
            getattr(osd, method)(*args, dbus_interface="org.kde.osdService", ignore_reply=True)
        except Exception as ex:
            log("osd:", ex)

    def _run(self, cmd, wait=False):
        # one helper process at a time; skip an update rather than pile them up (the last one waits)
        if self._proc and self._proc.poll() is None:
            if not wait:
                return False
            try:
                self._proc.wait(timeout=1)
            except subprocess.TimeoutExpired:
                pass
        self._proc = subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True

    # ---- volume (PipeWire via wpctl, Plasma's volume popup)
    def get_volume(self):
        out = subprocess.run(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], capture_output=True, text=True).stdout
        try:
            return float(out.split()[1]), "[MUTED]" in out
        except (IndexError, ValueError):
            return 0.5, False

    def set_volume(self, v, unmute, mute=False, final=False):
        cmd = ["sh", "-c", ("wpctl set-mute @DEFAULT_AUDIO_SINK@ 1; " if mute else
                            "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; " if unmute else "") +
               f"wpctl set-volume @DEFAULT_AUDIO_SINK@ {v:.3f}"]
        if self._run(cmd, wait=final):
            if not self.notch:   # the notch sees the volume change by itself
                self._osd("volumeChanged", self.dbus.Int32(round(v * 100)), self.dbus.Int32(100))
            return True
        return False

    # ---- brightness (PowerDevil; it shows its own popup, or the notch shows ours)
    def _display(self):
        """(proxy, max) for the laptop's own screen, or the first display PowerDevil controls."""
        props = "org.freedesktop.DBus.Properties"
        iface = "org.kde.ScreenBrightness.Display"
        sb = self.bus.get_object("org.kde.ScreenBrightness", "/org/kde/ScreenBrightness", introspect=False)
        names = sb.Get("org.kde.ScreenBrightness", "DisplaysDBusNames", dbus_interface=props)
        best = None
        for n in names:
            d = self.bus.get_object("org.kde.ScreenBrightness", "/org/kde/ScreenBrightness/" + str(n), introspect=False)
            if best is None or bool(d.Get(iface, "IsInternal", dbus_interface=props)):
                best = d
                if bool(d.Get(iface, "IsInternal", dbus_interface=props)):
                    break
        if best is None:
            return None, 0
        return best, int(best.Get(iface, "MaxBrightness", dbus_interface=props))

    def get_brightness(self):
        """The screen's brightness, 0..1 (None if unknown)."""
        try:
            d, m = self._display()
            if not d or not m:
                return None
            b = d.Get("org.kde.ScreenBrightness.Display", "Brightness", dbus_interface="org.freedesktop.DBus.Properties")
            return float(b) / m
        except Exception as ex:
            log("brightness read:", ex)
            return None

    def set_brightness(self, frac):
        """Set the screen to frac (0..1). 0% keeps the lowest step on, so the screen never goes black."""
        try:
            if not hasattr(self, "_disp"):
                self._disp = self._display()
            d, m = self._disp
            if not d or not m:
                return
            value = max(1, round(frac * m))
            d.SetBrightness(self.dbus.Int32(value), self.dbus.UInt32(1 if self.notch else 0),
                            dbus_interface="org.kde.ScreenBrightness.Display", ignore_reply=True)
        except Exception as ex:
            log("brightness:", ex)
            self.__dict__.pop("_disp", None)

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

    def show_seek(self, target, length, delta, final=False):
        sign = "+" if delta >= 0 else "−"
        if self.notch:
            self.popup("seek-forward" if delta >= 0 else "seek-backward", f"{fmt(target)} / {fmt(length)}", "",
                       target / length if length > 0 else -1.0, f"{sign}{fmt(abs(delta))}", final)
        else:
            self.show_text("media-seek-forward" if delta >= 0 else "media-seek-backward",
                           f"{fmt(target)} / {fmt(length)}   ({sign}{fmt(abs(delta))})")

    def show_nothing_to_scrub(self):
        if self.notch:
            self.popup("stopped", "Nothing to scrub", "No video or song that can seek", final=True)
        else:
            self.show_text("media-playback-stopped", "Nothing to scrub")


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
        self.track = []             # recent (time, finger height 0..1) for flick detection
        desk.check_notch()
        if kind == "volume":
            self.v0, self.muted = desk.get_volume()
            self.sent = self.v0
        elif kind == "brightness":
            self.applied = 0.0
            self.b0 = desk.get_brightness() if (desk.notch or cfg["absolute"]) else None
            self.sent = self.b0 if self.b0 is not None else -1
        elif kind == "media":
            self.player = desk.find_player()
            self.target = self.player["position"] if self.player else 0
            self.sent = self.target
            if not self.player:
                desk.show_nothing_to_scrub()
        log("gesture start", kind)

    def level_at(self, height):
        """Finger height on the pad (0 bottom .. 1 top) -> level, with snapping end zones."""
        z = min(0.45, max(0.0, self.cfg["end_zone"]))
        return min(1.0, max(0.0, (height - z) / (1 - 2 * z)))

    def flick(self, level):
        """On lift-off: a quick flick towards an end (and close to it) means 'all the way'."""
        if len(self.track) < 2:
            return level
        t1, h1 = self.track[-1]
        old = [p for p in self.track if t1 - p[0] <= 0.08]
        t0, h0 = old[0]
        if t1 - t0 < 0.02:
            return level
        speed = (h1 - h0) / (t1 - t0)              # pad heights per second, up = positive
        reach = self.cfg["flick_reach"]
        if speed > self.cfg["flick_speed"] and level >= 1 - reach:
            return 1.0
        if speed < -self.cfg["flick_speed"] and level <= reach:
            return 0.0
        return level

    def update(self, dx_mm, dy_mm, final=False, height=None):
        now = time.monotonic()
        up = -dy_mm / self.pad["height_mm"]          # fraction of pad height, up = positive
        right = dx_mm / self.pad["width_mm"]         # fraction of pad width, right = positive
        if self.cfg["absolute"] and height is not None and self.kind in ("volume", "brightness"):
            if not final:
                self.track = [p for p in self.track if now - p[0] < 0.25] + [(now, height)]
            level = self.level_at(height)
            if final:
                level = self.flick(level)
            level = round(level, 2)
            if self.kind == "volume":
                if level != self.sent and (now - self.last_sent > 0.03 or final):
                    if self.desk.set_volume(level, self.muted or self.sent == 0, mute=level == 0, final=final):
                        self.sent = level
                        self.last_sent = now
            elif level != self.sent and (now - self.last_sent > 0.03 or final):
                self.desk.set_brightness(level)
                if self.desk.notch:
                    self.desk.popup("brightness", "Brightness", "", level, "", final)
                self.sent = level
                self.last_sent = now
            return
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
                if self.desk.notch and self.b0 is not None:
                    b = min(1.0, max(0.0, self.b0 + want))
                    self.desk.popup("brightness", "Brightness", "", b, "", final)
        elif self.kind == "media" and self.player:
            L = self.player["length"]
            self.target = min(max(0.0, self.player["position"] + right * self.cfg["scrub_per_width"] * L), max(0.0, L - 1))
            # smooth: frequent small seeks, like dragging the timeline
            if (abs(self.target - self.sent) >= 0.25 and now - self.last_sent > 0.07) or final:
                self.desk.seek(self.player, self.target)
                self.desk.show_seek(self.target, L, self.target - self.player["position"], final)
                self.sent = self.target
                self.last_sent = now

    def end(self, dx_mm, dy_mm, height=None):
        self.update(dx_mm, dy_mm, final=True, height=height)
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
        axes = dict(caps.get(E.EV_ABS, []))
        # Edge gestures use the pointer's absolute coordinates and contact state.
        # A single-touch pad can report both without any multitouch slots.
        if (E.BTN_TOUCH in caps.get(E.EV_KEY, [])
                and all(code in axes and axes[code].max > axes[code].min
                        for code in (E.ABS_X, E.ABS_Y))):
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
        self.x, self.y = ax.value, ay.value
        slot = dev.absinfo(E.ABS_MT_SLOT)
        self.slot = slot.value if slot else None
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
        self.fwd_slot = None
        self.fwd_ids = {}           # slot -> tracking id
        self.fwd_keys = {}          # BTN_TOUCH / BTN_TOOL_* -> 0/1
        self.slot_axes = {}         # Physical axis values, including frames consumed by gestures.

    def height(self):
        """Finger height on the pad: 0 at the bottom edge, 1 at the top."""
        span = max(1, self.ay.max - self.ay.min)
        return min(1.0, max(0.0, 1 - (self.y - self.ay.min) / span))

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

    def select_virtual_slot(self, slot):
        if slot is not None and self.fwd_slot != slot:
            self.ui.write(E.EV_ABS, E.ABS_MT_SLOT, slot)
            self.fwd_slot = slot

    def complete_contacts(self, frame, initial_slot):
        """Carry unchanged physical axes over when the virtual device sees a new contact."""
        if initial_slot is None:
            return frame
        slot = initial_slot
        starts = []
        updated = {}
        for index, event in enumerate(frame):
            if event.type != E.EV_ABS:
                continue
            if event.code == E.ABS_MT_SLOT:
                slot = event.value
            elif event.code == E.ABS_MT_TRACKING_ID:
                if event.value >= 0:
                    starts.append((index, slot, dict(self.slot_axes.get(slot, {}))))
            elif E.ABS_MT_TOUCH_MAJOR <= event.code <= E.ABS_MT_TOOL_Y:
                self.slot_axes.setdefault(slot, {})[event.code] = event.value
                updated.setdefault(slot, set()).add(event.code)
        if not starts:
            return frame
        complete = list(frame)
        for index, slot, before in reversed(starts):
            # Drivers can omit an axis whose value is unchanged in the reused slot.
            # Forward those cached axes after the tracking ID, in the same frame.
            complete[index + 1:index + 1] = [
                evdev.InputEvent(0, 0, E.EV_ABS, code, value)
                for code, value in before.items() if code not in updated.get(slot, ())
            ]
        return complete

    def forward(self, frame, initial_slot):
        # A physical driver can omit ABS_MT_SLOT when it reuses its current slot.
        # Synthetic releases and discarded gestures can leave the virtual slot elsewhere.
        self.select_virtual_slot(initial_slot)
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
            self.select_virtual_slot(slot)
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
        self.desk.check_notch()
        if self.desk.notch:
            self.desk.popup("touchpad" if self.enabled else "stopped",
                            "Trackpad edges on" if self.enabled else "Trackpad edges off",
                            "Three-finger tap to turn them " + ("off" if self.enabled else "on"), final=True)
        else:
            self.desk.show_text("input-touchpad" if self.enabled else "touchpad-disabled",
                                "Trackpad edges on" if self.enabled else "Trackpad edges off")
        log("enabled:", self.enabled)

    def replay(self):
        for frame, initial_slot in self.buffer:
            self.forward(frame, initial_slot)
        self.buffer = []
        self.mode = "pass"

    def moved_mm(self):
        return (self.x - self.start[0]) * self.mmx, (self.y - self.start[1]) * self.mmy

    def frame(self, frame):
        self.desk.flush_popup()
        if self.release_at is not None:
            if not any((ev.type == E.EV_KEY and ev.code in (E.BTN_TOUCH, E.BTN_LEFT, E.BTN_RIGHT) and ev.value)
                       or (ev.type == E.EV_ABS and ev.code == E.ABS_MT_TRACKING_ID and ev.value >= 0)
                       for ev in frame):
                return
            self.release_all()          # clear the old tap before forwarding a new contact
        was_touching = self.touching
        prev_fingers = self.fingers
        initial_slot = self.slot
        frame = self.complete_contacts(frame, initial_slot)
        buffered_frame = (frame, initial_slot)
        for ev in frame:
            if ev.type == E.EV_ABS:
                if ev.code == E.ABS_X:
                    self.x = ev.value
                elif ev.code == E.ABS_Y:
                    self.y = ev.value
                elif ev.code == E.ABS_MT_SLOT:
                    self.slot = ev.value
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
            self.buffer.append(buffered_frame)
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
                self.mode, self.buffer, self.three_start = "three", [buffered_frame], (self.x, self.y)
                return
            if self.enabled and self.touching and not was_touching and self.fingers <= 1 and not self.clicked:
                self.zones = self.zones_at(self.x, self.y)
                if self.zones:
                    self.mode, self.buffer, self.start = "pending", [buffered_frame], (self.x, self.y)
                    self.t0 = time.monotonic()
                    return
            self.forward(frame, initial_slot)
            return

        if self.mode == "pending":
            self.buffer.append(buffered_frame)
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
            self.gesture.update(dx, dy, height=self.height())
            return

        if self.mode == "gesture":
            dx, dy = self.moved_mm()
            if not self.touching:
                self.gesture.end(dx, dy, height=None if not self.gesture.track else self.gesture.track[-1][1])
                self.gesture = None
                self.mode = "pass"      # the touch never reached libinput: nothing to undo
                return
            self.gesture.update(dx, dy, height=self.height())

    def run(self):
        self.dev.grab()
        frame = []
        try:
            while True:
                if self.release_at is not None:
                    timeout = max(0.0, self.release_at - time.monotonic())
                elif self.fwd_ids or any(self.fwd_keys.values()):
                    timeout = 0.30
                else:
                    timeout = None
                ready, _, _ = select.select([self.dev.fd], [], [], timeout)
                if self.release_at is not None and time.monotonic() >= self.release_at:
                    self.release_all()
                if not ready:
                    if (self.fwd_ids or any(self.fwd_keys.values())) and not any(
                            key == E.BTN_TOUCH or key in FINGER_TOOLS for key in self.dev.active_keys()):
                        self.release_all()
                    continue
                for ev in self.dev.read():
                    if ev.type == E.EV_SYN and ev.code == E.SYN_REPORT:
                        self.frame(frame)
                        frame = []
                    elif ev.type == E.EV_SYN and ev.code == E.SYN_DROPPED:
                        raise OSError(errno.EOVERFLOW, "Touchpad events were dropped")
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
            if dev and not os.access("/dev/uinput", os.W_OK):
                dev.close()
                raise PermissionError("virtual touchpad cannot be created")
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
        finally:
            dev.close()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
