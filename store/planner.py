"""Build the same side-effect-free installation review for every front end."""
from __future__ import annotations

import hashlib
import json
import shutil
import subprocess

from .marketplace import (StoreError, check_installed_versions, dependencies, installed_conflicts,
                          owners, resolve, satisfies)


def missing(names: list[str]) -> list[str]:
    if not names or not shutil.which("pacman"):
        return list(names)
    result = subprocess.run(["pacman", "-Qq", *names], capture_output=True, text=True)
    installed = set(result.stdout.splitlines())
    return [name for name in names if name not in installed]


def _removals(index, state, roots, edges):
    """Peel only automatic dependencies that lose their last parent in this plan."""
    reverse = owners(state, index)
    removed, kept = [], []
    for key in roots:
        if key not in state:
            raise StoreError(f"{key} is not installed")
    pending = set(roots)
    for parent, new in edges.items():
        if parent in state:
            for dep in dependencies(state[parent], index[parent]):
                if dep in new:
                    continue
                parents = reverse.get(dep, [])
                if parent in parents:
                    parents.remove(parent)
                if dep not in edges and dep in state and not parents and state[dep].get("automatic"):
                    pending.add(dep)
                elif dep not in edges and dep in state:
                    kept.append(dep)
    while pending:
        ready = sorted(k for k in pending if not reverse.get(k))
        if not ready:
            for key in sorted(pending):
                blockers = [parent for parent in reverse.get(key, []) if parent not in pending]
                if blockers:
                    raise StoreError(f"{key} is used by {', '.join(blockers)}. Remove it from those items first.")
            raise StoreError("Cannot safely remove circular installed dependencies.")
        for key in ready:
            pending.remove(key)
            removed.append(key)
            for dep in dependencies(state[key], index[key]):
                if dep not in state:
                    continue
                parents = reverse.get(dep, [])
                if key in parents:
                    parents.remove(key)
                if dep not in edges and not parents and state[dep].get("automatic"):
                    pending.add(dep)
                elif dep not in pending:
                    kept.append(dep)
    return removed, list(dict.fromkeys(k for k in kept if k not in removed and k not in edges))


def build(items: list[dict], state: dict, roots: list[str], selections=None, operation="install") -> dict:
    if operation not in {"install", "selected", "reinstall", "force", "update", "update-all", "bulk", "remove", "rebuild"}:
        raise StoreError("Unknown operation")
    roots = list(dict.fromkeys(roots))
    if not roots:
        raise StoreError("Choose at least one item.")
    index = {i["id"]: i for i in items}
    if operation == "update-all":
        # Updating a bundle already visits its components. Do not re-add a retired
        # automatic dependency as a separate root merely because it also changed.
        reverse = owners(state, index)
        def covered(key, seen=frozenset()):
            parents = reverse.get(key, [])
            if not parents or key in seen:
                return False
            return all(p in roots or (state[p].get("automatic") and covered(p, seen | {key})) for p in parents)
        roots = [key for key in roots if not state.get(key, {}).get("automatic") or not covered(key)]
    selections = selections or {}
    detached, replacements, dependents = {}, {}, {}
    if operation == "remove":
        order, edges = [], {}
        if any(k not in index for k in roots):
            raise StoreError("The installed list has changed. Refresh and try again.")
        retire = set(roots)
    else:
        order, edges = resolve(index, roots, selections, state, force=operation == "force", check_installed=False)
        replacements = installed_conflicts(index, order, state)
        if replacements and operation in {"bulk", "update-all"}:
            raise StoreError("Review replacements individually: " + ", ".join(replacements))
        retire = set(replacements)
        # A component required by an installed theme can only be retired with
        # its owning theme. Independent applications still block the removal.
        reverse = owners(state, index)
        for key in replacements:
            for parent in reverse.get(key, []):
                if parent in edges or parent in replacements or not index[parent]["isPack"]:
                    continue
                if key not in state[parent].get("optionalDependencies", []):
                    retire.add(parent)
                    dependents.setdefault(parent, []).append(key)
    if retire:
        for parent, record in state.items():
            if parent in retire or parent in edges or record.get("kind") != "theme-pack":
                continue
            optional = record.get("optionalDependencies", [])
            removed_extras = [key for key in optional if key in retire]
            if removed_extras:
                detached[parent] = removed_extras
                edges[parent] = [d for d in dependencies(record, index[parent]) if d not in removed_extras]
    removed, kept = _removals(index, state, retire, edges)
    check_installed_versions(index, {k: edges[k] for k in order},
                             {k: v for k, v in state.items() if k not in removed})
    optional = {dep for key, deps in edges.items() for dep in deps if dep in index[key]["optional"]}
    rows, warnings, consent = [], [], []
    pacman, aur = [], []
    constraints = {}
    for key, deps in edges.items():
        for dep in deps:
            if dep in index[key]["constraints"]:
                constraints.setdefault(dep, []).append(index[key]["constraints"][dep])
    # Outgoing owners release files and KConfig keys before incoming components
    # take a snapshot of those same resources.
    for key in sorted(detached) + removed + kept + order:
        item = index[key]
        current = state.get(key, {})
        reason = ""
        if key in detached:
            action = "Detach"
            reason = "Remove from this theme’s optional selection • " + ", ".join(detached[key])
        elif key in removed:
            action = "Remove"
            if key in replacements:
                reason = "Conflicts with " + ", ".join(replacements[key])
            elif key in dependents:
                reason = "Requires " + ", ".join(dependents[key])
            elif key not in roots:
                reason = "No other installed item needs it"
        elif key in kept:
            action = "Keep"
            reason = "Shared" if current.get("automatic") else "Installed independently"
        elif key not in state:
            action = "Install"
        elif item["rebuild"] or operation == "rebuild" and key in roots:
            action = "Rebuild"
        elif item["selfUpdate"] or any(not satisfies(item["installedVersion"], s) for s in constraints.get(key, [])):
            action = "Update"
        elif item["isPack"] and edges[key] != item["installedDependencies"]:
            action = "Update"
            reason = "Component selection changed"
        elif operation == "reinstall" and key in roots and not item["isPack"]:
            action = "Reinstall"
        elif key in roots and operation in {"selected", "install"} and current.get("automatic"):
            action = "Keep"
            reason = "Keep independently after theme removal"
        else:
            action = "Keep"
            reason = "Already installed"
        independent = (key in roots and bool(current.get("automatic")) and
                       (operation == "selected" or operation in {"install", "reinstall", "force"} and not item["selfUpdate"]))
        rows.append({"id": key, "name": item["name"], "action": action, "optional": key in optional,
                     "reason": reason, "version": item["version"] if key in order else item["installedVersion"],
                     "installedVersion": item["installedVersion"], "tree": item["tree"], "abi": item["abi"],
                     "independent": independent})
        if key in order:
            pacman.extend(item["pacman"])
            aur.extend(item["aur"])
            if operation == "force":
                warnings.extend(item["hardwareIssues"])
        if action in ("Keep", "Detach"):
            continue
        removing = action == "Remove"
        if item["confirmation"] or current.get("confirmation"):
            consent.append("Restore the saved panel configuration, replacing the current panels and desktop widget settings."
                           if removing else item["confirmation"] or current["confirmation"])
        if item["native"] and not removing:
            warnings.append("Native plugins are compiled locally. Sign out and back in to load them.")
        if item["native"] == "effect" and not removing and not item["detected"]["renderer"]:
            warnings.append("Could not detect the current KWin renderer. Glass requires OpenGL compositing.")
        if not removing:
            warnings.extend(item["warnings"])
        if removing and key == "setup/achref" and current.get("kind") != "theme-pack":
            warnings.append("Full Setup 1.x has no uninstaller. Its compatible font, motion and window settings stay in place.")
        if removing and key == "theme/clean" and not current.get("managed"):
            warnings.append("The original Clean files will be checked and backed up before removal.")
        if not (item["managed"] or item["isPack"] or current.get("managed")):
            warnings.append("Legacy shell scripts run as your user and may request authentication. "
                            "Rollback depends on their uninstall scripts.")
    if consent and operation in {"bulk", "update-all"}:
        raise StoreError("This selection changes your panel layout. Review it separately.")
    if {"global/liquid-glass-dark", "global/liquid-glass-light"}.intersection(removed):
        warnings.append("If the old Clean restore shortcut points to a removed theme, it will be backed up and reset to Breeze.")
    pacman = list(dict.fromkeys(pacman))
    aur = list(dict.fromkeys(aur))
    need = set(missing(pacman + aur))
    if need.intersection(aur):
        warnings.append("AUR packages use third-party build scripts. Review these sources before continuing.")
    if need:
        warnings.append("System packages are shared. Removing items or rolling back leaves packages installed.")
    if any(i["offline"] for i in items):
        warnings.append("The catalog is offline. This review uses locally cached items.")
    return {"operation": operation, "roots": roots, "selections": selections, "edges": edges, "rows": rows,
            "replacements": [key for key in removed if key in retire] if replacements else [],
            "changes": sum(row["action"] != "Keep" or row["independent"] for row in rows) or int(bool(need)),
            "warnings": list(dict.fromkeys(warnings)), "confirmation": "\n".join(dict.fromkeys(consent)),
            "pacman": [p for p in pacman if p in need], "aur": [p for p in aur if p in need],
            "present": [p for p in pacman + aur if p not in need],
            "state": hashlib.sha256(json.dumps(state, sort_keys=True).encode()).hexdigest()}
