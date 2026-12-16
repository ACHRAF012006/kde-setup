"""Catalog metadata and graph operations shared by the GUI, CLI and publisher."""
from __future__ import annotations

import os
import platform
import re
import shutil
import subprocess
from pathlib import Path


class StoreError(Exception):
    pass


ITEM_ID = re.compile(r"(?:@[\w.-]+/)?[\w][\w.+-]*/[\w][\w.+-]*", re.ASCII)
PACKAGE = re.compile(r"[a-zA-Z0-9@_+][a-zA-Z0-9@_.+-]*")
CONDITION = re.compile(r"(>=|<=|==|!=|>|<|=)?\s*(\d+(?:\.\d+)*)")
HARDWARE = {
    "laptop": "Laptop only",
    "wifi": "Needs Wi-Fi",
    "bluetooth": "Needs Bluetooth",
    "touchpad": "Needs a touchpad",
    "hotspot": "Needs Wi-Fi access point support",
}


def reference(source: str, path: str) -> str:
    """Bare IDs stay relative to the publisher, including in legacy manifests."""
    if path.startswith("main/"):
        path = path[5:]
    elif not path.startswith("@") and source:
        path = f"@{source}/{path}"
    if not ITEM_ID.fullmatch(path):
        raise StoreError(f"Invalid item ID {path!r}")
    return path


def conditions(requirement: str):
    for part in requirement.split(","):
        match = CONDITION.fullmatch(part.strip())
        if not match or len(part) > 128:
            raise StoreError(f"Invalid version requirement {requirement!r} (use e.g. >=1.0,<2)")
        yield match[1] or "==", match[2]


def satisfies(version: str, requirement: str) -> bool:
    """Compare dotted numeric releases. Old items can still have arbitrary display versions."""
    if not requirement:
        return True
    if len(version) > 128 or not re.fullmatch(r"\d+(?:\.\d+)*", version):
        return False
    for op, expected in conditions(requirement):
        a, b = (list(map(int, v.split("."))) for v in (version, expected))
        n = max(len(a), len(b))
        a += [0] * (n - len(a))
        b += [0] * (n - len(b))
        if not {">=": a >= b, "<=": a <= b, ">": a > b, "<": a < b,
                "=": a == b, "==": a == b, "!=": a != b}[op]:
            return False
    return True


def _strings(obj: dict, key: str) -> list[str]:
    value = obj.get(key, [])
    if not isinstance(value, list) or not all(isinstance(v, str) and v for v in value):
        raise StoreError(f"{key} must be a list of strings")
    return list(dict.fromkeys(value))


def validate_recipe(recipe: dict):
    """Check the paths and shape before a publisher can offer a broken recipe."""
    def path(name):
        if (not isinstance(name, str) or not Path(name).parts or Path(name).is_absolute()
                or ".." in Path(name).parts or "\0" in name or str(Path(name)) != name):
            raise StoreError(f"Unsafe component path {name!r}")
        return name

    files = recipe.get("files", {})
    sources = recipe.get("sources", {})
    settings = recipe.get("settings", {})
    if not all(isinstance(mapping, dict) for mapping in (files, sources, settings, recipe.get("variants", {}))):
        raise StoreError("Component files, sources, settings and variants must be objects")
    for alias, source in sources.items():
        if (not re.fullmatch("[a-z]+", alias) or alias in ("item", "stage") or not isinstance(source, dict)
                or not re.fullmatch(r"[\w.-]+/[\w.-]+", str(source.get("repo", "")))
                or not re.fullmatch("[a-f0-9]{40}", str(source.get("commit", "")))):
            raise StoreError("Each source needs a unique alias, GitHub repository and full commit hash")
    for source, dest in files.items():
        if path(source).split("/")[0] not in {"item", "stage", *sources}:
            raise StoreError(f"Unknown file source {source}")
        if (not path(dest).startswith(("data/", "config/", "bin/"))
                or dest in ("data/setup-store", "config/setup-store.json")
                or dest.startswith("data/setup-store/")):
            raise StoreError(f"Invalid managed destination {dest}")
    if len(files) != len(set(files.values())):
        raise StoreError("Duplicate managed destination")
    for key in ("prepare", "apply", "layout", "project", "wallpaper"):
        if key in recipe:
            path(recipe[key])
    if recipe.get("wallpaper") and recipe["wallpaper"] not in files.values():
        raise StoreError("An active wallpaper must be installed by this component")
    if "native" in recipe and (recipe["native"] not in ("effect", "menu", "shape", "dock") or not recipe.get("project")):
        raise StoreError("Unknown native plugin or missing build project")
    if "project" in recipe and recipe["project"].split("/")[0] not in {"item", "stage", *sources}:
        raise StoreError(f"Unknown build source {recipe['project']}")
    for name in _strings(recipe, "watch") + _strings(recipe, "preserve"):
        path(name)
    validate_settings(settings)
    validate_settings(recipe.get("variants", {}), alternatives=True)
    for name in _strings(recipe, "palettes") + _strings(recipe, "widgets"):
        if not re.fullmatch(r"[\w][\w.+-]*", name):
            raise StoreError(f"Invalid package identifier {name}")
    if "unit" in recipe:
        unit = recipe["unit"]
        if (not isinstance(unit, str) or not re.fullmatch(r"[\w][\w.-]*\.(path|service)", unit)
                or f"config/systemd/user/{unit}" not in files.values()):
            raise StoreError("The component must provide its own user unit")
    if not any((files, settings, recipe.get("apply"), recipe.get("layout"), recipe.get("native"))):
        raise StoreError("Empty component recipe")


def validate_settings(settings, *, alternatives=False):
    if not isinstance(settings, dict):
        raise StoreError("KConfig settings must be an object")
    for name, groups in settings.items():
        if (not name or Path(name).is_absolute() or str(Path(name)) != name or ".." in Path(name).parts
                or not Path(name).parts or "\0" in name or name == "setup-store.json" or not isinstance(groups, dict)):
            raise StoreError(f"Invalid KConfig settings for {name}")
        for group, fields in groups.items():
            if alternatives and group == "$text" and isinstance(fields, list) and all(isinstance(v, str) for v in fields):
                continue
            if (not group or not isinstance(fields, dict) or any(c in group for c in "\n\r\0[]")
                    or "" in group.split("/")):
                raise StoreError(f"Invalid KConfig group in {name}")
            for key, value in fields.items():
                if not key or any(c in key for c in "\n\r\0="):
                    raise StoreError(f"Invalid KConfig key in {name}")
                if alternatives:
                    if isinstance(value, list) and all(isinstance(v, str) for v in value):
                        continue
                elif isinstance(value, (str, int, float)) and "\0" not in str(value):
                    continue
                raise StoreError(f"Invalid KConfig value for {name} • {key}")


def check_item_files(recipe, files):
    """Validate local inputs while browsing, before packages or preparation commands run."""
    for field in ("prepare", "apply", "layout"):
        if field in recipe and recipe[field] not in files:
            raise StoreError(f"Missing {field} file {recipe[field]}")
    sources = [*recipe.get("files", {})]
    if recipe.get("project"):
        sources.append(recipe["project"])
    for source in sources:
        if source.startswith("item/"):
            path = source[5:]
            if path not in files and not any(f.startswith(path + "/") for f in files):
                raise StoreError(f"Missing component file {path}")


def metadata(manifest: dict, item_id: str) -> dict:
    if not isinstance(manifest, dict):
        raise StoreError("Expected a JSON object in store.json")
    source = item_id[1:].split("/", 1)[0] if item_id.startswith("@") else ""
    pack = manifest.get("kind") == "theme-pack"
    if pack and item_id.split("/")[-2] != "setup":
        raise StoreError("A complete theme belongs in setup/")
    components = {}
    constraints = {}
    for key in ("requires", "optional"):
        values = manifest.get(key, [])
        if not isinstance(values, list):
            raise StoreError(f"{key} must be a list")
        ids = []
        for value in values:
            if isinstance(value, str):
                value = {"id": value}
            if not isinstance(value, dict) or not isinstance(value.get("id"), str):
                raise StoreError(f"Invalid {key} entry")
            dep = reference(source, value["id"])
            spec = value.get("version", "")
            if not isinstance(spec, str):
                raise StoreError(f"Invalid version requirement for {dep}")
            if spec:
                list(conditions(spec))
                constraints[dep] = ",".join(filter(None, [constraints.get(dep), spec]))
            if dep not in ids:
                ids.append(dep)
        components[key] = ids
    if set(components["requires"]) & set(components["optional"]):
        raise StoreError("An item cannot be both required and optional")
    if pack and not components["requires"]:
        raise StoreError("Choose at least one required component")
    pkgs = manifest.get("packages", {})
    if not isinstance(pkgs, dict):
        raise StoreError("packages must be an object")
    packages = {key: _strings(pkgs, key) for key in ("pacman", "aur")}
    if pack and (manifest.get("managed") or any(packages.values())):
        raise StoreError("Put files and packages in the components of a complete theme")
    for package in packages["pacman"] + packages["aur"]:
        if not PACKAGE.fullmatch(package):
            raise StoreError(f"Invalid package name {package!r}")
    compat = manifest.get("compatibility", {})
    if not isinstance(compat, dict):
        raise StoreError("compatibility must be an object")
    preview_ids = [reference(source, x) for x in _strings(manifest, "previewComponents")]
    if pack and any(i not in components["requires"] + components["optional"] for i in preview_ids):
        raise StoreError("Preview sources must be included components")
    support, labels = [], []
    for key, label in (("plasma", "Plasma"), ("kwin", "KWin")):
        if key in compat:
            if not isinstance(compat[key], str):
                raise StoreError(f"{key} must be a version requirement")
            list(conditions(compat[key]))
            value = {">=6.8,<6.9": "6.8.x", ">=6.0,<7": "6.x"}.get(compat[key], compat[key])
            support.append({"label": label, "value": value})
            if key == "plasma":
                labels.append("Plasma " + value)
    for key, name in (("distributions", "Distributions"), ("sessions", "Session"), ("modes", "Appearance")):
        values = _strings(manifest if key == "modes" else compat, key)
        if not values:
            continue
        value = " · ".join({"arch": "Arch-based", "cachyos": "CachyOS", "x11": "X11"}.get(v, v.capitalize()) for v in values)
        support.append({"label": name, "value": value})
        if key == "sessions":
            labels.append(value)
    managed = manifest.get("managed", {})
    if not isinstance(managed, dict):
        raise StoreError("managed must be an object")
    if "managed" in manifest:
        validate_recipe(managed)
    confirmation = str(manifest.get("confirmation", ""))
    if managed.get("layout"):
        confirmation = "I understand that this replaces my panels on every screen. Save a backup and apply the layout."
    return {
        **components, **packages, "constraints": constraints, "previewComponents": preview_ids,
        "conflicts": [reference(source, x) for x in _strings(manifest, "conflicts")],
        "hardware": _strings(manifest, "hardware"), "compatibility": compat,
        "support": support, "compatibilityLabel": " · ".join(labels),
        "modes": _strings(manifest, "modes"), "kind": "theme-pack" if pack else "component",
        "isPack": pack, "managed": bool(managed), "native": managed.get("native", ""),
        "confirmation": confirmation, "manual": bool(confirmation or pack or manifest.get("manual")),
        "warnings": _strings(manifest, "warnings"), "summary": str(manifest.get("summary", "")),
        "featured": min(max(manifest.get("featured", 0), 0), 90) if type(manifest.get("featured")) is int else 0,
    }


def _version(program: str) -> str:
    if shutil.which(program):
        try:
            # Qt can otherwise abort before printing a version in a TTY or during login.
            result = subprocess.run([program, "--version"], capture_output=True, text=True, timeout=4,
                                    env={**os.environ, "QT_QPA_PLATFORM": "offscreen",
                                         "DBUS_SESSION_BUS_ADDRESS": "unix:path=/dev/null"})
            match = re.search(r"\b\d+\.\d+(?:\.\d+)?\b", result.stdout)
            if result.returncode == 0 and match:
                return match[0]
        except (OSError, subprocess.TimeoutExpired):
            pass
    return ""


def detect_system() -> dict:
    try:
        release = platform.freedesktop_os_release()
    except OSError:
        release = {}
    session = os.getenv("XDG_SESSION_TYPE", "").lower()
    if session not in ("wayland", "x11"):
        session = "wayland" if os.getenv("WAYLAND_DISPLAY") else "x11" if os.getenv("DISPLAY") else "unknown"
    packages = {}
    if shutil.which("pacman"):
        result = subprocess.run(["pacman", "-Q", "kwin", "plasma-desktop", "plasma-workspace",
                                 "libplasma", "qt6-base", "qt6-declarative"], text=True, capture_output=True)
        packages = dict(line.split() for line in result.stdout.splitlines() if len(line.split()) == 2)
    header = Path("/usr/lib/cmake/KWin/KWinConfigVersion.cmake")
    header_version = ""
    if header.is_file():
        match = re.search(r'set\(PACKAGE_VERSION "([^"]+)"\)', header.read_text())
        header_version = match[1] if match else "unknown"
    renderer = ""
    running = ""
    if os.getenv("WAYLAND_DISPLAY") and shutil.which("qdbus6"):
        try:
            query = subprocess.run(["qdbus6", "org.kde.KWin", "/KWin", "org.kde.KWin.supportInformation"],
                                   capture_output=True, text=True, timeout=3)
            for line in query.stdout.splitlines():
                if line.startswith("Compositing Type:"):
                    renderer = line.split(":", 1)[1].strip()
                if line.startswith("KWin version:"):
                    running = line.split(":", 1)[1].strip()
        except (OSError, subprocess.TimeoutExpired):
            pass
    return {"distribution": release.get("ID", "unknown").lower(),
            "pacman": bool(shutil.which("pacman")),
            "like": release.get("ID_LIKE", "").lower().split(), "session": session,
            "plasma": _version("plasmashell"), "kwin": _version("kwin_x11" if session == "x11" else "kwin_wayland"),
            "packages": packages, "kwinHeaders": header_version, "runningKwin": running, "renderer": renderer}


def abi(native: str, system: dict) -> dict:
    if not native:
        return {}
    names = ["qt6-base"]
    if native == "effect":
        names += ["kwin"]
    if native in {"dock", "shape"}:
        names += ["qt6-declarative"]
    if native == "dock":
        names += ["plasma-desktop", "plasma-workspace", "libplasma"]
    return {name: system.get("packages", {}).get(name, "") for name in names}


def compatibility_issues(item: dict, system: dict) -> list[str]:
    checks = item["compatibility"]
    issues = []
    if (item["pacman"] or item["aur"]) and system.get("pacman") is False:
        issues.append("This item requires pacman on an Arch-based distribution.")
    for key in ("plasma", "kwin"):
        if key in checks and not satisfies(system[key], checks[key]):
            label = "Plasma" if key == "plasma" else "KWin"
            issues.append(f"Requires {label} {checks[key]}. Detected {system[key] or 'no version'}.")
    if checks.get("sessions") and system["session"] not in checks["sessions"]:
        issues.append(f"Requires {' or '.join(checks['sessions'])}. Current session is {system['session']}.")
    distros = checks.get("distributions", [])
    if distros and not set(distros).intersection([system["distribution"], *system["like"]]):
        issues.append(f"Requires {' or '.join(distros)}. Detected {system['distribution']}.")
    if item["native"] == "effect":
        if "kwinHeaders" in system and system["kwinHeaders"] != system["kwin"]:
            issues.append("Missing or mismatched KWin development files. Complete the system upgrade first.")
        if system.get("renderer") and "opengl" not in system["renderer"].lower():
            issues.append(f"The glass effect needs OpenGL compositing. Detected {system['renderer']}.")
        if system.get("runningKwin") and system["runningKwin"] != system["kwin"]:
            issues.append("Running and installed KWin versions differ. Sign out and back in before rebuilding.")
    return issues


def dependencies(record: dict, item: dict) -> list[str]:
    """Records predating dependency tracking are always treated as manual installs."""
    if item.get("id") == "setup/achref" and record.get("kind") != "theme-pack":
        # Full Setup 1.x wrote desktop settings itself, before this component existed.
        return record.get("dependencies", ["theme/clean", "ks/winsnap", "ks/kzones",
                                           "wall/amy-dark-light", "fx/aura-glow"])
    if item.get("id") == "theme/clean" and not record.get("managed"):
        return record.get("dependencies", [])
    return record.get("dependencies", item.get("requires", []))


def owners(state: dict, index: dict) -> dict[str, list[str]]:
    result = {}
    for key, record in state.items():
        for dep in dependencies(record, index.get(key, {})):
            result.setdefault(dep, []).append(key)
    return result


def installed_conflicts(index, order, state):
    """Return installed items blocked by the selection, including reverse declarations."""
    incoming = set(order)
    blocked = {}
    for key in order:
        for other in index[key]["conflicts"]:
            if other in state and other not in incoming:
                blocked.setdefault(other, set()).add(key)
    for owner, record in state.items():
        if owner in incoming:
            continue
        for dep in record.get("conflicts", index.get(owner, {}).get("conflicts", [])):
            if dep in incoming:
                blocked.setdefault(owner, set()).add(dep)
    return {key: sorted(blocked[key]) for key in sorted(blocked)}


def check_installed_versions(index, edges, state):
    for key, current in state.items():
        if key in edges:
            continue
        for dep, spec in current.get("constraints", {}).items():
            if dep in edges and dep in current.get("dependencies", []) and not satisfies(index[dep]["version"], spec):
                raise StoreError(f"Installed {key} requires {dep} {spec}. Update that item first.")


def enrich(items: list[dict], state: dict, hardware: dict, system: dict) -> None:
    index = {i["id"]: i for i in items}
    reverse = owners(state, index)
    for item in items:
        key = item["id"]
        installed = state.get(key, {})
        item["automatic"] = bool(installed.get("automatic"))
        item["installedVersion"] = str(installed.get("version", ""))
        item["installedDependencies"] = dependencies(installed, item) if key in state else []
        item["selectedOptional"] = [d for d in item["optional"] if d in item["installedDependencies"]]
        item["usedBy"] = reverse.get(key, [])
        item["includedIn"] = [p["id"] for p in items if p["isPack"] and key in p["requires"] + p["optional"]]
        parents = set()
        pending = list(item["usedBy"])
        while pending:
            ancestor = pending.pop()
            if ancestor not in parents:
                parents.add(ancestor)
                pending += reverse.get(ancestor, [])
        item["themeOwners"] = sorted(k for k in parents if k in index and index[k]["isPack"])
        item["themes"] = sorted(index[k]["name"] for k in item["themeOwners"])
        item["abi"] = abi(item["native"], system)
        item["detected"] = {k: system.get(k, "") for k in ("distribution", "plasma", "kwin", "session", "renderer")}
        item["rebuild"] = bool(key in state and item["abi"] and installed.get("abi") != item["abi"])
        item["selfUpdate"] = item["updateAvailable"] or item["rebuild"]
        item["softwareIssues"] = ([item["invalid"]] if item.get("invalid") else []) + compatibility_issues(item, system)
        legacy_setup = key == "setup/achref" and item["isPack"] and not installed.get("managed")
        if "kind" in installed and (installed["kind"] == "theme-pack") != item["isPack"] and not legacy_setup:
            item["softwareIssues"].append("The installer changed between a component and a theme. Uninstall the old version first.")
        if installed.get("managed") and not item["managed"]:
            item["softwareIssues"].append("The item switched to shell scripts. Uninstall the managed version first.")
        item["hardwareIssues"] = [HARDWARE.get(h, f"Unknown hardware requirement {h}") for h in item["hardware"] if not hardware.get(h)]
    for item in items:
        problems, hardware_problems = [], []
        try:
            order, edges = resolve(index, [item["id"]], {}, state, check_system=False, check_installed=False)
        except StoreError as error:
            order, edges = [item["id"]], {}
            problems.append(str(error))
        for key in order:
            other = index[key]
            prefix = f"{other['name']}: " if other != item else ""
            problems.extend(prefix + issue for issue in other["softwareIssues"])
            hardware_problems.extend(prefix + issue for issue in other["hardwareIssues"])
        conflicts = installed_conflicts(index, order, state)
        item["switchable"] = bool(conflicts and not problems and not hardware_problems)
        item["installedConflicts"] = list(conflicts)
        notices = [f"Replaces {index[key]['name']} ({key}) after your approval." for key in conflicts]
        item["issues"] = list(dict.fromkeys(problems + hardware_problems + notices))
        item["forceable"] = bool(hardware_problems and not problems)
        item["compatible"] = not item["issues"]
        item["needsLayoutReview"] = any(index[key]["confirmation"] and (
            index[key]["selfUpdate"] or not index[key]["installed"]) for key in order)
        if not item["needsLayoutReview"]:
            item["needsLayoutReview"] = any(
                state.get(dep, {}).get("confirmation") and state[dep].get("automatic") and dep not in edges
                for key in order for dep in index[key]["installedDependencies"])
        item["updateAvailable"] = item["selfUpdate"] or (
            item["installed"] and item["isPack"] and any(
                index[key]["selfUpdate"] or not index[key]["installed"] for key in order
            )
        )


def resolve(index: dict, roots: list[str], selections: dict, state: dict, *, force=False,
            check_system=True, check_installed=True, publishing=False) -> tuple[list[str], dict]:
    """Depth-first topological order, with edge-specific version checks even on shared nodes."""
    order, active, edges = [], [], {}
    if not roots:
        raise StoreError("Choose at least one item.")
    if set(selections) - set(roots):
        raise StoreError("Select optional components on the requested item.")
    def visit(key: str) -> None:
        if key in active:
            raise StoreError("Circular dependency: " + " → ".join(active + [key]))
        if key in edges:
            return
        item = index.get(key)
        if not item or item.get("removed"):
            raise StoreError("Missing item: " + " → ".join(active + [key]))
        if item.get("invalid"):
            raise StoreError(f"{key}: {item['invalid']}")
        if check_system:
            issues = item["softwareIssues"] + ([] if force else item["hardwareIssues"])
            if issues:
                raise StoreError(f"{key} is unsupported: " + " ".join(issues))
        options = item["optional"] if publishing else selections.get(key, item.get("selectedOptional", []))
        if not isinstance(options, list) or not all(isinstance(dep, str) and dep in item["optional"] for dep in options):
            raise StoreError(f"Invalid optional component selection for {key}")
        active.append(key)
        edges[key] = item["requires"] + [d for d in item["optional"] if d in options]
        for dep in edges[key]:
            visit(dep)
            target = index[dep]
            if target["isPack"]:
                raise StoreError(f"{key} must reference individual components. {dep} is a complete theme.")
            spec = item["constraints"].get(dep, "")
            if spec and not satisfies(target["version"], spec):
                raise StoreError(f"{key} requires {dep} {spec}. Available version is {target['version']}.")
        active.pop()
        order.append(key)

    for key in roots:
        visit(key)
    for key in order:
        for other in index[key]["conflicts"]:
            if other in edges:
                raise StoreError(f"{key} conflicts with {other}. Choose only one of these items.")
    if check_installed:
        for owner, deps in installed_conflicts(index, order, state).items():
            raise StoreError(f"{deps[0]} conflicts with installed item {owner}.")
        check_installed_versions(index, edges, state)
    return order, edges
