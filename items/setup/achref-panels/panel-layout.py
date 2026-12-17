#!/usr/bin/env python3
"""Apply the panel preset through the running Plasma shell, and keep a rollback record."""

import argparse
import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ITEM = Path(__file__).resolve().parent
CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
BACKUPS = STATE / "setup-store" / "panel-layout"
CONFIG_NAMES = ("plasma-org.kde.plasma.desktop-appletsrc", "plasmashellrc")


def command(*args):
    return subprocess.run(args, capture_output=True, text=True, check=True, timeout=20).stdout


def evaluate(request):
    source = "const request = " + json.dumps(request) + ";\n" + (ITEM / "layout.js").read_text()
    output = command("qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                     "org.kde.PlasmaShell.evaluateScript", source)
    return json.loads(output)


def target_outputs(preset):
    outputs = json.loads(command("kscreen-doctor", "-j"))["outputs"]
    outputs = [output for output in outputs if output["connected"] and output["enabled"]]
    if not outputs:
        raise ValueError("No enabled display was found. Run this from your Plasma session.")
    outputs.sort(key=lambda output: output.get("priority") or 1000)
    if preset["value"] == "external":
        outputs = [output for output in outputs if not re.match(r"^(eDP|LVDS|DSI)(-|\d)", output["name"], re.I)]
        if not outputs:
            raise ValueError("Enable an external display in Display Configuration before applying this preset.")
    if preset["value"] != "adaptive":
        outputs = outputs[:1]
    screens = preset["screens"]
    return [dict(screens[min(index, len(screens) - 1)], connector=output["name"])
            for index, output in enumerate(outputs)]


def apply(choices):
    manifest = json.loads((ITEM / "store.json").read_text())
    default = manifest["customize"][0]["default"]
    settings = json.loads(Path(choices).read_text()) if choices and Path(choices).is_file() else {}
    value = settings.get("layout", default)
    preset = next((preview for preview in manifest["layoutPreviews"] if preview["value"] == value), None)
    if not preset:
        raise ValueError(f"Unknown panel preset: {value}")
    outputs = target_outputs(preset)
    if type(settings.get("minimalTopBar", False)) is not bool:
        raise ValueError("Slim top bar must be on or off.")
    if settings.get("minimalTopBar"):
        for output in outputs:
            output.update(edge="top", height=30, floating=False)
    backup = Path(tempfile.mkdtemp(prefix="before-", dir=BACKUPS))
    for name in CONFIG_NAMES:
        source = CONFIG / name
        if source.is_file():
            shutil.copy2(source, backup / name)
    # Keep a full Plasma layout export for manual recovery alongside the file snapshots.
    (backup / "plasma-layout.js").write_text(
        command("qdbus6", "org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell.dumpCurrentLayoutJS")
    )
    print(f"Plasma layout backup: {backup}", flush=True)

    changes = evaluate({"operation": "apply", "outputs": outputs})
    if changes:
        record = backup / "changes.json"
        record.write_text(json.dumps(changes, indent=2) + "\n")
        # Keep the history so another explicit restore can undo an earlier preset.
        print(f"Applied {preset['label']} to {len(changes)} panel(s).")
        print("Restore this change by uninstalling Panel Layout or running uninstall.sh.")
    else:
        print("The selected panels already match this preset.")


def restore():
    records = sorted(BACKUPS.glob("before-*/changes.json"), key=lambda path: path.stat().st_mtime_ns)
    if not records:
        print("No Panel Layout changes are recorded for this version.")
        return
    record = records[-1]
    changes = json.loads(record.read_text())
    count = evaluate({"operation": "restore", "changes": changes})
    record.rename(record.with_suffix(".restored.json"))
    print(f"Restored the previous settings for {count} panel(s).")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("operation", choices=("apply", "restore"))
    parser.add_argument("choices", nargs="?", default="")
    args = parser.parse_args()

    BACKUPS.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (BACKUPS / ".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        if args.operation == "apply":
            apply(args.choices)
        else:
            restore()


if __name__ == "__main__":
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.SubprocessError) as error:
        if isinstance(error, subprocess.CalledProcessError):
            detail = (error.stderr or error.stdout or "").strip()
            detail = detail or f"{error.cmd[0]} exited with status {error.returncode}"
        elif isinstance(error, subprocess.TimeoutExpired):
            detail = f"{error.cmd[0]} did not respond. A full snapshot is retained if a change was attempted."
        else:
            detail = str(error)
        print(f"Panel Layout: {detail}", file=sys.stderr)
        sys.exit(1)
