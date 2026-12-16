"""Execute reviewed plans. Theme packs are ownership records in this same transaction."""
from __future__ import annotations

import json
import os
import subprocess
import tempfile
import time
from pathlib import Path

from . import backend, legacy, marketplace, planner
from .build import Builder
from .managed import Components, token
from .marketplace import StoreError
from .transaction import Journal, exclusive


def installed_source(key):
    return backend.DATA_DIR / "installed-sources" / token(key)


def script_env(key, src, restart=None):
    env = {**os.environ, "STORE_ITEM_DIR": str(src)}
    if restart:
        env["STORE_PLASMA_RESTART_REQUEST"] = str(restart)
    custom = backend._custom_file(key)
    if custom.is_file():
        env["STORE_CUSTOM_FILE"] = str(custom)
    return env


def _legacy(key, src, script, log, restart):
    backend._run(["bash", str(src / script)], log, cwd=src, env=script_env(key, src, restart))


def _previous(key, state, work, log):
    """Uninstall the installed revision, even if the branch was deleted or updated."""
    saved = installed_source(key)
    if (saved / "store.json").exists():
        return saved
    old = backend._item_cache(key)
    tree = state[key].get("tree")
    if not tree and (old / "store.json").exists():
        return old
    try:
        src, _ = backend._export(key, tree=tree, dest=work / ("old-" + token(key)))
        return src
    except (StoreError, subprocess.CalledProcessError):
        if (old / "store.json").is_file():
            try:
                version = str(json.loads((old / "store.json").read_text()).get("version", ""))
            except (OSError, ValueError, AttributeError):
                version = None
            if version is not None and version == str(state[key].get("version", "")):
                return old
        log(f"No saved installer for {key}. Its files will stay in place.")
        return None


def _compensate(journal, key, src, script, log, restart, work):
    if not src or not (src / script).is_file():
        log(f"No {script} for {key}. Automatic script rollback is unavailable.")
        return
    # The installed source may be replaced by this operation. Preserve it until commit.
    import shutil
    old = work / ("undo-" + token(key))
    shutil.copytree(src, old, symlinks=True)
    journal.callbacks.append(lambda: _legacy(key, old, script, log, restart))


def _restart(request, log):
    if request.exists():
        log("Reloading Plasma once for tray changes.")
        try:
            backend._run(["systemctl", "--user", "restart", "plasma-plasmashell.service"], log)
        except StoreError as error:
            raise StoreError("Items installed, but Plasma could not reload. Sign out and back in.") from error


def execute(review, log, gui=False, confirmed=False, restart_request=None, *, refresh=True, replace_conflicts=False):
    if review.get("replacements") and not replace_conflicts:
        raise StoreError("Replacing installed items requires approval. Review the removals before continuing.")
    if review.get("confirmation") and not confirmed:
        raise StoreError("Panel replacement requires explicit confirmation. Review the layout separately.")
    with exclusive(backend.DATA_DIR):
        state = backend.load_state()
        items = backend.catalog(refresh=refresh)
        plan = planner.build(items, state, review["roots"], review["selections"], review["operation"])
        if plan != review:
            raise StoreError("The catalog, installed items or system changed. Review the updated plan.")
        if not plan["changes"]:
            log("Everything is up to date.")
            return
        if (backend.DATA_DIR / "transaction/undo.json").is_file():
            raise StoreError("An interrupted operation needs recovery. Run setup-store rollback first.")
        with tempfile.TemporaryDirectory(prefix="setup-store-") as directory:
            work = Path(directory)
            restart = restart_request or work / "restart-plasma"
            _apply(plan, {i["id"]: i for i in items}, state, work, log, gui, restart)
            if not restart_request:
                _restart(restart, log)


def _apply(plan, index, state, work, log, gui, restart):
    journal = Journal(backend.DATA_DIR, log)
    components = Components(backend.DATA_DIR, backend.CONFIG_FILE.parent, journal, backend._run, state)
    planned = set(state) | set(plan["edges"])
    planned.difference_update(row["id"] for row in plan["rows"] if row["action"] == "Remove")
    builder = Builder(work, backend.CACHE_DIR, backend._run, log, planned)
    exports, recipes, prepared = {}, {}, {}
    adopted, retiring_scripts = set(), {}
    # Export exactly what the review described. Validate all inputs before the first installer.
    for row in plan["rows"]:
        key, action = row["id"], row["action"]
        item = index[key]
        if action in ("Keep", "Detach") or item["isPack"]:
            continue
        if action == "Remove":
            if state[key].get("managed"):
                continue
            if key == legacy.CLEAN and item["managed"] and not item["removed"]:
                src, _ = backend._export(key, tree=row["tree"], dest=work / ("source-" + token(key)))
                legacy.adopt(components, key, src)
                adopted.add(key)
            else:
                old = retiring_scripts[key] = _previous(key, state, work, log)
                if plan["replacements"] and (not old or not (old / "uninstall.sh").is_file()
                                             or not (old / "install.sh").is_file()):
                    raise StoreError(f"Cannot safely replace {key}. Its installed scripts are missing.")
            continue
        src, _ = backend._export(key, tree=row["tree"], dest=work / ("source-" + token(key)))
        exports[key] = src
        if key in state and state[key].get("managed") and not item["managed"]:
            raise StoreError(f"{key} changed installer type. Uninstall the previous version first.")
        if item["managed"]:
            recipes[key] = json.loads((src / "store.json").read_text())["managed"]
            if key in legacy.PAYLOADS and key in state and not state[key].get("managed"):
                legacy.adopt(components, key, src)
                adopted.add(key)
            elif (key in state and not state[key].get("managed") and
                    (state[key].get("tree") or installed_source(key).exists() or backend._item_cache(key).exists())):
                components.adopt_published_payload(key, _previous(key, state, work, log), recipes[key])
        elif not (src / "install.sh").is_file():
            raise StoreError(f"{key} has no install.sh")
    components.retiring = {row["id"] for row in plan["rows"] if row["action"] == "Remove"}
    components.preflight(recipes, exports)
    backend.install_packages(plan["pacman"], plan["aur"], log, gui)
    if plan["pacman"] or plan["aur"]:
        # Some ABI packages may be the dependencies we have just installed.
        # Never silently switch to a different version of a reviewed runtime.
        system = marketplace.detect_system()
        for key in plan["edges"]:
            item = index[key]
            current = marketplace.abi(item["native"], system)
            if (any(value and current.get(name) != value for name, value in item["abi"].items())
                    or marketplace.compatibility_issues(item, system)):
                raise StoreError(f"System changed while installing packages for {key}. Review the changes again.")
            item["abi"] = current
    for key, recipe in recipes.items():
        log(f"Preparing {index[key]['name']}")
        prepared[key] = builder.prepare(index[key], exports[key], recipe)
    components.validate(prepared, recipes)
    with journal:
        components.pause_units()
        legacy.repair_restore_target(components)
        if legacy.CLEAN in adopted:
            legacy.release_clean(components)
        for row in plan["rows"]:
            key, action = row["id"], row["action"]
            item, previous = index[key], state.get(key, {})
            log(f"── {action} • {item['name']}")
            if action == "Keep":
                if row["independent"]:
                    state[key]["automatic"] = False
                continue
            if action == "Detach":
                previous["dependencies"] = plan["edges"][key]
                previous["optionalDependencies"] = [d for d in previous["optionalDependencies"]
                                                    if d in previous["dependencies"]]
                continue
            saved = installed_source(key)
            if action == "Remove":
                if previous.get("managed") or key in adopted:
                    components.remove(key)
                elif key in retiring_scripts:
                    src = retiring_scripts[key]
                    if src and (src / "uninstall.sh").is_file():
                        _compensate(journal, key, src, "install.sh", log, restart, work)
                        _legacy(key, src, "uninstall.sh", log, restart)
                    else:
                        log("This legacy item has no uninstaller. Its files stay in place.")
                if saved.is_dir():
                    journal.put(saved, None)
                del state[key]
                continue
            if not item["isPack"]:
                src = exports[key]
                if item["managed"]:
                    components.install(key, src, recipes[key], prepared[key], script_env(key, src, restart))
                else:
                    if previous:
                        old = _previous(key, state, work, log)
                        _compensate(journal, key, old, "install.sh", log, restart, work)
                    else:
                        _compensate(journal, key, src, "uninstall.sh", log, restart, work)
                    _legacy(key, src, "install.sh", log, restart)
                journal.put(saved, src)
            state[key] = {
                "tree": item["tree"], "name": item["name"], "version": item["version"],
                "installed": int(time.time()), "kind": item["kind"], "managed": item["managed"],
                "dependencies": plan["edges"][key], "constraints": item["constraints"],
                "optionalDependencies": [d for d in plan["edges"][key] if d in item["optional"]],
                "conflicts": item["conflicts"], "confirmation": item["confirmation"], "abi": item["abi"],
                "automatic": (previous.get("automatic", False) if previous else key not in plan["roots"])
                             and not row["independent"],
            }
        journal.monitor(backend.STATE_FILE)
        backend.save_state(state)
    components.reload_units()
    components.refresh_session()
    if journal.backups.exists():
        log(f"Backups: {journal.backups}")
    log("✓ Changes applied")
    if any(row["abi"] and row["action"] != "Keep" for row in plan["rows"]):
        log("Sign out and back in to reload native plugins.")


def configure(key, values, log):
    with exclusive(backend.DATA_DIR):
        state = backend.load_state()
        src = installed_source(key)
        recipe = json.loads((src / "store.json").read_text())["managed"]
        if not recipe.get("apply") or recipe.get("layout"):
            raise StoreError(f"Cannot configure {key}")
        with Journal(backend.DATA_DIR, log) as journal:
            components = Components(backend.DATA_DIR, backend.CONFIG_FILE.parent, journal, backend._run, state)
            components.pause_units()
            journal.write(backend._custom_file(key), json.dumps(values, indent=2).encode())
            receipt = components.receipts[key]
            components.configure(key, src, recipe, {}, script_env(key, src), receipt, reconfigure=True)
            components.save(key, receipt)
        components.reload_units()
    log("✓ Appearance updated")


def rollback(log):
    with exclusive(backend.DATA_DIR):
        if not Journal(backend.DATA_DIR, log).recover():
            log("No interrupted operation to restore. Use Uninstall to undo installed items.")
