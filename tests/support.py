"""Isolated test profiles. No live session, package installations or Git publication."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from store import backend, marketplace

PROJECT = Path(__file__).resolve().parents[1]
SYSTEM = {
    "distribution": "cachyos", "like": ["arch"], "session": "wayland", "plasma": "6.8.4",
    "kwin": "6.8.4", "kwinHeaders": "6.8.4", "renderer": "OpenGL ES", "packages": {
        "kwin": "6.8.4-1.1", "qt6-base": "6.12.1-1", "qt6-declarative": "6.12.1-1",
        "plasma-desktop": "6.8.4-1.1", "plasma-workspace": "6.8.4-1.1", "libplasma": "6.8.4-1.1",
    }
}


def node(key, *, version="1.0", **fields):
    return {**marketplace.metadata(fields, key), "id": key, "name": key, "tree": "current", "version": version,
            "installed": False, "updateAvailable": False, "offline": False, "removed": False,
            "selectedOptional": [], "softwareIssues": [], "hardwareIssues": []}


def pack(key, required, **options):
    return node(key, kind="theme-pack", requires=required, **options)


def catalog(*items):
    return {i["id"]: i for i in items}


def enrich(index, state=None, hardware=None, system=None):
    state = state or {}
    for key, item in index.items():
        item["installed"] = key in state
        item["updateAvailable"] = state.get(key, {}).get("tree", item["tree"]) != item["tree"]
    marketplace.enrich(list(index.values()), state, hardware or {}, system or SYSTEM)
    return list(index.values())


class Sandbox(unittest.TestCase):
    def start(self, context):
        value = context.start()
        self.addCleanup(context.stop)
        return value

    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="setup-store-test-")
        self.addCleanup(tmp.cleanup)
        root = self.root = Path(tmp.name)
        self.home = root / "home"
        self.checkout = root / "test-catalog"
        self.data = self.home / ".local/share/setup-store"
        self.config = self.home / ".config"
        self.cache = self.home / ".cache/setup-store"
        self.runtime = root / "run"
        for path in (self.data, self.config, self.runtime, self.cache, self.checkout / "items"):
            path.mkdir(mode=0o700, parents=True)
        self.start(patch.dict(os.environ, {
            "HOME": str(self.home), "XDG_SESSION_TYPE": "wayland", "XDG_RUNTIME_DIR": str(self.runtime),
            "XDG_CONFIG_HOME": str(self.config), "XDG_DATA_HOME": str(self.data.parent),
            "XDG_CACHE_HOME": str(self.cache.parent), "XDG_CONFIG_DIRS": str(self.config / "defaults"),
            "DBUS_SESSION_BUS_ADDRESS": f"unix:path={root}/no-session-bus",
            "DBUS_SYSTEM_BUS_ADDRESS": f"unix:path={root}/no-system-bus",
            "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "LANG": "C.UTF-8",
            "PATH": os.environ["PATH"], "GIT_CONFIG_NOSYSTEM": "1",
            "SETUP_STORE_LOCAL_REPO": str(self.checkout),
        }, clear=True))
        self.start(patch.multiple(backend, HOME=self.home, CONFIG_FILE=self.config / "setup-store.json",
                                  DATA_DIR=self.data, STATE_FILE=self.data / "installed.json",
                                  CUSTOM_DIR=self.data / "custom", CACHE_DIR=self.cache,
                                  MIRROR=self.cache / "mirror.git", LOCAL_REPO=str(self.checkout),
                                  WORK=self.data / "work"))
        # Write private Git tree objects from fixtures. No commit or remote is needed.
        subprocess.run(["git", "init", "--bare", "-q", str(backend.MIRROR)], check=True)
        self.start(patch.object(backend, "_sync_mirror", side_effect=backend._snapshot_checkout))
        self.start(patch.object(backend, "_refs", return_value=[("main", "")]))
        self.start(patch.object(backend, "detect_hardware", return_value={}))
        self.start(patch.object(marketplace, "detect_system", return_value=SYSTEM))
        self.start(patch.object(backend, "install_packages", side_effect=self.no_packages))
        self.messages = []
        self.log = self.messages.append

    def no_packages(self, pacman, aur, log, gui):
        self.assertEqual([], pacman + aur, "Test attempted a system package change")

    def folder(self, key):
        return self.checkout / "items" / key

    def item(self, key, **fields):
        path = self.folder(key)
        path.mkdir(parents=True, exist_ok=True)
        manifest = {"name": key, "version": "1.0", **fields}
        (path / "store.json").write_text(json.dumps(manifest))
        return path

    def legacy(self, key, *, install='echo install >> "$HOME/operations"',
               uninstall='echo remove >> "$HOME/operations"', **fields):
        folder = self.item(key, **fields)
        for script, body in (("install", install), ("uninstall", uninstall)):
            if body is not None:
                (folder / (script + ".sh")).write_text("#!/usr/bin/env bash\nset -eu\n" + body + "\n")
        return folder

    def managed(self, key, *, dest=None, contents="v1", recipe=None, **fields):
        dest = dest or "data/test/" + key
        files = {"item/payload": dest}
        folder = self.item(key, managed={"files": files, **(recipe or {})}, **fields)
        (folder / "payload").write_text(contents)
        return folder

    def bundle(self, key, required, options=(), **fields):
        return self.item(key, kind="theme-pack", requires=required, optional=list(options), **fields)

    def install(self, key, **kwargs):
        backend.install(key, self.log, **kwargs)

    def remove(self, key, **kwargs):
        backend.uninstall(key, self.log, **kwargs)

    def index(self):
        return catalog(*backend.catalog())

    def payload(self, key):
        return self.data.parent / "test" / key
