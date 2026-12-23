"""Apply validated Store appearance values to a login or lock theme."""

import json
import math
from pathlib import Path
import re
import shutil
import subprocess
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
    fields = validated(values)
    fields["background"] = "background.jpg" if (directory / "background.jpg").is_file() else ""
    if (directory / "background.mp4").is_file():
        fields["background"] = "background.mp4"
    for key, value in fields.items():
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
    copy_wallpaper(previous / "background.jpg", directory / "background.jpg")
    copy_wallpaper(previous / "background.mp4", directory / "background.mp4")
    if source.is_file():
        content = source.read_text()
        values = {}
        for key in KEYS:
            match = re.search(setting_pattern(where, key), content, re.MULTILINE)
            if match:
                values[key] = match[2]
        update_settings(where, directory, values)


def prepare(values_path, stage, upgrade):
    """Read the chosen image as the desktop user, before requesting elevation."""
    values = json.loads(values_path.read_text())
    if not isinstance(values, dict):
        raise ValueError("Appearance settings must be a JSON object")
    if upgrade:
        # The installed copies survive moved originals and legacy empty choices.
        values.pop("background", None)
    elif "background" in values:
        background = values["background"]
        if not isinstance(background, str):
            raise ValueError("Choose a login picture or the accent gradient.")
        if background:
            from PyQt6.QtGui import QImageReader
            path = Path(background)
            if not path.is_absolute() or not path.is_file():
                raise ValueError("The selected login picture is missing.")
            current = Path.home() / ".local/share/plasma/shells/org.achref.notchlock/contents/lockscreen/background.jpg"
            if path.suffix.lower() == ".mp4":
                subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-y", "-protocol_whitelist", "file",
                                "-f", "mov", "-i", str(path), "-map", "0:V:0", "-c:v", "copy",
                                "-an", str(stage / "background.mp4"), "-frames:v", "1",
                                "-q:v", "2", str(stage / "background.jpg")], check=True)
                if not (stage / "background.jpg").is_file():
                    raise ValueError("Video has no readable frames")
                values["background"] = "background.mp4"
            elif path == current:
                # Changing the clock or animation must not recompress the picture.
                values.pop("background")
            else:
                reader = QImageReader(str(path))
                reader.setAutoTransform(True)
                image = reader.read()
                if image.isNull():
                    raise ValueError("The selected login picture cannot be read.")
                if not image.save(str(stage / "background.jpg"), "JPEG", 95):
                    raise ValueError("Could not prepare the login picture.")
                values["background"] = "background.jpg"
    (stage / "values.json").write_text(json.dumps(values))


def apply(values_path, where, directory):
    values = json.loads(values_path.read_text())
    if "background" in values:
        destination = directory / "background.jpg"
        movie = directory / "background.mp4"
        if values["background"] == "background.mp4":
            for name in ("background.jpg", "background.mp4"):
                if not (values_path.parent / name).is_file():
                    raise ValueError("Missing prepared video or poster")
            for name in ("VideoWallpaper.qml", "Main.qml"):
                copy_wallpaper(Path(__file__).parent / "achref-notch" / name, directory / name)
            copy_wallpaper(values_path.parent / destination.name, destination)
            copy_wallpaper(values_path.parent / movie.name, movie)
        elif values["background"] == "":
            destination.unlink(missing_ok=True)
        elif values["background"] == "background.jpg" and (values_path.parent / "background.jpg").is_file():
            copy_wallpaper(values_path.parent / "background.jpg", destination)
        else:
            raise ValueError("Missing prepared login picture")
        if values["background"] != "background.mp4":
            movie.unlink(missing_ok=True)
    update_settings(where, directory, values)


if __name__ == "__main__":
    if sys.argv[1] == "--carry":
        _, _, target, old, new = sys.argv
        carry_settings(target, Path(old), Path(new))
    elif sys.argv[1] == "--prepare":
        prepare(Path(sys.argv[2]), Path(sys.argv[3]), "--upgrade" in sys.argv[4:])
    else:
        _, source, target, dest = sys.argv
        apply(Path(source), target, Path(dest))
