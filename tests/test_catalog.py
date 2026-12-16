"""Validate the working catalog, package boundaries and release preview."""
import json
import os
import shutil
import subprocess
import sys
import unittest
from unittest.mock import patch

from store import backend, marketplace, planner
from .support import PROJECT, Sandbox


class CatalogTests(Sandbox):
    def test_clean_references_real_independent_components(self):
        with patch.object(backend, "LOCAL_REPO", str(PROJECT)):
            items = backend.catalog(hw={"laptop": True, "bluetooth": True})
        self.assertFalse([(i["id"], i["invalid"]) for i in items if i.get("invalid")])
        index = {i["id"]: i for i in items}
        key = "setup/achref"
        theme = index[key]
        self.assertTrue(theme["isPack"])
        self.assertEqual(10, len(theme["requires"]))
        self.assertEqual(8, len(theme["optional"]))
        self.assertIn("integration/clean-desktop", theme["requires"])
        self.assertIn("setup/achref-panels", theme["optional"])
        self.assertEqual({"light", "dark"}, set(theme["modes"]))
        self.assertEqual(theme["previews"][:2], index["theme/clean"]["previews"][:2])
        self.assertFalse(set(theme["conflicts"]) & set(index))
        self.assertNotIn("setup/liquid-glass", index)
        members = set(theme["requires"] + theme["optional"])
        for component in members:
            with self.subTest(component=component):
                entry = index[component]
                self.assertFalse(entry["isPack"])
                if component in theme["requires"]:
                    self.assertTrue(entry["managed"])
                self.assertIn(key, entry["includedIn"])
                order, _ = marketplace.resolve(index, [component], {}, {}, publishing=True, check_system=False)
                self.assertNotIn(key, order)
                self.assertTrue(set(order).issubset(members))
        with patch.object(planner, "missing", return_value=[]):
            default = backend.preview([key], items=items)
            full = backend.preview([key], {key: theme["optional"]}, items=items)
        self.assertFalse(default["confirmation"])
        self.assertNotIn("setup/achref-panels", default["edges"])
        self.assertEqual(11, default["changes"])
        self.assertEqual(members | {key}, set(full["edges"]))
        self.assertEqual(19, full["changes"])
        self.assertFalse(full["aur"])
        self.assertEqual(8, sum(row["optional"] for row in full["rows"]))

    def test_offline_catalog_uses_last_snapshot(self):
        self.managed("app/demo")
        first = self.index()["app/demo"]
        # A broken local preview must fail visibly. Simulate the remote catalog
        # offline with our snapshot representing the most recent fetched main.
        with patch.object(backend, "LOCAL_REPO", ""), \
             patch.object(backend, "_mirror_ref", return_value="refs/setup-store/preview"), \
             patch.object(backend, "sync_mirror", side_effect=backend.StoreError("offline")):
            entry = self.index()["app/demo"]
            self.assertTrue(entry["offline"])
            self.assertEqual(first["tree"], entry["tree"])
            plan = backend.preview(["app/demo"])
            self.assertTrue(any("offline" in warning for warning in plan["warnings"]))

    def test_removed_branch_keeps_installed_managed_item_removable(self):
        self.managed("app/gone")
        self.install("app/gone")
        shutil.rmtree(self.folder("app/gone"))
        self.managed("app/other")
        gone = self.index()["app/gone"]
        self.assertTrue(gone["installed"] and gone["removed"])
        self.remove("app/gone")
        self.assertFalse(self.payload("app/gone").exists())

    def test_snapshot_of_uncommitted_directory_without_main_and_without_git(self):
        item = self.managed("widget/test")
        def preview():
            output = subprocess.check_output(
                [sys.executable, "-m", "store", "preview", "widget/test", "--json"],
                cwd=PROJECT, text=True, env={**os.environ, "PYTHONDONTWRITEBYTECODE": "1"})
            return json.loads(output)["rows"][0]
        before = preview()
        (item / "unpublished.txt").write_text("changed")
        after = preview()
        self.assertEqual("Install", after["action"])
        self.assertNotEqual(before["tree"], after["tree"])
        self.assertFalse((self.checkout / ".git").exists())
        self.assertFalse(backend.STATE_FILE.exists())

    def test_malformed_item_does_not_hide_neighbors(self):
        self.managed("widget/good")
        bad = self.item("widget/bad")
        (bad / "store.json").write_text("[]")
        self.assertTrue(self.index()["widget/good"]["compatible"])
        with self.assertRaisesRegex(backend.StoreError, "Invalid store.json"):
            backend.preview(["widget/bad"])

    def test_layout_cancel_even_when_called_directly(self):
        folder = self.item("layout/explicit", managed={"layout": "layout.js"})
        (folder / "layout.js").write_text("throw new Error('test')")
        review = backend.preview(["layout/explicit"], operation="force")
        with self.assertRaisesRegex(backend.StoreError, "explicit confirmation"):
            backend.execute_plan(review, self.log)
        backend.install_packages.assert_not_called()
        self.assertFalse(backend.STATE_FILE.exists())


class PackageTests(unittest.TestCase):
    def test_only_missing_declared_packages_use_pacman(self):
        with patch.object(backend.shutil, "which", return_value="/usr/bin/pacman"), \
             patch.object(backend, "_missing", side_effect=lambda names: [n for n in names if n == "ninja"]), \
             patch.object(backend, "_run") as run:
            for gui, helper in ((False, "sudo"), (True, "pkexec")):
                run.reset_mock()
                backend.install_packages(["kwin", "ninja"], [], print, gui)
                run.assert_called_once_with([helper, "/usr/bin/pacman", "-S", "--needed", "--noconfirm", "--", "ninja"], print)
            run.reset_mock()
            backend.install_packages(["kwin"], [], print, True)
            run.assert_not_called()
            with self.assertRaises(backend.StoreError):
                backend.install_packages(["--root"], [], print, False)
            run.assert_not_called()

    def test_aur_package_detects_missing_helper(self):
        with patch.object(backend.shutil, "which", side_effect=lambda name: "/usr/bin/pacman" if name == "pacman" else None), \
             patch.object(backend, "_missing", side_effect=lambda names: list(names)), patch.object(backend, "_run") as run:
            with self.assertRaisesRegex(backend.StoreError, "AUR helper"):
                backend.install_packages([], ["third-party"], print, True)
            run.assert_not_called()

    @unittest.skipUnless(shutil.which("pacman"), "Arch sync database required")
    def test_clean_package_names_against_arch_databases(self):
        result = subprocess.run(["pacman", "-Sl", "core", "extra"], capture_output=True, text=True)
        if result.returncode or not result.stdout:
            self.skipTest("No local Arch core and extra sync databases")
        known = {line.split()[1] for line in result.stdout.splitlines()}
        base = PROJECT / "items"
        theme = marketplace.metadata(json.loads((base / "setup/achref/store.json").read_text()),
                                     "setup/achref")
        for key in theme["requires"] + theme["optional"]:
            manifest = json.loads((base / key / "store.json").read_text())
            packages = manifest.get("packages", {})
            self.assertFalse(set(packages.get("aur", [])) - {"darkly"}, key)
            self.assertFalse(set(packages.get("pacman", [])) - known, key)
