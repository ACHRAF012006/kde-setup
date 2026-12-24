"""Exercise the real Git snapshot, planner and shell runner in a private home."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from store import backend as store


PROJECT = Path(__file__).resolve().parents[1]
CLEAN = "theme/clean-desktop"
AVAILABLE = dict.fromkeys(store.HARDWARE, True)


class PrivateStore(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="setup-store-test-")
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.repo = self.home / "checkout"
        self.data = self.home / ".local/share/setup-store"
        self.cache = self.home / ".cache/setup-store"
        self.env = {
            "HOME": str(self.home), "PATH": "/usr/bin:/usr/lib/qt6/bin", "LANG": "C.UTF-8",
            "XDG_RUNTIME_DIR": str(self.home), "QT_QPA_PLATFORM": "offscreen",
            "DBUS_SESSION_BUS_ADDRESS": f"unix:path={self.home}/no-session",
            "DBUS_SYSTEM_BUS_ADDRESS": f"unix:path={self.home}/no-system",
            "PYTHONDONTWRITEBYTECODE": "1", "SETUP_STORE_LOCAL_REPO": str(self.repo),
        }
        self.enterContext(patch.dict(os.environ, self.env, clear=True))
        self.enterContext(patch.multiple(
            store, HOME=self.home, LOCAL_REPO=str(self.repo), CONFIG_FILE=self.home / ".config/setup-store.json",
            DATA_DIR=self.data, STATE_FILE=self.data / "installed.json", CUSTOM_DIR=self.data / "custom",
            CACHE_DIR=self.cache, MIRROR=self.cache / "test.git",
        ))
        self.enterContext(patch.object(store, "detect_hardware", return_value=AVAILABLE))
        self.enterContext(patch.object(store, "install_packages", side_effect=self.no_packages))
        self.log = []

    @staticmethod
    def no_packages(pacman, aur, log, gui):
        if pacman or aur:
            raise AssertionError("Installation fixtures must not request packages")

    def item(self, key, **values):
        root = self.repo / "items" / key
        root.mkdir(parents=True, exist_ok=True)
        manifest = {"name": key, "version": "1", **values}
        (root / "store.json").write_text(json.dumps(manifest))
        for action in ("install", "uninstall"):
            (root / f"{action}.sh").write_text(
                f'#!/usr/bin/env bash\nset -eu\necho "{action} {key}" >> "$HOME/actions"\n')
        return root

    def fixture(self):
        self.item("app/base")
        self.item("app/tray", requires=["app/base"])
        self.item("app/clock", requires=["app/base"])
        self.item("app/radio", hardware=["wifi"])
        self.item("theme/test", kind="theme-pack", requires=["app/tray", "app/base"],
                  optional=["app/clock", "app/radio"], recommended=["app/clock"])

    def actions(self):
        return (self.home / "actions").read_text().splitlines()

    def plan(self, **kwargs):
        return store.theme_plan(store.catalog(), "theme/test", AVAILABLE, **kwargs)

    def install(self, **kwargs):
        store.install("theme/test", self.log.append, **kwargs)

    def test_clean_includes_every_main_component_once(self):
        # Preview a checkout with uncommitted changes and real publisher refs.
        with patch.object(store, "LOCAL_REPO", str(PROJECT)):
            items = store.catalog()
        plan = store.theme_plan(items, CLEAN, AVAILABLE)
        members = [row["id"] for row in plan["rows"]]
        expected = {item["id"] for item in items if not item["community"] and item["kind"] == "component"}
        self.assertEqual(set(members), expected)
        self.assertEqual(len(members), len(expected))
        self.assertTrue({"setup/achref", "theme/clean", "theme/notch-login", "app/dashboard"} <= expected)
        self.assertFalse(any(key.startswith("@") for key in members))
        self.assertTrue({"setup/achref-panels", "theme/notch-login", "app/fix-laptop-wifi-5ghz",
                         "setup/terminal", "app/trackpad-edges"}.isdisjoint(plan["order"]))
        self.assertEqual(plan["problems"], [])
        self.assertIn("darkly (AUR)", plan["packages"])
        pack = next(i for i in items if i["id"] == CLEAN)
        self.assertEqual(len(pack["previews"]), 2)
        self.assertNotEqual(pack["previews"][0]["url"], pack["previews"][1]["url"])
        self.assertNotIn("wall/sunbeam-live", plan["order"])
        sunbeam = next(i for i in items if i["id"] == "wall/sunbeam-live")
        self.assertEqual(len(sunbeam["previews"]), 2)
        all_items = store.theme_plan(items, CLEAN, AVAILABLE, pack["optional"])
        self.assertCountEqual(all_items["order"], expected)
        self.assertEqual(all_items["problems"], [])
        self.assertFalse(store.STATE_FILE.exists())

    def test_shared_dependencies_update_and_uninstall(self):
        self.fixture()
        store.install("app/base", self.log.append)
        plan = self.plan()
        self.assertEqual(plan["pending"], ["app/tray", "app/clock"])
        self.install(token=plan["token"])
        self.assertEqual(self.actions(), ["install app/base", "install app/tray", "install app/clock",
                                         "install theme/test"])
        self.assertFalse(self.plan()["pending"])
        self.assertEqual(store.load_state()["theme/test"]["optional"], ["app/clock"])
        self.item("app/base", version="2")
        self.assertEqual(self.plan()["pending"], ["app/base"])
        self.install()
        self.assertEqual(self.actions()[4:], ["install app/base", "install theme/test"])
        self.assertEqual(store.load_state()["app/base"]["version"], "2")
        with self.assertRaisesRegex(store.StoreError, "needs app/base"):
            store.uninstall("app/base", self.log.append)
        store.uninstall("app/clock", self.log.append)
        self.assertEqual(self.plan()["optional"], [])
        store.uninstall("theme/test", self.log.append)
        self.assertEqual(set(store.load_state()), {"app/base", "app/tray"})
        store.uninstall("app/tray", self.log.append)
        self.assertEqual(self.actions()[-2:], ["uninstall theme/test", "uninstall app/tray"])

    def test_reject_stale_script_review(self):
        self.fixture()
        plan = self.plan()
        (self.repo / "items/app/base/install.sh").write_text("exit 1\n")
        with self.assertRaisesRegex(store.StoreError, "changed after review"):
            self.install(token=plan["token"])
        self.assertFalse(store.load_state())

    def test_check_entire_graph_before_install(self):
        self.fixture()
        self.item("app/clock", requires=["app/missing"])
        with self.assertRaisesRegex(store.StoreError, "Missing component"):
            self.install()
        self.item("app/clock", requires=["app/tray"])
        self.item("app/base", requires=["app/clock"])
        with self.assertRaisesRegex(store.StoreError, "Circular"):
            self.install()
        with self.assertRaisesRegex(store.StoreError, "optional"):
            self.install(optional=["@someone/app/component"])
        self.assertFalse((self.home / "actions").exists())

    def test_retry_failed_batch_does_not_repeat_successful_items(self):
        self.fixture()
        (self.repo / "items/app/clock/install.sh").write_text("exit 1\n")
        with self.assertRaises(store.StoreError):
            self.install()
        self.assertEqual(set(store.load_state()), {"app/base", "app/tray"})
        self.item("app/clock", requires=["app/base"])
        self.install()
        self.assertEqual(self.actions().count("install app/base"), 1)
        self.assertEqual(self.actions().count("install app/tray"), 1)

    def test_unsupported_hardware_and_explicit_single_item_force(self):
        self.fixture()
        missing = {**AVAILABLE, "wifi": False}
        with patch.object(store, "detect_hardware", return_value=missing):
            with self.assertRaisesRegex(store.StoreError, "Needs Wi-Fi"):
                self.install(optional=["app/radio"])
            self.assertFalse(store.load_state())
            store.install("app/radio", self.log.append, force=True)
            self.assertTrue("app/radio" in store.load_state())

    def test_legacy_records_and_appearance(self):
        self.fixture()
        store.save_state({"app/base": {"name": "legacy", "version": "0.5"}})
        self.install(optional=[])
        self.assertNotIn("install app/base", self.actions())
        self.assertNotIn("install app/clock", self.actions())
        self.assertEqual(store.load_state()["app/base"]["version"], "0.5")
        script = self.repo / "items/app/base/configure.sh"
        script.write_text('cp "$1" "$HOME/copied.json"\n')
        store.apply_custom("app/base", {"test": True}, self.log.append)
        script.write_text("exit 2\n")
        with self.assertRaises(store.StoreError):
            store.apply_custom("app/base", {"test": False}, self.log.append)
        self.assertEqual(store.custom_values("app/base"), {"test": True})

    def test_publishers_and_encoded_wallpaper_paths(self):
        image = self.home / "blue sky #1.png"
        image.touch()
        config = store.CONFIG_FILE.parent
        (config / "kdedefaults").mkdir(parents=True)
        (config / "kdedefaults/kdeglobals").write_text("[General]\nColorScheme=WillowDarkBlur\n")
        (config / "kdeglobals").write_text("[General]\naccentColorFromWallpaper=true\n")
        (config / "plasma-org.kde.plasma.desktop-appletsrc").write_text(f"Image={image.as_uri()}\n")
        self.assertEqual(store.current_wallpapers(), [image])
        self.assertEqual(store.local_sources("wallpaper")[0]["path"], str(image))
        values = store.desktop_status()
        self.assertTrue(values["dark"] and values["automatic"])
        self.assertEqual(values["desktop"], image.as_uri())
        self.assertEqual(values["login"], "")

    def test_login_is_independent_preserved_and_resettable(self):
        src = PROJECT / "items/theme/notch-login"
        self.assertFalse((src / "desktop-wallpaper.sh").exists())
        original = PROJECT / "items/theme/clean-desktop/light.webp"
        picture = self.home / "login #1.webp"
        shutil.copyfile(original, picture)
        values = self.home / "settings.json"
        stage = self.home / "stage"
        stage.mkdir()

        def prepare(choices, *flags, success=True):
            values.write_text(json.dumps(choices))
            proc = subprocess.run(["python3", "appearance.py", "--prepare", values, stage, *flags],
                                  cwd=src, capture_output=True, text=True)
            self.assertEqual(proc.returncode == 0, success, proc.stderr)

        def apply(where, dest):
            subprocess.run(["bash", "apply-look.sh", stage / "values.json", where, dest], cwd=src, check=True)

        login, lock = self.home / "login", self.home / "lock"
        shutil.copytree(src / "achref-notch", login)
        shutil.copytree(src / "lockscreen/contents/lockscreen", lock)
        prepare({"background": str(picture), "blur": 0.5})
        apply("login", login)
        apply("lock", lock)
        before = (login / "background.jpg").read_bytes()
        self.assertEqual(before, (lock / "background.jpg").read_bytes())
        self.assertIn("background=background.jpg", (login / "theme.conf").read_text())
        installed = self.home / ".local/share/plasma/shells/org.achref.notchlock/contents/lockscreen/background.jpg"
        installed.parent.mkdir(parents=True)
        installed.write_bytes(before)
        prepare({"background": str(installed), "clockFormat": "h:mm AP"})
        self.assertNotIn("background", json.loads((stage / "values.json").read_text()))
        apply("login", login)
        self.assertEqual((login / "background.jpg").read_bytes(), before)
        picture.unlink()
        prepare({"background": str(picture)}, success=False)
        self.assertEqual((login / "background.jpg").read_bytes(), before)
        updated = self.home / "new-login"
        shutil.copytree(src / "achref-notch", updated)
        subprocess.run(["python3", "appearance.py", "--carry", "login", login, updated], cwd=src, check=True)
        prepare({"background": "", "motion": "calm"}, "--upgrade")
        apply("login", updated)
        self.assertEqual((updated / "background.jpg").read_bytes(), before)
        prepare({"background": ""})
        apply("login", updated)
        apply("lock", lock)
        self.assertFalse((updated / "background.jpg").exists())
        self.assertFalse((lock / "background.jpg").exists())
        self.assertIn('property string background: ""', (lock / "LockScreen.qml").read_text())
        self.assertFalse((self.home / ".config/kdeglobals").exists())

    @unittest.skipUnless(shutil.which("ffmpeg"), "requires ffmpeg")
    def test_login_video_and_poster_survive_upgrade_and_clear(self):
        src = PROJECT / "items/theme/notch-login"
        video = self.home / "sample clip.MP4"
        subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i",
                        "color=blue:size=64x64:duration=0.5", "-c:v", "mpeg4", video], check=True)
        stage = self.home / "stage"
        stage.mkdir()
        settings = self.home / "input.json"
        settings.write_text(json.dumps({"background": str(video)}))
        script = ["python3", "appearance.py"]
        subprocess.run(script + ["--prepare", settings, stage], cwd=src, check=True)
        video.unlink()
        for mode, folder in (("login", "achref-notch"), ("lock", "lockscreen/contents/lockscreen")):
            dest = self.home / mode
            new = self.home / (mode + "-upgrade")
            for target in (dest, new):
                shutil.copytree(src / folder, target)
            subprocess.run(script + [stage / "values.json", mode, dest], cwd=src, check=True)
            subprocess.run(script + ["--carry", mode, dest, new], cwd=src, check=True)
            config = new / ("theme.conf" if mode == "login" else "LockScreen.qml")
            self.assertIn("background.mp4", config.read_text())
            settings.write_text(json.dumps({"background": ""}))
            subprocess.run(script + [settings, mode, new], cwd=src, check=True)
            for name in ("background.mp4", "background.jpg"):
                self.assertTrue((dest / name).stat().st_size)
                self.assertFalse((new / name).exists())

    def test_preflight_blocks_bad_picture_before_install(self):
        self.fixture()
        pack = self.repo / "items/theme/test"
        for name in ("desktop.py", "check.sh"):
            shutil.copyfile(PROJECT / "items/theme/clean-desktop" / name, pack / name)
        with self.assertRaises(store.StoreError):
            self.install(settings={"desktop": str(self.home / "missing.png")})
        self.assertTrue(any("readable desktop picture" in line for line in self.log))
        self.assertFalse((self.home / "actions").exists())

    def test_sunbeam_lifecycle(self):
        folder = PROJECT / "items/wall/sunbeam-live"
        plugin = "com.github.techonerd.sunbeamlive"
        dest = self.home / ".local/share/plasma/wallpapers" / plugin

        def run(script, success=True):
            result = subprocess.run(["bash", script + ".sh"], cwd=folder, capture_output=True)
            self.assertEqual(result.returncode == 0, success, result.stderr)

        run("install")
        run("install")
        self.assertTrue((dest / "contents/ui/main.qml").exists())
        local = dest / "notes"
        local.write_text("keep")
        run("uninstall", False)
        self.assertEqual(local.read_text(), "keep")
        local.unlink()
        config = self.home / ".config/plasma-org.kde.plasma.desktop-appletsrc"
        config.parent.mkdir()
        config.write_text("wallpaperplugin=" + plugin)
        run("uninstall", False)
        config.unlink()
        run("uninstall")
        self.assertFalse(dest.exists())
        shutil.copytree(folder / "wallpaper", dest)
        run("install")
        run("uninstall")
        self.assertTrue((dest / "metadata.json").exists())

    def test_amy_preserves_user_pictures(self):
        folder = PROJECT / "items/wall/amy-dark-light"
        dest = self.home / ".local/share/wallpapers/Amy-Dark and Light-Wallpaper"
        env = {**self.env, "STORE_UPDATING": "1"}
        subprocess.run(["bash", "install.sh"], env=env, cwd=folder, check=True)
        own = dest / "contents/images/own.jpg"
        own.write_bytes(b"user content")
        subprocess.run(["bash", "install.sh"], env=env, cwd=folder, check=True, capture_output=True)
        self.assertEqual(own.read_bytes(), b"user content")
        self.assertTrue(list((self.home / ".local/state/setup-store/amy").glob("previous.*")))
        (dest / "metadata.json").write_text("{}")
        result = subprocess.run(["bash", "install.sh"], env=env, cwd=folder, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((dest / "metadata.json").read_text(), "{}")


if __name__ == "__main__":
    unittest.main()
