"""Manage the Plasma wallpaper plugin without changing desktop selections."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

source = Path("wallpaper")
plugin = json.loads((source / "metadata.json").read_text())["KPlugin"]["Id"]
base = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share") / "plasma/wallpapers"
target = base / plugin
marker = ".setup-store-files.json"


def inventory(folder):
    files = {}
    for path in folder.rglob("*"):
        if path.is_symlink() or not (path.is_file() or path.is_dir()):
            sys.exit(f"Refusing to replace {path}")
        if path != folder / marker:
            files[str(path.relative_to(folder))] = hashlib.sha256(path.read_bytes()).hexdigest() if path.is_file() else None
    return files


def check_inactive():
    config = Path(os.getenv("XDG_CONFIG_HOME") or Path.home() / ".config") / "plasma-org.kde.plasma.desktop-appletsrc"
    active = config.exists() and f"wallpaperplugin={plugin}" in config.read_text().splitlines()
    if os.getenv("DBUS_SESSION_BUS_ADDRESS") and shutil.which("qdbus6"):
        result = subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                                 "org.kde.PlasmaShell.evaluateScript",
                                 "print(desktops().map(d => d.wallpaperPlugin).join(','))"],
                                capture_output=True, text=True, timeout=5)
        active |= plugin in result.stdout.strip().split(",")
    if active:
        sys.exit("Choose a different wallpaper on each screen and activity before removing Sunbeam Live.")


def main(action):
    if target.is_symlink():
        sys.exit(f"Refusing to modify a linked package at {target}")
    expected = inventory(source)
    if target.exists():
        existing = inventory(target)
        record = target / marker
        if not record.exists():
            if action == "install" and existing != expected:
                sys.exit("An independent Sunbeam Live installation already exists. It was left untouched.")
            print("Keeping your independent installation of Sunbeam Live.")
            return
        if existing != json.loads(record.read_text()):
            sys.exit("Sunbeam Live contains local changes. Back them up and restore the original package first.")
        if action == "remove":
            check_inactive()
            shutil.rmtree(target)
            return
        if existing == expected:
            return
    if action == "remove":
        return
    base.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=base) as temp:
        staged = Path(temp) / "new"
        old = Path(temp) / "previous"
        shutil.copytree(source, staged)
        (staged / marker).write_text(json.dumps(expected))
        if target.exists():
            target.rename(old)
        try:
            staged.rename(target)
        except OSError:
            if old.exists():
                old.rename(target)
            raise


if __name__ == "__main__":
    main(sys.argv[1])
