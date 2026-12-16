import json
import os
import shutil
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

from store import backend, build, managed, panels, transaction, wallpaper
from store.marketplace import StoreError
from .support import Sandbox


class RecipeChecks(Sandbox):
    def test_missing_inputs_before_elevation(self):
        folder = self.managed("app/missing", recipe={"prepare": "stage.sh"}, packages={"pacman": ["cmake"]})
        with self.assertRaisesRegex(StoreError, "Missing prepare"):
            self.install("app/missing")
        (folder / "stage.sh").write_text("#!/bin/sh\nexit 0\n")
        (folder / "payload").unlink()
        with self.assertRaisesRegex(StoreError, "Missing component file"):
            self.install("app/missing")
        backend.install_packages.assert_not_called()

    def test_ownership_of_file_and_nested_settings(self):
        self.managed("app/all", dest="config/kwinrc")
        self.managed("app/part", recipe={"settings": {"kwinrc": {"Windows": {"Delay": 10}}}})
        with self.assertRaisesRegex(StoreError, "ownership conflict"):
            backend.execute_plan(backend.preview(["app/all", "app/part"]), self.log)
        self.assertFalse((self.config / "kwinrc").exists())
        self.assertFalse(backend.load_state())
        backend.install_packages.assert_not_called()

    def test_native_preflight_before_packages_or_build(self):
        path = self.data.parent / "plasma/plasmoids/org.liquidglass.icontasks"
        path.mkdir(parents=True)
        (path / "existing").write_text("local widget")
        self.managed("widget/native", recipe={"native": "dock", "project": "item"},
                     packages={"pacman": ["base-devel"]})
        with patch.object(build.Builder, "prepare") as prepare, self.assertRaisesRegex(StoreError, "Unmanaged folder"):
            self.install("widget/native")
        prepare.assert_not_called()
        backend.install_packages.assert_not_called()
        self.assertEqual("local widget", (path / "existing").read_text())

    def test_reserved_store_paths(self):
        for destination in ("data/setup-store", "data/setup-store/installed.json", "config/setup-store.json"):
            self.managed("app/invalid", dest=destination)
            with self.subTest(destination=destination), self.assertRaisesRegex(StoreError, "Invalid managed destination"):
                self.install("app/invalid")

    def test_preparation_cannot_redirect_settings(self):
        folder = self.managed("app/demo", recipe={"prepare": "prepare.sh"})
        (folder / "prepare.sh").write_text(
            """#!/bin/sh
echo '{"../escape":{"Group":{"Key":"value"}}}' > "$STORE_STAGE/settings.json"
""")
        with self.assertRaisesRegex(StoreError, "KConfig"):
            self.install("app/demo")
        self.assertFalse((self.home / "escape").exists())
        self.assertFalse(self.payload("app/demo").exists())

    def test_edited_file_backup_is_never_restored(self):
        original = self.config / "style.css"
        original.write_text("my style")
        self.managed("style/demo", dest="config/style.css")
        self.install("style/demo")
        receipt = json.loads(managed.receipt_file(self.data, "style/demo").read_text())
        Path(receipt["files"]["config/style.css"]["backup"]).write_text("broken")
        with self.assertRaisesRegex(StoreError, "Backup"):
            self.remove("style/demo")
        self.assertEqual("v1", original.read_text())
        self.assertIn("style/demo", backend.load_state())

    def test_preserve_a_file_modified_by_an_apply_tool(self):
        target = self.config / "ksplashrc"
        target.write_text("original\n")
        folder = self.managed("app/look", recipe={"apply": "apply.sh", "preserve": ["ksplashrc", "absent"]})
        (folder / "apply.sh").write_text(
            '#!/bin/bash\necho changed > "$XDG_CONFIG_HOME/ksplashrc"\necho new > "$XDG_CONFIG_HOME/absent"\n')
        self.install("app/look")
        self.assertEqual("original\n", target.read_text())
        self.assertFalse((self.config / "absent").exists())
        target.write_text("changed afterwards")
        self.remove("app/look")
        self.assertEqual("changed afterwards", target.read_text())

    def test_widget_in_use_cannot_be_silently_removed(self):
        self.managed("widget/demo", recipe={"widgets": ["org.example.demo"]})
        self.install("widget/demo")
        (self.config / panels.FILES[0]).write_text("[Containments][1][Applets][2]\nplugin=org.example.demo\n")
        with self.assertRaisesRegex(StoreError, "Remove org.example.demo"):
            self.remove("widget/demo")
        self.assertTrue(self.payload("widget/demo").exists())

    def test_active_watcher_resumes_on_failure(self):
        unit = "setup-store-test.path"
        service = "setup-store-test.service"
        with patch.object(transaction.subprocess, "run") as run:
            run.return_value.returncode = 0
            with self.assertRaisesRegex(RuntimeError, "failed"):
                with transaction.Journal(self.data, self.log) as journal:
                    self.assertTrue(journal.pause(unit, service))
                    journal.write(self.config / "test", b"partial")
                    raise RuntimeError("failed")
            self.assertEqual([["is-active", "--quiet", unit], ["stop", unit], ["stop", service],
                              ["daemon-reload"], ["start", unit]], [call.args[0][2:] for call in run.call_args_list])
        self.assertFalse((self.config / "test").exists())

    def test_environment_fragment_ignores_stale_inherited_binary(self):
        relative = "setup-store/native/effect"
        path = self.data.parent / relative / "plugins"
        path.mkdir(parents=True)
        fake = self.home / "pacman"
        fake.write_text('#!/bin/sh\nprintf "%s\\n" "kwin $VERSION"\n')
        fake.chmod(0o700)
        fragment = build.environment_script("effect", relative, {"kwin": "6.8.4-1"})
        file = self.home / "environment.sh"
        file.write_text(fragment.replace("/usr/bin/pacman", str(fake)))
        for version, suffix in (("6.8.4-1", ":" + str(path)), ("6.8.5-1", "")):
            env = {**os.environ, "VERSION": version, "QT_PLUGIN_PATH": f"/old path:{path}:/second"}
            value = subprocess.check_output(["/bin/sh", "-ec", '. "$1"; . "$1"; echo "$QT_PLUGIN_PATH"', "sh",
                                             str(file)], text=True, env=env)
            self.assertEqual("/old path:/second" + suffix, value.strip())


@unittest.skipUnless(shutil.which("kwriteconfig6"), "KConfig tools required")
class ConfigLifecycle(Sandbox):
    def setUp(self):
        super().setUp()
        self.path = self.config / "kwinrc"
        self.original = b"[Plugins]\nblurEnabled=true\n\n[Effect][Blur]\nStrength=8\n"
        self.path.write_bytes(self.original)

    def definition(self, settings):
        return self.managed("fx/mine", recipe={"settings": {"kwinrc": settings}})

    def values(self):
        return transaction.keys(self.path.read_bytes())

    def test_restore_original_bytes_after_repeated_updates(self):
        self.definition({"Plugins": {"blurEnabled": False}, "Effect/Blur": {"Strength": 4}})
        self.install("fx/mine")
        self.assertEqual("false", self.values()["[Plugins]\nblurEnabled"])
        self.definition({"Plugins": {"blurEnabled": False}, "Effect/Blur": {"Strength": 10}})
        self.install("fx/mine")
        self.assertEqual("10", self.values()["[Effect][Blur]\nStrength"])
        self.remove("fx/mine")
        self.assertEqual(self.original, self.path.read_bytes())

    def test_retire_only_dropped_keys_on_update(self):
        self.definition({"Plugins": {"blurEnabled": False}, "Effect/Blur": {"Strength": 4}})
        self.install("fx/mine")
        self.definition({"Effect/Blur": {"Strength": 5}})
        self.install("fx/mine")
        self.assertEqual("true", self.values()["[Plugins]\nblurEnabled"])
        self.assertEqual("5", self.values()["[Effect][Blur]\nStrength"])
        self.path.write_text(self.path.read_text().replace("blurEnabled=true", "blurEnabled=false"))
        self.remove("fx/mine")
        self.assertEqual("false", self.values()["[Plugins]\nblurEnabled"])
        self.assertEqual("8", self.values()["[Effect][Blur]\nStrength"])

    def test_user_edits_survive_and_later_changes_restore_to_last_manual_value(self):
        self.definition({"Effect/Blur": {"Strength": 4}})
        self.install("fx/mine")
        self.path.write_text(self.path.read_text().replace("Strength=4", "Strength=15") + "\n[User]\nOther=1\n")
        self.definition({"Effect/Blur": {"Strength": 5}})
        self.install("fx/mine")
        self.remove("fx/mine")
        self.assertEqual("15", self.values()["[Effect][Blur]\nStrength"])
        self.assertEqual("1", self.values()["[User]\nOther"])

    def test_two_owners_of_different_keys_and_a_conflict(self):
        self.definition({"Plugins": {"blurEnabled": False}})
        self.install("fx/mine")
        self.managed("fx/other", recipe={"settings": {"kwinrc": {"Plugins": {"otherEnabled": True}}}})
        self.install("fx/other")
        self.managed("fx/third", recipe={"settings": {"kwinrc": {"Plugins": {"blurEnabled": True}}}})
        with self.assertRaisesRegex(StoreError, "already manages"):
            self.install("fx/third")
        self.remove("fx/mine")
        self.assertEqual("true", self.values()["[Plugins]\notherEnabled"])
        self.remove("fx/other")
        self.assertEqual(transaction.keys(self.original), self.values())

    def test_corrupt_settings_backup_aborts_removal(self):
        self.definition({"Plugins": {"blurEnabled": False}})
        self.install("fx/mine")
        receipt = json.loads(managed.receipt_file(self.data, "fx/mine").read_text())
        Path(receipt["settings"]["kwinrc"]["backup"]).write_text("changed")
        with self.assertRaisesRegex(StoreError, "Backup"):
            self.remove("fx/mine")
        self.assertEqual("false", self.values()["[Plugins]\nblurEnabled"])


class DesktopSafety(Sandbox):
    def setUp(self):
        super().setUp()
        self.wall = {"1": {"plugin": "org.kde.image", "image": "file:///prior.jpg"}}
        self.start(patch.object(wallpaper, "read", side_effect=lambda: self.wall.copy()))
        self.start(patch.object(wallpaper, "write", side_effect=self.wall.update))
        self.shell = self.start(patch.object(panels, "shell"))
        self.start(patch.object(panels, "wait_ready"))
        self.start(patch.object(panels, "evaluate", side_effect=AssertionError("Unexpected panel script")))

    def test_stacked_wallpapers_keep_prior_target(self):
        for name in ("a", "b"):
            self.managed("wall/" + name, recipe={"wallpaper": "data/test/wall/" + name})
            self.install("wall/" + name)
        self.remove("wall/a")
        self.assertTrue(self.wall["1"]["image"].endswith("/wall/b"))
        self.remove("wall/b")
        self.assertEqual("file:///prior.jpg", self.wall["1"]["image"])

    def test_later_wallpaper_choice_survives_update_and_remove(self):
        for version in ("1", "2"):
            self.managed("wall/a", version=version, recipe={"wallpaper": "data/test/wall/a"})
            self.install("wall/a")
            if version == "1":
                self.wall["1"] = {"plugin": "org.kde.slideshow", "image": "my-pictures"}
        self.remove("wall/a")
        self.assertEqual("my-pictures", self.wall["1"]["image"])

    def test_corrupt_panel_backup_does_not_stop_shell(self):
        with transaction.Journal(self.data, self.log) as journal:
            component = managed.Components(self.data, self.config, journal, backend._run, {})
            (self.config / panels.FILES[0]).write_text("original")
            saved = panels.snapshot(component)
            self.shell.reset_mock()
            Path(saved[panels.FILES[0]]["path"]).write_text("tampered")
            with self.assertRaisesRegex(StoreError, "changed layout backup"):
                panels.restore_layout(component, saved)
            self.shell.assert_not_called()
            with self.assertRaisesRegex(StoreError, "Incomplete"):
                panels.verify({})

    @patch("store.panels.time.sleep")
    def test_panel_placement_must_settle_on_every_screen(self, delay):
        rows = [[1, 0, "top"], [2, 0, "bottom"], [3, 1, "top"], [4, 1, "bottom"]]
        result = {"created": [1, 2, 3, 4], "placements": rows}
        ok = json.dumps(rows[::-1])
        misplaced = json.dumps(rows[:-1] + [[4, 0, "bottom"]])
        panels.evaluate.side_effect = [ok, misplaced] + [ok] * 8
        panels.wait_for_panels(result)
        self.assertEqual(10, delay.call_count)
        panels.evaluate.side_effect = None
        panels.evaluate.return_value = misplaced
        with self.assertRaisesRegex(StoreError, "each display"):
            panels.wait_for_panels(result)

    def test_interrupted_layout_waits_for_plasma_before_rollback(self):
        override = self.runtime / "systemd/user/plasma-plasmashell.service.d/90-setup-store-layout.conf"
        panels.evaluate.side_effect = ['[[11, 0, "top"]]'] + ['[[11, 0, "top"], [12, 1, "top"]]'] * 8
        with patch("store.panels.time.sleep") as delay, patch("store.panels.subprocess.run") as systemctl, \
             self.assertRaisesRegex(RuntimeError, "panel failed"):
            with transaction.Journal(self.data, self.log) as journal:
                component = managed.Components(self.data, self.config, journal, backend._run, {})
                with panels.panel_environment(component):
                    self.assertTrue(override.is_file())
                    raise RuntimeError("panel failed")
        self.assertEqual(9, delay.call_count)
        self.assertFalse(override.exists())
        self.assertEqual(2, systemctl.call_count)

    def test_rollback_restarts_only_after_file_recovery(self):
        path = self.config / panels.FILES[0]
        path.write_text("original")
        starts = []
        self.shell.side_effect = lambda action: starts.append(path.read_text()) if action == "start" else None
        with self.assertRaisesRegex(RuntimeError, "injected"):
            with transaction.Journal(self.data, self.log) as journal:
                component = managed.Components(self.data, self.config, journal, backend._run, {})
                panels.snapshot(component)
                path.write_text("new")
                raise RuntimeError("injected")
        self.assertEqual(["original"], starts)
        self.assertEqual("original", path.read_text())
        panels.wait_ready.assert_called_once()
