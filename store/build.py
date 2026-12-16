"""Prepare component artifacts without modifying the desktop or using elevation."""
from __future__ import annotations

import json
import os
import re
import shlex
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path

from .marketplace import StoreError, abi, detect_system, validate_settings


def relative(value: str) -> Path:
    path = Path(value)
    if not path.parts or path.is_absolute() or ".." in path.parts:
        raise StoreError(f"Unsafe component path {value!r}")
    return path


def native_outputs(native: str) -> dict[str, str]:
    """Describe all native output paths for both preflight and staged builds."""
    paths = {"plugins": f"data/setup-store/native/{native}",
             "loader": f"config/plasma-workspace/env/setup-store-{native}.sh"}
    if native == "dock":
        paths["applet"] = "data/plasma/plasmoids/org.liquidglass.icontasks"
    return paths


class Builder:
    """A single build area per transaction. Shared source revisions are unpacked once."""

    def __init__(self, work: Path, cache: Path, run, log, components=()):
        self.work, self.cache, self.run, self.log = work, cache, run, log
        self.sources = {}
        self.components = sorted(components)

    def source(self, spec: dict) -> Path:
        repo, revision = spec["repo"], spec["commit"]
        if not re.fullmatch(r"[\w.-]+/[\w.-]+", repo) or not re.fullmatch("[0-9a-f]{40}", revision):
            raise StoreError("Upstream sources require a GitHub repository and full commit hash.")
        if revision in self.sources:
            return self.sources[revision]
        # Keep Git objects, never reuse a writable source or CMake build directory.
        mirror = self.cache / "sources" / (revision + ".git")
        if not (mirror / "HEAD").exists():
            mirror.parent.mkdir(parents=True, exist_ok=True)
            self.run(["git", "init", "--quiet", "--bare", str(mirror)], self.log)
        git = ["git", "--git-dir", str(mirror)]
        if subprocess.run([*git, "cat-file", "-e", revision + "^{commit}"], capture_output=True).returncode:
            url = f"https://github.com/{repo}.git"
            self.log(f"Fetching {repo} at {revision}")
            self.run([*git, "-c", "fetch.fsckObjects=true", "-c", "http.lowSpeedTime=45",
                      "-c", "http.lowSpeedLimit=1024", "fetch", "--quiet", "--depth=1", url, revision],
                     self.log, env={**os.environ, "GIT_TERMINAL_PROMPT": "0"})
        target = self.work / revision
        target.mkdir()
        with tempfile.TemporaryFile() as archive:
            subprocess.run([*git, "archive", revision], stdout=archive, check=True)
            archive.seek(0)
            with tarfile.open(fileobj=archive) as tar:
                tar.extractall(target, filter="data")
        self.sources[revision] = target
        return target

    def prepare(self, item: dict, src: Path, recipe: dict) -> tuple[dict[str, Path], dict]:
        """Map logical install paths to staged files. No recipe may select a system destination."""
        work = Path(tempfile.mkdtemp(dir=self.work))
        stage = work / "stage"
        stage.mkdir()
        roots = {"item": src, "stage": stage}
        env = {**os.environ, "STORE_STAGE": str(stage), "STORE_ITEM_DIR": str(src),
               "STORE_COMPONENTS": json.dumps(self.components)}
        for alias, spec in recipe.get("sources", {}).items():
            if alias in roots or not re.fullmatch("[a-z]+", alias):
                raise StoreError("Invalid source alias")
            roots[alias] = self.source(spec)
            env["STORE_SOURCE_" + alias.upper()] = str(roots[alias])

        def locate(key):
            path = relative(key)
            if path.parts[0] not in roots:
                raise StoreError(f"Invalid component source {key}")
            base = roots[path.parts[0]]
            result = base.joinpath(*path.parts[1:])
            if not result.exists() or result.is_symlink() or not result.resolve().is_relative_to(base.resolve()):
                raise StoreError(f"Missing or invalid component source {key}")
            return result

        if recipe.get("prepare"):
            script = locate("item/" + recipe["prepare"])
            self.run(["bash", str(script)], self.log, cwd=src, env=env)
        files = {dest: locate(source) for source, dest in recipe.get("files", {}).items()}
        if recipe.get("native"):
            files.update(self.compile(item, locate(recipe["project"]), work))
        settings = stage / "settings.json"
        extra = json.loads(settings.read_text()) if settings.is_file() else {}
        validate_settings(extra)
        return files, extra

    def compile(self, item, project, work):
        native, versions = item["native"], item["abi"]
        if native not in {"menu", "effect", "dock", "shape"} or not versions or not all(versions.values()):
            raise StoreError("Missing native build packages. Refresh after completing the system upgrade.")
        build, dest = work / "build", work / "prefix"
        args = ["cmake", "-S", str(project), "-B", str(build), "-G", "Ninja",
                "-DCMAKE_BUILD_TYPE=Release", "-DCMAKE_INSTALL_PREFIX=/usr"]
        if native == "menu":
            args.append("-DMENU_STYLE_PLUGIN_DIR=/usr/lib/qt6/plugins/styles")
        self.run(args, self.log)
        self.run(["cmake", "--build", str(build), "--parallel", str(min(4, os.cpu_count() or 1))], self.log)
        self.run(["cmake", "--install", str(build)], self.log, env={**os.environ, "DESTDIR": str(dest)})
        qt = dest / "usr/lib/qt6"
        if native == "effect":
            plugin = qt / "plugins/kwin/effects/plugins/better_blur_dx_local.so"
            info = subprocess.check_output(["/usr/lib/qt6/bin/qtplugininfo", str(plugin)], text=True)
            version = versions["kwin"].split("-")[0].split(":")[-1]
            if f'IID "org.kde.kwin.EffectPluginFactory{version}"' not in info:
                raise StoreError(f"Refusing an effect built for a different KWin version (expected {version}).")
        if abi(native, detect_system()) != versions:
            raise StoreError("Native packages changed during the build. Refresh and rebuild.")
        if not list(qt.rglob("*.so")):
            raise StoreError("The build did not produce a Qt 6 plugin.")
        for plugin in qt.rglob("*.so"):
            check = subprocess.run(["ldd", "-r", str(plugin)], text=True, capture_output=True)
            if check.returncode or re.search("not found|undefined symbol", check.stdout + check.stderr):
                raise StoreError(f"Unresolved library dependencies in {plugin.name}: {check.stdout}{check.stderr}")
        # Plasma sources these fragments before starting KWin and the session bus services.
        # Keep Qt's system paths and any existing application paths. Never write /usr.
        paths = native_outputs(native)
        directory = paths["plugins"].removeprefix("data/")
        script = work / "environment.sh"
        script.write_text(environment_script(native, directory, versions))
        files = {paths["plugins"]: qt, paths["loader"]: script}
        if native == "dock":
            files[paths["applet"]] = dest / "usr/share" / paths["applet"].removeprefix("data/")
        return files


def environment_script(native, directory, versions):
    """The environment loader uses /bin/sh even if the interactive shell is Fish."""
    packages = " ".join(versions)
    expected = shlex.quote("\n".join(f"{key} {value}" for key, value in versions.items()))
    variable, folder = ("QML_IMPORT_PATH", "qml") if native == "shape" else ("QT_PLUGIN_PATH", "plugins")
    return f'''#!/bin/sh
# Setup Store • {native}. Skip stale binaries before Plasma starts.
_store_plugin="${{XDG_DATA_HOME:-$HOME/.local/share}}/{directory}/{folder}"
_store_pending="${{{variable}:-}}"
_store_paths=
while [ -n "$_store_pending" ]; do
    _store_first="${{_store_pending%%:*}}"
    if [ -n "$_store_first" ] && [ "$_store_first" != "$_store_plugin" ]; then
        _store_paths="${{_store_paths:+$_store_paths:}}$_store_first"
    fi
    case "$_store_pending" in
        *:*) _store_pending="${{_store_pending#*:}}" ;;
        *) break ;;
    esac
done
if [ -d "$_store_plugin" ] && [ "$(LC_ALL=C /usr/bin/pacman -Q {packages} 2>/dev/null)" = {expected} ]; then
    _store_paths="${{_store_paths:+$_store_paths:}}$_store_plugin"
fi
if [ -n "$_store_paths" ]; then export {variable}="$_store_paths"; else unset {variable}; fi
unset _store_plugin _store_pending _store_paths _store_first
'''
