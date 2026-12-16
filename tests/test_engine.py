import json
import shutil
from pathlib import Path
from unittest.mock import patch

from store import backend, engine, managed, marketplace, transaction
from .support import Sandbox

StoreError = marketplace.StoreError


class EngineTests(Sandbox):
    def test_update_all_retires_removed_dependency_even_if_it_changed(self):
        self.managed("app/core")
        self.managed("app/old")
        self.bundle("setup/demo", ["app/core", "app/old"])
        self.install("setup/demo")
        self.managed("app/old", contents="version 2", version="2.0")
        self.bundle("setup/demo", ["app/core"], version="2.0")
        plan = backend.preview(["app/old", "setup/demo"], operation="update-all")
        self.assertEqual(["setup/demo"], plan["roots"])
        self.assertIn(("app/old", "Remove"), [(r["id"], r["action"]) for r in plan["rows"]])
        backend.execute_plan(plan, self.log)
        self.assertFalse(self.payload("app/old").exists())

    def test_update_all_still_updates_shared_child_needed_by_another_app(self):
        self.managed("app/core")
        self.managed("app/child")
        self.managed("app/owner", requires=["app/child"])
        self.bundle("setup/demo", ["app/core", "app/child"])
        self.install("setup/demo")
        self.install("app/owner")
        self.managed("app/child", contents="version 2", version="2.0")
        self.bundle("setup/demo", ["app/core"], version="2.0")
        plan = backend.preview(["app/child", "setup/demo"], operation="update-all")
        backend.execute_plan(plan, self.log)
        self.assertEqual("version 2", self.payload("app/child").read_text())
        self.assertEqual(["app/owner"], self.index()["app/child"]["usedBy"])

    def test_explicit_optional_removal_updates_each_affected_theme(self):
        self.managed("app/core")
        self.managed("icons/extra")
        for name in ("setup/one", "setup/two"):
            self.bundle(name, ["app/core"], ["icons/extra"])
            self.install(name, optional=["icons/extra"])
        plan = backend.preview(["icons/extra"], operation="remove")
        self.assertEqual([("setup/one", "Detach"), ("setup/two", "Detach"), ("icons/extra", "Remove")],
                         [(r["id"], r["action"]) for r in plan["rows"]])
        backend.execute_plan(plan, self.log)
        for name in ("setup/one", "setup/two"):
            self.assertEqual([], self.index()[name]["selectedOptional"])
            self.assertEqual(0, backend.preview([name])["changes"])
        with self.assertRaisesRegex(StoreError, "used by"):
            self.remove("app/core")

    def test_optional_removal_blocked_by_another_themes_required_edge(self):
        self.managed("app/core")
        self.managed("icons/extra")
        self.bundle("setup/one", ["app/core"], ["icons/extra"])
        self.bundle("setup/two", ["icons/extra"])
        self.install("setup/one", optional=["icons/extra"])
        self.install("setup/two")
        with self.assertRaisesRegex(StoreError, "used by setup/two"):
            self.remove("icons/extra")
        self.assertEqual(["icons/extra"], self.index()["setup/one"]["selectedOptional"])

    def test_single_install_reinstall_and_removal(self):
        self.legacy("app/demo")
        self.install("app/demo")
        self.install("app/demo")
        self.assertEqual(["install"], (self.home / "operations").read_text().splitlines())
        self.install("app/demo", reinstall=True)
        self.remove("app/demo")
        self.assertEqual(["install", "install", "remove"], (self.home / "operations").read_text().splitlines())
        self.assertEqual({}, backend.load_state())

    def test_chain_selection_and_uninstall(self):
        self.managed("app/a")
        self.managed("widget/b", requires=["app/a"])
        self.managed("icons/test")
        self.bundle("setup/first", ["app/a", "widget/b"], ["icons/test"])
        self.install("setup/first")
        self.assertFalse(self.payload("icons/test").exists())
        self.assertEqual(3, len(backend.load_state()))
        self.install("setup/first", optional=["icons/test"])
        self.assertTrue(self.payload("icons/test").is_file())
        self.assertEqual(["icons/test"], self.index()["setup/first"]["selectedOptional"])
        self.assertEqual(0, backend.preview(["setup/first"])["changes"])
        self.install("setup/first", optional=[])
        self.assertFalse(self.payload("icons/test").exists())
        self.remove("setup/first")
        self.assertFalse(self.payload("app/a").exists())
        self.assertEqual({}, backend.load_state())

    def test_shared_component_and_transitive_ownership(self):
        self.managed("app/core")
        self.managed("app/ui", requires=["app/core"])
        self.bundle("setup/one", ["app/ui"])
        self.bundle("setup/two", ["app/core"])
        self.install("setup/one")
        self.install("setup/two")
        self.assertEqual(["setup/one", "setup/two"], self.index()["app/core"]["themes"])
        with self.assertRaisesRegex(StoreError, "used by"):
            self.remove("app/core")
        review = backend.preview(["setup/one"], operation="remove")
        self.assertIn(("app/core", "Keep"), [(r["id"], r["action"]) for r in review["rows"]])
        backend.execute_plan(review, self.log)
        self.assertTrue(self.payload("app/core").exists())
        self.assertFalse(self.payload("app/ui").exists())
        self.remove("setup/two")
        self.assertEqual({}, backend.load_state())

    def test_prior_install_and_independent_selections_survive(self):
        for key in ("app/a", "app/b", "app/c"):
            self.managed(key)
        self.bundle("setup/one", ["app/a", "app/b", "app/c"])
        self.install("app/a")
        self.install("setup/one")
        selection = backend.preview(["app/b"], operation="selected")
        self.assertEqual(1, selection["changes"])
        self.assertEqual("Keep", selection["rows"][0]["action"])
        backend.execute_plan(selection, self.log)
        self.remove("setup/one")
        self.assertEqual({"app/a", "app/b"}, set(backend.load_state()))

    def test_theme_only_updates_modified_components(self):
        self.managed("app/core")
        self.legacy("app/other")
        self.bundle("setup/test", ["app/core", "app/other"])
        self.install("setup/test")
        original = backend.load_state()
        self.managed("app/core", version="1.1", contents="v2")
        self.assertTrue(self.index()["setup/test"]["updateAvailable"])
        plan = backend.preview(["setup/test"], operation="update")
        self.assertEqual(1, plan["changes"])
        backend.execute_plan(plan, self.log)
        self.assertEqual("v2", self.payload("app/core").read_text())
        self.assertEqual("install\n", (self.home / "operations").read_text())
        self.assertEqual(original["setup/test"], backend.load_state()["setup/test"])
        self.assertFalse(self.index()["setup/test"]["updateAvailable"])
        self.assertTrue(backend.load_state()["app/core"]["automatic"])
        self.managed("app/core", version="1.2", contents="v3")
        backend.execute_plan(backend.preview(["app/core"], operation="update"), self.log)
        self.assertEqual("v3", self.payload("app/core").read_text())
        self.assertFalse(self.index()["setup/test"]["updateAvailable"])

    def test_theme_version_drops_only_unused_automatic_components(self):
        self.managed("app/old")
        self.managed("app/new")
        self.managed("app/favorite")
        self.bundle("setup/t", ["app/old", "app/favorite"])
        self.install("app/favorite")
        self.install("setup/t")
        self.bundle("setup/t", ["app/new"], version="2.0")
        plan = backend.preview(["setup/t"], operation="update")
        self.assertIn(("app/old", "Remove"), [(r["id"], r["action"]) for r in plan["rows"]])
        backend.execute_plan(plan, self.log)
        self.assertEqual({"app/favorite", "app/new", "setup/t"}, set(backend.load_state()))
        self.assertFalse(self.payload("app/old").exists())

    def test_missing_item_and_cycle_do_not_start_scripts(self):
        self.legacy("app/base")
        self.bundle("setup/t", ["app/base", "app/missing"])
        with self.assertRaisesRegex(StoreError, "Missing"):
            self.install("setup/t")
        self.legacy("app/missing", requires=["setup/t"])
        with self.assertRaisesRegex(StoreError, "Circular"):
            self.install("setup/t")
        self.assertFalse((self.home / "operations").exists())

    def test_abort_changed_review(self):
        self.managed("app/main")
        plan = backend.preview(["app/main"])
        self.managed("app/main", contents="changed")
        with self.assertRaisesRegex(StoreError, "Review"):
            backend.execute_plan(plan, self.log)
        self.assertFalse(self.payload("app/main").exists())

    def test_deleted_publisher_still_uses_installed_uninstaller(self):
        folder = self.legacy("app/old")
        self.install("app/old")
        shutil.rmtree(folder)
        self.managed("app/still-listed")
        self.assertTrue(self.index()["app/old"]["removed"])
        self.remove("app/old")
        self.assertEqual(["install", "remove"], (self.home / "operations").read_text().splitlines())

    def test_old_records_keep_manual_ownership(self):
        self.legacy("app/old")
        self.legacy("setup/old", requires=["app/old"])
        backend.save_state({key: {"tree": i["tree"], "version": "1.0", "installed": 1}
                            for key, i in self.index().items()})
        self.assertEqual(["setup/old"], self.index()["app/old"]["usedBy"])
        self.remove("setup/old")
        self.assertEqual({"app/old"}, set(backend.load_state()))

    def test_legacy_customization_and_failure_keeps_saved_values(self):
        folder = self.legacy("app/test", customize=[{"key": "tone", "type": "text"}])
        script = folder / "configure.sh"
        script.write_text('#!/bin/bash\ncat "$1" > "$HOME/applied"\n')
        self.install("app/test")
        backend.apply_custom("app/test", {"tone": "dark"}, self.log)
        self.assertEqual({"tone": "dark"}, json.loads((self.home / "applied").read_text()))
        script.write_text("#!/bin/bash\nexit 1\n")
        with self.assertRaises(StoreError):
            backend.apply_custom("app/test", {"tone": "light"}, self.log)
        self.assertEqual({"tone": "dark"}, backend.custom_values("app/test"))

    def test_bulk_continues_after_failure(self):
        self.legacy("app/error", install="exit 4", uninstall=None)
        self.legacy("app/good")
        with self.assertRaisesRegex(StoreError, "1 of 2 failed"):
            backend.install_all(["app/error", "app/good"], self.log)
        self.assertEqual({"app/good"}, set(backend.load_state()))

    def test_force_does_not_override_software(self):
        self.legacy("app/radio", hardware=["bluetooth"])
        with self.assertRaisesRegex(StoreError, "Bluetooth"):
            self.install("app/radio")
        self.install("app/radio", force=True)
        self.legacy("app/wrong", compatibility={"sessions": ["x11"]})
        with self.assertRaisesRegex(StoreError, "x11"):
            self.install("app/wrong", force=True)

    def test_state_corruption_is_never_silently_reset(self):
        backend.STATE_FILE.write_text("invalid json")
        with self.assertRaisesRegex(StoreError, "Could not read"):
            backend.load_state()
        self.assertEqual("invalid json", backend.STATE_FILE.read_text())


class SafetyTests(Sandbox):
    def test_receipt_and_repeated_update_restore_original(self):
        original = self.config / "prior"
        original.write_text("my previous settings")
        self.managed("app/a", dest="config/prior")
        self.install("app/a")
        receipt = managed.receipt_file(self.data, "app/a")
        entry = json.loads(receipt.read_text())["files"]["config/prior"]
        self.assertEqual(["."], entry["members"])
        self.assertEqual("my previous settings", Path(entry["backup"]).read_text())
        self.managed("app/a", dest="config/prior", version="2", contents="v2")
        self.install("app/a")
        self.assertEqual("v2", original.read_text())
        self.remove("app/a")
        self.assertEqual("my previous settings", original.read_text())
        self.assertFalse(receipt.exists())

    def test_unmanaged_folder_and_user_modified_payload(self):
        base = self.data.parent / "test/app/a"
        base.mkdir(parents=True)
        (base / "mine").write_text("keep")
        self.managed("app/a")
        with self.assertRaisesRegex(StoreError, "Unmanaged folder"):
            self.install("app/a")
        self.assertEqual("keep", (base / "mine").read_text())
        shutil.rmtree(base)
        self.install("app/a")
        base.write_text("user changed")
        with self.assertRaisesRegex(StoreError, "Files have changed"):
            self.remove("app/a")
        self.assertEqual("user changed", base.read_text())
        self.assertIn("app/a", backend.load_state())

    def test_no_overlapping_path_ownership(self):
        self.managed("app/a", dest="data/path")
        self.managed("app/b", dest="data/path")
        self.bundle("setup/pack", ["app/a", "app/b"])
        with self.assertRaisesRegex(StoreError, "ownership conflict"):
            self.install("setup/pack")
        self.assertFalse((self.data.parent / "path").exists())
        self.install("app/a")
        self.managed("app/b", dest="data/path/child")
        with self.assertRaisesRegex(StoreError, "ownership conflict"):
            self.install("app/b")

    def test_no_symlink_or_parent_traversal(self):
        self.config.joinpath("elsewhere").symlink_to(self.root, target_is_directory=True)
        for dest in ("config/elsewhere/other", "data/../escape", "data/setup-store/installed.json", "system/lib"):
            self.managed("app/a", dest=dest)
            with self.subTest(dest=dest), self.assertRaises(StoreError):
                self.install("app/a")
        self.assertFalse((self.root / "other").exists())

    def test_mixed_legacy_and_managed_rollback(self):
        original = self.config / "prior"
        original.write_text("mine")
        self.managed("app/a", dest="config/prior")
        self.legacy("app/b", install='touch "$HOME/test"', uninstall='rm -f "$HOME/test"')
        self.legacy("app/c", install="exit 6")
        self.bundle("setup/one", ["app/a", "app/b", "app/c"])
        with self.assertRaisesRegex(StoreError, "Command failed"):
            self.install("setup/one")
        self.assertFalse((self.home / "test").exists())
        self.assertEqual("mine", original.read_text())
        self.assertEqual({}, backend.load_state())
        self.assertFalse(managed.receipt_file(self.data, "app/a").exists())

    def test_failed_update_restores_previous_build_and_record(self):
        self.managed("app/a")
        self.install("app/a")
        state = backend.load_state()
        folder = self.managed("app/a", version="2", contents="new", recipe={"apply": "bad.sh", "watch": ["unrelated"]})
        (folder / "bad.sh").write_text('#!/bin/bash\necho changed > "$HOME/.config/unrelated"\nexit 8\n')
        with self.assertRaisesRegex(StoreError, "failed"):
            self.install("app/a")
        self.assertEqual("v1", self.payload("app/a").read_text())
        self.assertEqual(state, backend.load_state())
        self.assertFalse((self.config / "unrelated").exists())

    def test_failed_state_save_recovers_content(self):
        self.managed("app/a")
        with patch.object(backend, "save_state", side_effect=OSError("full disk")):
            with self.assertRaisesRegex(OSError, "full disk"):
                self.install("app/a")
        self.assertFalse(self.payload("app/a").exists())
        self.assertEqual({}, backend.load_state())

    def test_interrupted_journal_and_exclusive_lock(self):
        path = self.config / "data"
        path.write_bytes(b"old")
        tx = transaction.Journal(self.data, self.log)
        tx.__enter__()
        tx.write(path, b"new")
        tx.write(self.config / "scratch", b"test")
        with self.assertRaisesRegex(StoreError, "interrupted"):
            with transaction.Journal(self.data, self.log):
                pass
        engine.rollback(self.log)
        self.assertEqual(b"old", path.read_bytes())
        self.assertFalse((self.config / "scratch").exists())
        with transaction.exclusive(self.data), self.assertRaisesRegex(StoreError, "Another"):
            engine.rollback(self.log)

    def test_all_files_and_internal_links_in_receipt(self):
        folder = self.managed("app/a", recipe={"files": {"item/assets": "data/demo"}})
        (folder / "assets/sub").mkdir(parents=True)
        (folder / "assets/sub/one").write_text("already in my own tree")
        (folder / "assets/alias").symlink_to("sub/one")
        self.install("app/a")
        receipt = json.loads(managed.receipt_file(self.data, "app/a").read_text())
        self.assertCountEqual(["alias", "sub/one"], receipt["files"]["data/demo"]["members"])
        self.remove("app/a")
        self.assertFalse((self.data.parent / "demo").exists())
