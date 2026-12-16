"""File and settings lifecycle for declarative components in the store installer."""
from __future__ import annotations

import hashlib
import json
import os
import subprocess
import tempfile
from pathlib import Path

from .build import native_outputs, relative
from .marketplace import StoreError
from .transaction import inventory, keys, read, restore_settings, setting_changes


def token(key: str) -> str:
    return hashlib.sha256(key.encode()).hexdigest()


def receipt_file(data, key):
    return data / "receipts" / (token(key) + ".json")


def safe_path(base: Path, name: str) -> Path:
    path = base.resolve() / relative(name)
    if path.is_symlink() or path.resolve() != path:
        raise StoreError(f"Refusing to follow a symlink at {path}")
    return path


def recipe_settings(recipe, extra):
    settings = {f: {g: dict(v) for g, v in groups.items()} for f, groups in recipe.get("settings", {}).items()}
    for filename, groups in extra.items():
        for group, values in groups.items():
            settings.setdefault(filename, {}).setdefault(group, {}).update(values)
    return settings


def variants(recipe, data):
    """Recognize changes made outside the store by Plasma's day/night switch."""
    result = {}
    for filename, groups in recipe.get("variants", {}).items():
        entries = result.setdefault(filename, {})
        for group, settings in groups.items():
            if group == "$text":
                entries[group] = settings
                continue
            for key, values in settings.items():
                entries[f"[{group.replace('/', '][')}]\n{key}"] = values
    # Plasma transforms colors (including alpha and header colors) when activating
    # a palette. Ask the installed Plasma version to render each into a private file.
    for scheme in recipe.get("palettes", []):
        with tempfile.TemporaryDirectory(prefix="setup-store-palette-") as temp:
            env = {"HOME": temp, "XDG_CONFIG_HOME": temp, "XDG_CACHE_HOME": temp,
                   "XDG_RUNTIME_DIR": temp, "XDG_DATA_HOME": str(data.parent),
                   "PATH": os.environ["PATH"], "QT_QPA_PLATFORM": "offscreen",
                   "DBUS_SESSION_BUS_ADDRESS": f"unix:path={temp}/no-bus"}
            subprocess.run(["plasma-apply-colorscheme", scheme], env=env, check=True,
                           capture_output=True, timeout=15)
            for key, value in keys((Path(temp) / "kdeglobals").read_bytes()).items():
                result.setdefault("kdeglobals", {}).setdefault(key, []).append(value)
    return result


class Components:
    def __init__(self, data, config, journal, run, state):
        self.data = data
        self.config = config
        self.roots = {"data": data.parent, "config": config, "bin": Path.home() / ".local/bin"}
        self.journal, self.log, self.run = journal, journal.log, run
        self.receipts = {}
        self.retiring = set()
        self.units = {}
        self.restore_blur = False
        self.refresh_kwin = False
        for key, record in state.items():
            if record.get("managed"):
                path = receipt_file(data, key)
                if not path.is_file():
                    raise StoreError(f"Missing installation receipt for {key}. Restore {path} before making changes.")
                receipt = json.loads(path.read_text())
                if receipt.get("id") != key:
                    raise StoreError(f"Invalid receipt for {key}")
                self.receipts[key] = receipt

    def target(self, name):
        root, _, path = name.partition("/")
        if root not in self.roots or (root == "data" and (path == "setup-store" or path.startswith("setup-store/"))
                                      and not path.startswith("setup-store/native/")):
            raise StoreError(f"Invalid managed destination {name}")
        return safe_path(self.roots[root], path)

    def adopt_published_payload(self, key, previous, recipe):
        """Migrate a generated script item only with evidence of its exact prior ownership."""
        if not previous:
            return
        mapping = recipe.get("files", {})
        if len(mapping) != 1:
            return
        source, name = next(iter(mapping.items()))
        if not source.startswith("item/") or not name.startswith("data/"):
            return
        payload = source[5:]
        if "/" in payload or Path(name).name != payload:
            return
        dest = self.target(name)
        if not dest.exists():
            return
        original = safe_path(previous, payload)
        if not original.exists():
            return
        # Older versions of the publisher emitted this copy/remove pair.
        path = f'"$HOME/.local/share/{name[5:]}"'
        copied = f'cp -r "{payload}" {path}' in read(previous / "install.sh").decode().splitlines()
        removed = f"rm -rf {path}" in read(previous / "uninstall.sh").decode().splitlines()
        old = json.loads((previous / "store.json").read_text())
        if not (copied and removed and dest == Path.home() / ".local/share" / name[5:]
                or old.get("managed", {}).get("files") == mapping):
            return
        actual = inventory(dest)
        if actual != inventory(original):
            raise StoreError(f"The installed copy of {key} has changed. Move your edited copy aside first.")
        self.receipts[key] = {"id": key, "files": {name: {**actual, "backup": None}}, "settings": {}}
        self.log(f"Verified the previous publisher payload for {key}. Earlier settings have no managed backup.")

    def preflight(self, recipes, exports):
        """Check known destinations and inputs before requesting packages or building."""
        declared = {}
        for key in self.retiring:
            for name, record in self.receipts.get(key, {}).get("files", {}).items():
                self.check_file(name, record)
        for key, recipe in recipes.items():
            for field in ("prepare", "apply", "layout"):
                if field in recipe and not safe_path(exports[key], recipe[field]).is_file():
                    raise StoreError(f"Missing {field} script for {key}")
            paths = list(recipe.get("files", {}).values())
            if recipe.get("native"):
                paths.extend(native_outputs(recipe["native"]).values())
            if len(set(paths)) != len(paths):
                raise StoreError(f"Duplicate native destination for {key}")
            declared[key] = (dict.fromkeys(paths), {})
            for name, record in self.receipts.get(key, {}).get("files", {}).items():
                self.check_file(name, record)
        self.validate(declared, recipes, staged=False)

    def validate(self, prepared, recipes, *, staged=True):
        """Reject ownership overlap, including when one component claims a parent's folder."""
        owners = {}
        def claim(name, key):
            path = self.target(name)
            for existing, owner in owners.items():
                if existing == path and owner == key:
                    return
                if path.is_relative_to(existing) or existing.is_relative_to(path):
                    raise StoreError(f"File ownership conflict between {key} and {owner} at {path}")
            owners[path] = key
        vacated = set()
        for key, receipt in self.receipts.items():
            for name, record in receipt["files"].items():
                if key in self.retiring:
                    if not record["backup"]:
                        vacated.add(self.target(name))
                    continue
                claim(name, key)
        for key, (files, _) in prepared.items():
            for name, source in files.items():
                claim(name, key)
                dest = self.target(name)
                if (dest.is_dir() and dest not in vacated and name not in self.receipts.get(key, {}).get("files", {})
                        and any(dest.iterdir())):
                    raise StoreError(f"Unmanaged folder already exists at {dest}. Move it aside before installing {key}.")
                if staged and (not source.exists() or source.is_symlink()):
                    raise StoreError(f"Unusable source for {name}")
        # A whole-file owner and a KConfig key owner cannot safely share a path.
        keys_in_use = {}
        def config(key, name, settings):
            path = safe_path(self.config, name)
            for parent, owner in owners.items():
                if path.is_relative_to(parent) or parent.is_relative_to(path):
                    raise StoreError(f"Configuration ownership conflict between {key} and {owner} at {path}")
            for setting in settings:
                owner = keys_in_use.setdefault((path, setting), key)
                if owner != key:
                    raise StoreError(f"{owner} already manages {name} • {setting.splitlines()[-1]}")
        for key, receipt in self.receipts.items():
            if key in self.retiring:
                continue
            for name, entry in receipt["settings"].items():
                config(key, name, entry["changes"])
        for key, recipe in recipes.items():
            settings = recipe_settings(recipe, prepared[key][1])
            for name in [*recipe.get("watch", []), *recipe.get("preserve", [])]:
                config(key, name, ())
            for name, groups in settings.items():
                config(key, name, (f"[{g.replace('/', '][')}]\n{k}" for g, values in groups.items() for k in values))

    def save(self, key, receipt):
        self.journal.write(receipt_file(self.data, key), json.dumps(receipt, ensure_ascii=False).encode())
        self.receipts[key] = receipt

    def pause_units(self):
        # A path unit can otherwise edit the file between our snapshot and restore.
        for receipt in self.receipts.values():
            unit = receipt.get("unit", "")
            if unit.endswith(".path"):
                service = unit.removesuffix(".path") + ".service"
                if "config/systemd/user/" + service not in receipt["files"]:
                    service = None
                if self.journal.pause(unit, service):
                    self.units[unit] = "start"

    def check_file(self, name, entry):
        path = self.target(name)
        if path.exists() and inventory(path)["digest"] != entry["digest"]:
            raise StoreError(f"Files have changed in {path}. Back up and move the modified files aside first.")

    def restore_file(self, name, entry):
        self.check_file(name, entry)
        backup = entry["backup"]
        if backup and entry.get("original") and inventory(Path(backup))["digest"] != entry["original"]:
            raise StoreError(f"Backup for {name} has changed. Restore {backup} before continuing.")
        self.journal.put(self.target(name), Path(backup) if backup else None)

    def configure(self, key, src, recipe, extra, env, receipt, *, reconfigure=False):
        changes = receipt["settings"]
        settings = recipe_settings(recipe, extra)
        choices = variants(recipe, self.data)
        preserve = recipe.get("preserve", [])
        watch = list(dict.fromkeys([*settings, *recipe.get("watch", []), *preserve]))
        if not reconfigure:
            for name in set(changes) - set(watch):
                restore_settings(self.journal, safe_path(self.config, name), changes.pop(name))
            # A version can drop a key while continuing to manage other keys in
            # the same file. Release it now, respecting any later user edits.
            for name, entry in changes.items():
                live = {f"[{g.replace('/', '][')}]\n{k}" for g, fields in settings.get(name, {}).items()
                        for k in fields}
                declared = entry.get("declared", [] if name in recipe.get("watch", []) else entry["changes"])
                retired = set(declared) - live
                if retired:
                    part = {k: entry["changes"].pop(k) for k in retired if k in entry["changes"]}
                    entry["digest"] = ""
                    restore_settings(self.journal, safe_path(self.config, name),
                                     {**entry, "changes": part, "text": []})
        old = {}
        for name in watch:
            path = safe_path(self.config, name)
            self.journal.monitor(path)
            old[name] = (read(path), self.journal.backup(path) if name not in changes or name in preserve else None)
        for filename, groups in settings.items():
            file = safe_path(self.config, filename)
            file.parent.mkdir(parents=True, exist_ok=True)
            for group, values in groups.items():
                command = ["kwriteconfig6", "--file", str(file)]
                for part in group.split("/"):
                    command.extend(["--group", part])
                for setting, value in values.items():
                    if isinstance(value, bool):
                        value = "true" if value else "false"
                    subprocess.run([*command, "--key", setting, "--", str(value)], check=True)
        if recipe.get("apply"):
            script = safe_path(src, recipe["apply"])
            self.run(["bash", str(script)], self.log, cwd=src, env=env)
        for name, (before, backup) in old.items():
            path = safe_path(self.config, name)
            after = read(path)
            if name in preserve:
                if before != after or path.exists() != bool(backup):
                    self.journal.put(path, Path(backup) if backup else None)
                continue
            if before == after and name not in choices and name not in settings:
                continue
            alternatives = choices.get(name, {})
            changed = setting_changes(before, after, changes.get(name, {}), backup, alternatives)
            changed["declared"] = list(changes.get(name, {}).get("declared", ())) if reconfigure else []
            for group, values in settings.get(name, {}).items():
                for field in values:
                    setting = f"[{group.replace('/', '][')}]\n{field}"
                    if setting not in changed["declared"]:
                        changed["declared"].append(setting)
                    if setting not in changed["changes"]:
                        changed["changes"][setting] = {"before": keys(before).get(setting),
                                                        "applied": keys(after).get(setting), "variants": []}
            for owner, other in self.receipts.items():
                if owner == key or name not in other["settings"]:
                    continue
                owned = other["settings"][name]["changes"]
                for setting in set(changed["changes"]) & set(owned):
                    # Sync can move a key between presets declared by its owner.
                    # Only the owner may restore it, including on full-file undo.
                    allowed = owned[setting].get("variants", [])
                    if keys(before).get(setting) not in allowed or keys(after).get(setting) not in allowed:
                        raise StoreError(f"{owner} already manages {name} • {setting.splitlines()[-1]}")
                    del changed["changes"][setting]
                    changed["digest"] = ""
            if not changed["changes"] and not changed["digest"] and not changed["text"]:
                continue
            changes[name] = changed

    def install(self, key, src, recipe, prepared, env):
        receipt = self.receipts.get(key, {"id": key, "files": {}, "settings": {}})
        files, extra = prepared
        for name, entry in list(receipt["files"].items()):
            if name not in files:
                self.restore_file(name, entry)
                del receipt["files"][name]
        for name, source in files.items():
            path = self.target(name)
            entry = receipt["files"].get(name)
            if not entry and path.is_dir() and any(path.iterdir()):
                raise StoreError(f"Unmanaged folder already exists at {path}. Move it aside before installing {key}.")
            if entry:
                self.check_file(name, entry)
            backup = entry["backup"] if entry else self.journal.backup(path)
            self.journal.put(path, source)
            original = entry.get("original") if entry else inventory(Path(backup))["digest"] if backup else None
            receipt["files"][name] = {**inventory(path), "backup": backup, "original": original}
        self.configure(key, src, recipe, extra, env, receipt)
        if "kwinrc" in receipt["settings"] and key in {"ks/winsnap", "ks/kzones", "fx/snap-transition", "fx/aura-glow"}:
            self.refresh_kwin = True
        if receipt.get("unit") and recipe.get("unit") != receipt["unit"]:
            self.units[receipt.pop("unit")] = "stop"
        if recipe.get("unit"):
            receipt["unit"] = recipe["unit"]
            self.units[recipe["unit"]] = "restart"
        if recipe.get("widgets"):
            receipt["widgets"] = recipe["widgets"]
        if recipe.get("wallpaper"):
            from . import wallpaper
            if recipe["wallpaper"] not in files:
                raise StoreError("Choose a wallpaper provided by this item.")
            wallpaper.install(self, key, receipt, self.target(recipe["wallpaper"]))
        if recipe.get("layout"):
            from .panels import apply_layout
            receipt["layout"] = apply_layout(self, safe_path(src, recipe["layout"]), receipt.get("layout"))
        self.save(key, receipt)

    def remove(self, key):
        receipt = self.receipts[key]
        if receipt.get("layout"):
            from .panels import restore_layout
            restore_layout(self, receipt["layout"])
        if receipt.get("wallpaper"):
            from . import wallpaper
            wallpaper.remove(self, key, receipt["wallpaper"])
        if receipt.get("widgets"):
            config = read(self.config / "plasma-org.kde.plasma.desktop-appletsrc").decode().splitlines()
            for plugin in receipt["widgets"]:
                if f"plugin={plugin}" in config:
                    raise StoreError(f"Remove {plugin} from the desktop or panel before uninstalling {key}.")
        if receipt.get("unit"):
            self.units[receipt["unit"]] = "stop"
        if "data/setup-store/native/effect" in receipt["files"]:
            self.restore_blur = True
        if "kwinrc" in receipt["settings"]:
            self.refresh_kwin = True
        for name, record in receipt["settings"].items():
            restore_settings(self.journal, safe_path(self.config, name), record)
        for name, entry in receipt["files"].items():
            self.restore_file(name, entry)
        self.journal.put(receipt_file(self.data, key), None)
        del self.receipts[key]

    def refresh_session(self):
        """Release the obsolete in-memory effect after the file transaction commits."""
        if not self.refresh_kwin:
            return
        try:
            def call(path, method, *args):
                result = subprocess.run(["qdbus6", "org.kde.KWin", path, method, *args],
                                        text=True, capture_output=True, timeout=5, check=True)
                return result.stdout.strip()
            effects = "org.kde.kwin.Effects."
            if self.restore_blur:
                if call("/Effects", effects + "isEffectLoaded", "better_blur_dx_local") == "true":
                    call("/Effects", effects + "unloadEffect", "better_blur_dx_local")
            call("/KWin", "org.kde.KWin.reconfigure")
            if self.restore_blur:
                blur = subprocess.check_output(["kreadconfig6", "--file", "kwinrc", "--group", "Plugins",
                                                "--key", "blurEnabled", "--default", "true"],
                                               timeout=5, text=True).strip()
                if blur == "true" and call("/Effects", effects + "isEffectLoaded", "blur") != "true":
                    call("/Effects", effects + "loadEffect", "blur")
                    if call("/Effects", effects + "isEffectLoaded", "blur") != "true":
                        self.log("Standard blur will return at the next login.")
        except (OSError, subprocess.SubprocessError):
            self.log("KWin could not refresh now. Sign out and back in to reload the restored settings.")

    def reload_units(self):
        if not self.units:
            return
        try:
            for unit, action in self.units.items():
                if action == "stop" and unit not in self.journal.paused:
                    subprocess.run(["systemctl", "--user", "stop", unit], check=True, timeout=15)
            subprocess.run(["systemctl", "--user", "daemon-reload"], check=True, timeout=15)
            for unit, action in self.units.items():
                if action != "stop":
                    subprocess.run(["systemctl", "--user", action, unit], check=True, timeout=15)
        except (OSError, subprocess.SubprocessError):
            self.log("User services could not reload. Sign out and back in for the changes to take effect.")
