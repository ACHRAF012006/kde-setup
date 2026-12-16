"""Reviewed replacement, ownership handover, and upgrade from the original Full Setup."""
import contextlib
import io
import shutil
import unittest
from unittest.mock import patch

from store import backend, cli, legacy, managed, planner
from store.transaction import Journal, keys
from .support import PROJECT, Sandbox


class ThemeSwitches(Sandbox):
    def test_sha_only_records_use_versions_and_migrate_without_reinstalling_current_scripts(self):
        self.legacy("app/current", version="1.0")
        self.legacy("app/updated", version="1.1")
        self.managed("app/migrated")
        ids = ["app/current", "app/updated", "app/migrated"]
        backend.save_state({key: {"sha": "a" * 40, "version": "1.0"} for key in ids})
        plan = backend.preview(ids)
        self.assertEqual(["Keep", "Update", "Update"], [r["action"] for r in plan["rows"]])
        backend.execute_plan(plan, self.log)
        self.assertTrue(backend.load_state()["app/migrated"]["managed"])
        self.assertFalse(backend.preview(ids)["changes"])

    def pair(self, fail=False):
        old, new = "theme/old", "theme/new"
        self.managed(old, contents="previous", dest="data/active")
        recipe = {"apply": "apply.sh"} if fail else None
        folder = self.managed(new, contents="incoming", dest="data/active", conflicts=[old], recipe=recipe)
        if fail:
            (folder / "apply.sh").write_text("#!/bin/bash\nexit 42\n")
        for name in ("shared", "retired", "mine"):
            self.managed("app/" + name)
        self.install("app/mine")
        self.bundle("setup/old", [old, "app/shared", "app/retired", "app/mine"])
        self.bundle("setup/new", [new, "app/shared"])
        self.install("setup/old")
        return backend.preview(["setup/new"])

    def test_replace_required_owner_and_reuse_shared_component(self):
        original = self.data.parent / "active"
        original.write_text("original user file")
        plan = self.pair()
        self.assertCountEqual(["theme/old", "setup/old"], plan["replacements"])
        self.assertEqual(["setup/old", "app/retired", "theme/old"],
                         [r["id"] for r in plan["rows"] if r["action"] == "Remove"])
        item = self.index()["setup/new"]
        self.assertTrue(item["switchable"])
        self.assertFalse(item["compatible"])
        before = backend.load_state()
        backend.install_packages.reset_mock()
        with self.assertRaisesRegex(backend.StoreError, "approval"):
            backend.execute_plan(plan, self.log, confirmed=True)
        self.assertEqual(before, backend.load_state())
        backend.install_packages.assert_not_called()
        backend.execute_plan(plan, self.log, replace_conflicts=True)
        after = backend.load_state()
        self.assertEqual("incoming", original.read_text())
        self.assertEqual(before["app/shared"], after["app/shared"])
        self.assertEqual({"app/mine", "app/shared", "theme/new", "setup/new"}, set(after))
        self.assertEqual(["setup/new"], self.index()["app/shared"]["themeOwners"])
        self.remove("setup/new")
        self.assertEqual({"app/mine"}, set(backend.load_state()))
        self.assertEqual("original user file", original.read_text())

    def test_failure_restores_outgoing_theme_and_receipts(self):
        plan = self.pair(fail=True)
        before = backend.STATE_FILE.read_bytes()
        receipts = {f.name: f.read_bytes() for f in (self.data / "receipts").glob("*.json")}
        with self.assertRaises(backend.StoreError):
            backend.execute_plan(plan, self.log, replace_conflicts=True)
        self.assertEqual(before, backend.STATE_FILE.read_bytes())
        self.assertEqual("previous", (self.data.parent / "active").read_text())
        self.assertEqual(receipts, {f.name: f.read_bytes() for f in (self.data / "receipts").glob("*.json")})
        self.assertTrue(self.payload("app/retired").is_file())
        self.assertFalse((self.data / "transaction").exists())

    def test_user_edit_blocks_switch_before_build(self):
        plan = self.pair()
        (self.data.parent / "active").write_text("changed")
        backend.install_packages.reset_mock()
        with self.assertRaisesRegex(backend.StoreError, "changed"):
            backend.execute_plan(plan, self.log, replace_conflicts=True)
        backend.install_packages.assert_not_called()
        self.assertIn("setup/old", backend.load_state())

    def test_reverse_conflict_with_optional_component_detaches(self):
        self.managed("app/base")
        self.managed("app/extra", conflicts=["app/other"])
        self.managed("app/other")
        self.bundle("setup/a", ["app/base"], ["app/extra"])
        self.install("setup/a", optional=["app/extra"])
        # Keep working when a publisher removes their branch or declaration.
        shutil.rmtree(self.folder("app/extra"))
        plan = backend.preview(["app/other"])
        self.assertEqual(["app/extra"], plan["replacements"])
        self.assertEqual("Detach", plan["rows"][0]["action"])
        backend.execute_plan(plan, self.log, replace_conflicts=True)
        self.assertEqual(["app/base"], backend.load_state()["setup/a"]["dependencies"])
        self.assertFalse(backend.load_state()["setup/a"]["optionalDependencies"])

    def test_required_by_standalone_app_and_conflicting_selection_are_blocked(self):
        self.managed("app/one")
        self.managed("app/two", conflicts=["app/one"])
        self.managed("app/consumer", requires=["app/one"])
        self.install("app/consumer")
        with self.assertRaisesRegex(backend.StoreError, "used by app/consumer"):
            self.install("app/two", replace_conflicts=True)
        with self.assertRaisesRegex(backend.StoreError, "Choose only one"):
            backend.preview(["app/two", "app/one"], operation="force")
        self.assertIn("app/one", backend.load_state())

    def test_bulk_rejects_removals_and_cli_approval_is_separate(self):
        self.pair()
        for operation in ("bulk", "update-all"):
            with self.assertRaisesRegex(backend.StoreError, "Review replacements"):
                backend.preview(["setup/new"], operation=operation)
        with contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(backend.StoreError, "--replace-conflicts"):
                cli.operation("install", ["setup/new", "--force", "--confirm-layout"])
            cli.operation("install", ["setup/new", "--replace-conflicts"])
        self.assertIn("setup/new", backend.load_state())

    def test_retired_layout_requires_separate_consent_even_during_replacement(self):
        self.managed("layout/a", confirmation="Replace panels")
        self.install("layout/a", confirmed=True)
        self.managed("app/b", conflicts=["layout/a"])
        shutil.rmtree(self.folder("layout/a"))
        with self.assertRaisesRegex(backend.StoreError, "explicit confirmation"):
            self.install("app/b", replace_conflicts=True)
        self.assertIn("layout/a", backend.load_state())
        self.install("app/b", replace_conflicts=True, confirmed=True)
        self.assertEqual({"app/b"}, set(backend.load_state()))

    @unittest.skipUnless(shutil.which("kwriteconfig6"), "KConfig required")
    def test_kconfig_handover_keeps_the_original_preimage(self):
        path = self.config / "colorsrc"
        path.write_text("[Colors]\nMode=original\nProp=keep\n")
        for name in ("a", "b"):
            self.managed("colors/" + name, conflicts=["colors/a"] if name == "b" else [],
                         recipe={"settings": {"colorsrc": {"Colors": {"Mode": name}}}})
        self.install("colors/a")
        self.install("colors/b", replace_conflicts=True)
        self.assertEqual("b", keys(path.read_bytes())["[Colors]\nMode"])
        self.remove("colors/b")
        self.assertEqual("[Colors]\nMode=original\nProp=keep\n", path.read_text())

    def test_legacy_restore_target_changes_only_for_its_retired_global(self):
        target = self.home / ".local/state/kde-setup/previous-look-and-feel"
        target.parent.mkdir(parents=True)
        target.write_text("org.setupstore.liquidglass.dark\n")
        self.managed("global/liquid-glass-dark")
        self.managed("global/liquid-glass-light")
        self.install("global/liquid-glass-light")
        self.remove("global/liquid-glass-light")
        self.assertEqual("org.setupstore.liquidglass.dark\n", target.read_text())
        self.install("global/liquid-glass-dark")
        self.remove("global/liquid-glass-dark")
        self.assertEqual("org.kde.breezedark.desktop\n", target.read_text())
        backups = list((self.data / "backups").glob("*/*-previous-look-and-feel"))
        self.assertEqual(["org.setupstore.liquidglass.dark\n"], [f.read_text() for f in backups])

    def test_verified_clean_v1_adoption_refuses_user_edits(self):
        src = PROJECT / "items/theme/clean"
        folder = "org.achref.cleandark.desktop"
        target = self.data.parent / "plasma/look-and-feel" / folder
        shutil.copytree(src / "look-and-feel" / folder, target)
        components = managed.Components(self.data, self.config, Journal(self.data, self.log), backend._run, {})
        legacy.adopt(components, legacy.CLEAN, src)
        self.assertEqual(1, len(components.receipts[legacy.CLEAN]["files"]))
        (target / "contents/defaults").write_text("local edit")
        with self.assertRaisesRegex(backend.StoreError, "Local changes"):
            legacy.adopt(components, legacy.CLEAN, src)
        self.assertEqual("local edit", (target / "contents/defaults").read_text())

    def test_upgrade_from_manual_full_setup_records_and_separately_installed_assets(self):
        with patch.object(backend, "LOCAL_REPO", str(PROJECT)), patch.object(planner, "missing", return_value=[]):
            old = {"setup/achref": {"kind": "component", "version": "1.3", "tree": "old"},
                   "theme/clean": {"version": "1.1", "tree": "old"},
                   "setup/achref-panels": {"version": "2.0", "tree": "old"},
                   "fx/liquid-glass": {"version": "1.0", "tree": "old", "conflicts": ["setup/achref"]}}
            for key in ("setup/liquid-glass", "icons/whitesur", "global/liquid-glass-dark"):
                old[key] = {"version": "1.0", "kind": "theme-pack" if key.startswith("setup/") else "component"}
            backend.save_state(old)
            items = self.index()
            self.assertTrue(items["setup/achref"]["switchable"])
            self.assertEqual([], items["theme/clean"]["installedDependencies"])
            plan = backend.preview(["setup/achref"], items=list(items.values()))
        self.assertFalse(plan["confirmation"])
        self.assertNotIn("setup/achref-panels", [row["id"] for row in plan["rows"]])
        self.assertCountEqual(["setup/liquid-glass", "icons/whitesur", "global/liquid-glass-dark"],
                              plan["replacements"])
        self.assertIn("fx/liquid-glass", plan["edges"])
        self.assertFalse(set(plan["replacements"]).intersection(plan["edges"]))
