"""Apply validated Store appearance values to a login or lock theme."""

import json
import math
from pathlib import Path
import re
import shutil
import sys
import tempfile


CHOICES = {
    "clockFormat": {"HH:mm", "h:mm AP"},
    "position": {"high", "center"},
    "motion": {"lively", "calm", "reduced"},
    "unlockStyle": {"notch", "fade", "lift", "aperture", "instant"},
}
RANGES = {"blur": 1, "darken": 0.6}
KEYS = (*RANGES, "accent", *CHOICES)


def validated(values):
    """Ignore unsupported choices safely, including obsolete values from prior versions."""
    result = {}
    for key in KEYS:
        value = values.get(key)
        if key in RANGES:
            try:
                number = float(value)
            except (ValueError, TypeError, OverflowError):
                continue
            if math.isfinite(number) and 0 <= number <= RANGES[key]:
                result[key] = str(number)
        elif key == "accent":
            if isinstance(value, str) and re.fullmatch(r"#[0-9a-fA-F]{6}", value):
                result[key] = value
        elif isinstance(value, str) and value in CHOICES[key]:
            result[key] = value
    return result


def setting_file(where, directory):
    return directory / ("theme.conf" if where == "login" else "LockScreen.qml")


def setting_pattern(where, key):
    if where == "login":
        return rf"^({key}=)([^\r\n]*)$"
    return rf'^(\s*property string {key}: )"([^"\r\n]*)"[ \t]*$'


def atomic_replace(destination, write, mode):
    with tempfile.NamedTemporaryFile(dir=destination.parent, prefix=".appearance-", delete=False) as handle:
        staged = Path(handle.name)
    try:
        write(staged)
        staged.chmod(mode)
        staged.replace(destination)
    finally:
        staged.unlink(missing_ok=True)


def update_settings(where, directory, values):
    destination = setting_file(where, directory)
    source = destination.read_text()
    for key, value in validated(values).items():
        token = value if where == "login" else json.dumps(value)
        pattern = setting_pattern(where, key)
        source, count = re.subn(pattern, lambda match: match[1] + token, source, flags=re.MULTILINE)
        if not count and where == "login":
            source = source.rstrip() + f"\n{key}={token}\n"
    atomic_replace(destination, lambda staged: staged.write_text(source), destination.stat().st_mode & 0o777)


def copy_wallpaper(source, destination):
    if source and source.is_file() and source.resolve() != destination.resolve():
        atomic_replace(destination, lambda staged: shutil.copyfile(source, staged), 0o644)


def carry_settings(where, previous, directory):
    source = setting_file(where, previous)
    if source.is_file():
        content = source.read_text()
        values = {}
        for key in KEYS:
            match = re.search(setting_pattern(where, key), content, re.MULTILINE)
            if match:
                values[key] = match[2]
        update_settings(where, directory, values)
    copy_wallpaper(previous / "background.jpg", directory / "background.jpg")


def apply(values_path, where, directory, fallback):
    values = json.loads(values_path.read_text())
    if not isinstance(values, dict):
        raise ValueError("Appearance settings must be a JSON object")
    background = values.get("background")
    if isinstance(background, str):
        wallpaper = Path(background or fallback) if background or fallback else None
        copy_wallpaper(wallpaper, directory / "background.jpg")
    update_settings(where, directory, values)


if __name__ == "__main__":
    if sys.argv[1] == "--carry":
        _, _, target, old, new = sys.argv
        carry_settings(target, Path(old), Path(new))
    else:
        _, source, target, dest, fallback = sys.argv
        apply(Path(source), target, Path(dest), fallback)
