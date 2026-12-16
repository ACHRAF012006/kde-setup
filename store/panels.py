"""The opt-in panel operation. Never run from a visual component or a bulk update."""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import time
from contextlib import contextmanager
from pathlib import Path

from .marketplace import StoreError
from .managed import safe_path
from .transaction import atomic_write

FILES = ("plasma-org.kde.plasma.desktop-appletsrc", "plasmashellrc")
SERVICE = "plasma-plasmashell.service"


def shell(action):
    subprocess.run(["systemctl", "--user", action, SERVICE], check=True, timeout=55)


def evaluate(script):
    result = subprocess.run(
        ["qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.evaluateScript", script],
        capture_output=True, text=True, timeout=25)
    if result.returncode:
        raise StoreError("Plasma could not apply this change. " + (result.stderr or result.stdout).strip())
    return result.stdout.strip()


def wait_ready():
    for _ in range(80):
        try:
            if int(evaluate("print(screenCount);")) > 0:
                return
        except (ValueError, StoreError):
            pass
        time.sleep(0.25)
    raise StoreError("Plasma did not finish starting. Restoring panels.")


def wait_for_panels(result=None):
    """Let Plasma finish creating each view before attempting a stop or commit."""
    ids = sorted(result["created"]) if result else []
    placements = sorted(result.get("placements", [])) if result else []
    previous = None
    stable = 0
    for _ in range(60):
        time.sleep(0.25)
        views = json.loads(evaluate(
            "print(JSON.stringify(panels().map(p => [p.id, p.screen, p.location])));"))
        views.sort()
        if views != previous:
            stable = 0
            previous = views
        if result is None or ([p[0] for p in views] == ids and (not placements or views == placements)):
            # evaluateScript returns while plasmashell is still loading applets.
            # Stopping mid-startup can hang on a second screen's system tray.
            stable += 1
            if stable >= 8:
                return
    raise StoreError("Plasma did not retain the new panels on each display. Restoring the previous layout.")


@contextmanager
def panel_environment(components):
    """Make newly installed widgets visible on the *next shell launch* without a session-wide change."""
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    dropin = runtime / "systemd/user" / (SERVICE + ".d") / "90-setup-store-layout.conf"
    if dropin.exists() or dropin.is_symlink():
        raise StoreError(f"Unexpected existing service override: {dropin}")
    settings = ["[Service]"]
    for key, subdir in (("QT_PLUGIN_PATH", "dock/plugins"), ("QML_IMPORT_PATH", "shape/qml")):
        path = str(components.data / "native" / subdir)
        paths = os.environ.get(key, "").split(":")
        value = ":".join(dict.fromkeys(p for p in paths + [path] if p))
        if any(c in value for c in '\n\r"\\'):
            raise StoreError("Cannot safely pass the current plugin path to Plasma.")
        settings.append(f'Environment="{key}={value.replace("%", "%%")}"')
    components.journal.write(dropin, ("\n".join(settings) + "\n").encode())
    try:
        subprocess.run(["systemctl", "--user", "daemon-reload"], check=True, timeout=20)
        yield
    except Exception:
        # A failed script can have created panels before returning an error.
        # Give those views the same chance to settle before rollback stops Plasma.
        try:
            wait_for_panels()
        except (OSError, ValueError, StoreError, subprocess.SubprocessError):
            pass  # Restore from disk even if the shell has died.
        raise
    finally:
        dropin.unlink(missing_ok=True)
        subprocess.run(["systemctl", "--user", "daemon-reload"], check=True, timeout=20)


def snapshot(components):
    journal = components.journal
    shell("is-active")
    journal.layout = True
    journal._save()
    shell("stop")
    saved = {}
    for name in FILES:
        path = safe_path(components.config, name)
        journal.monitor(path)
        backup = journal.backup(path)
        if name == FILES[0] and (not backup or not path.stat().st_size):
            raise StoreError("Plasma did not save the panel configuration. Layout cancelled.")
        saved[name] = {"path": backup, "hash": checksum(path) if backup else ""}
    atomic_write(journal.backups / "panels.json", json.dumps(saved, indent=2).encode())
    components.log(f"Plasma layout saved in {journal.backups}")
    return saved


def checksum(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def verify(saved):
    if not isinstance(saved, dict) or set(saved) != set(FILES):
        raise StoreError("Incomplete layout backup.")
    for name in FILES:
        entry = saved[name]
        if not isinstance(entry, dict) or "path" not in entry or "hash" not in entry:
            raise StoreError(f"Incomplete layout backup for {name}")
        if entry["path"] is None and name == FILES[1] and not entry["hash"]:
            continue
        if not isinstance(entry["path"], str):
            raise StoreError(f"Missing layout backup for {name}")
        path = Path(entry["path"])
        if not path.is_file() or path.is_symlink() or checksum(path) != entry["hash"]:
            raise StoreError(f"Missing or changed layout backup: {path}")


def apply_layout(components, script, original):
    if original:
        verify(original)
    saved = snapshot(components)
    verify(saved)
    with panel_environment(components):
        shell("start")
        wait_ready()
        result = json.loads(evaluate(script.read_text()))
        if not result["count"] or len(set(result["created"])) != 2 * result["count"]:
            raise StoreError("Plasma did not create both panels. Restoring panels.")
        wait_for_panels(result)
        shell("stop")
        path = safe_path(components.config, "plasmashellrc")
        for panel in result["created"]:
            subprocess.run(["kwriteconfig6", "--file", str(path), "--group", "PlasmaViews",
                            "--group", f"Panel {int(panel)}", "--key", "panelOpacity", "2"], check=True)
        shell("start")
        wait_ready()
        wait_for_panels(result)
    return original or saved


def restore_layout(components, original):
    from . import wallpaper
    verify(original)
    # Plasma stores the wallpaper in the same file as panels. A wallpaper
    # installed or removed since this snapshot has its own independent lifecycle.
    current = wallpaper.read()
    snapshot(components)
    for name, entry in original.items():
        dest = safe_path(components.config, name)
        components.journal.put(dest, Path(entry["path"]) if entry["path"] else None)
        if entry["path"] and checksum(dest) != entry["hash"]:
            raise StoreError(f"Could not verify restoration of {name}")
    shell("start")
    wait_ready()
    active = wallpaper.read()
    restore = {key: state for key, state in current.items() if key in active and state != active[key]}
    if restore:
        wallpaper.write(restore)
    components.log("Restored the saved Plasma panels and desktop widgets.")
