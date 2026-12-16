import io
import json
import shutil
import subprocess
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from unittest.mock import patch

from store import backend, cli, marketplace, publishing
from .support import Sandbox, node


class PublishingTests(Sandbox):
    def setUp(self):
        super().setUp()
        self.items = [node("ks/snap", version="2.0"), node("@nora/fx/blur", version="1.0")]
        self.login = "zoe"
        self.src = self.data.parent / "plasma/plasmoids/com.example.time"
        self.src.mkdir(parents=True)
        (self.src / "metadata.json").write_text('{"KPlugin":{"Id":"com.example.time","Name":"Time"}}')
        (self.src / "contents").mkdir()
        (self.src / "contents/main.qml").write_text("import QtQuick\nItem {}\n")

    def draft(self, **options):
        return publishing.prepare(self.login, self.items, "theme-pack", "", "My Theme", "Designed together",
                                  "1.0", **options)

    def test_generate_pack_without_duplicate_files(self):
        draft = self.draft(required=["ks/snap>=1.9,<3"], optional=["@nora/fx/blur"])
        self.assertEqual("@zoe/setup/my-theme", draft.key)
        self.assertEqual([{"id": "main/ks/snap", "version": ">=1.9,<3"}], draft.manifest["requires"])
        self.assertEqual(["@nora/fx/blur"], draft.manifest["optional"])
        dest = self.home / "release"
        draft.write(dest)
        self.assertEqual(["store.json"], [p.name for p in dest.iterdir()])
        self.assertEqual(["ks/snap"], marketplace.metadata(draft.manifest, draft.key)["requires"])

    def test_check_required_optional_versions_and_cycles(self):
        for required, optional in (([], []), (["ks/snap"], ["ks/snap"]), (["ks/missing"], []),
                                   (["ks/snap"], ["app/missing"]), (["ks/snap>=2.2"], []),
                                   (["app/broken"], []), (["@zoe/setup/my-theme"], [])):
            with self.subTest(required=required, optional=optional), self.assertRaises(marketplace.StoreError):
                self.draft(required=required, optional=optional)

    def test_local_sources_and_legacy_compatible_widget(self):
        self.assertEqual([], backend.local_sources("theme-pack"))
        self.assertEqual("Time", backend.local_sources("widget")[0]["label"])
        draft = publishing.prepare(self.login, self.items, "widget", str(self.src), "Time", "", "")
        self.assertEqual("@zoe/widget/time", draft.key)
        self.assertIn("managed", draft.manifest)
        self.assertEqual("1.0", draft.manifest["version"])
        draft.write(self.folder("widget/time"))
        for script in ("install.sh", "uninstall.sh"):
            self.assertTrue((self.folder("widget/time") / script).is_file())
        # The source in a publisher's home is independent of the consumer's copy.
        self.src.rename(self.home / "author-copy")
        self.install("widget/time")
        self.assertEqual("import QtQuick\nItem {}\n", (self.src / "contents/main.qml").read_text())
        self.remove("widget/time")
        self.assertFalse(self.src.exists())

    def test_all_component_script_types_are_valid_bash(self):
        for kind in set(backend.KINDS) - {"theme-pack"}:
            with self.subTest(kind=kind):
                for script in backend._scripts(kind, 'Time & "tide" $(date)', "org.example.time"):
                    self.assertTrue(script.startswith("#!/usr/bin/env bash"))
                    subprocess.run(["bash", "-n"], input=script, text=True, check=True)

    def test_published_links_must_be_portable(self):
        link = self.src / "alias.qml"
        for dest in ("missing", "../other", self.src / "metadata.json"):
            with self.subTest(dest=dest):
                link.symlink_to(dest)
                with self.assertRaisesRegex(marketplace.StoreError, "link"):
                    publishing.prepare(self.login, self.items, "widget", str(self.src), "Time", "", "")
                link.unlink()
        link.symlink_to("contents/main.qml")
        draft = publishing.prepare(self.login, self.items, "widget", str(self.src), "Time", "", "")
        draft.write(self.home / "release")
        self.assertTrue((self.home / "release" / self.src.name / link.name).is_symlink())

    def prepare_script_only_update(self):
        # A record and cached payload created by the original publisher.
        path = '"$HOME/.local/share/plasma/plasmoids/com.example.time"'
        old = self.legacy("widget/time", install=f'cp -r "com.example.time" {path}', uninstall=f"rm -rf {path}")
        shutil.copytree(self.src, old / self.src.name)
        old_item = self.index()["widget/time"]
        backend.save_state({"widget/time": {"tree": old_item["tree"], "version": "1.0"}})
        release = self.home / self.src.name
        shutil.copytree(self.src, release)
        (release / "contents/main.qml").write_text("import QtQuick\nRectangle {}\n")
        draft = publishing.prepare(self.login, self.items, "widget", str(release), "Time", "", "1.1")
        shutil.rmtree(old)
        draft.write(old)

    def test_migrate_original_publisher_item_on_update(self):
        self.prepare_script_only_update()
        self.install("widget/time")
        self.assertIn("Rectangle", (self.src / "contents/main.qml").read_text())
        self.assertTrue(backend.load_state()["widget/time"]["managed"])
        self.remove("widget/time")
        self.assertFalse(self.src.exists())

    def test_migration_preserves_local_edits(self):
        self.prepare_script_only_update()
        (self.src / "my-file").write_text("keep")
        with self.assertRaisesRegex(marketplace.StoreError, "installed copy"):
            self.install("widget/time")
        self.assertEqual("keep", (self.src / "my-file").read_text())
        self.assertEqual("1.0", backend.load_state()["widget/time"]["version"])

    def test_publisher_never_executes_filename_as_shell_code(self):
        name = 'An "$(touch INVALID)" clock'
        self.src = self.src.rename(self.src.parent / name)
        draft = publishing.prepare(self.login, self.items, "widget", str(self.src), "Time", "", "")
        dest = self.home / "release"
        draft.write(dest)
        self.src.rename(self.home / "author-copy")
        subprocess.run(["bash", "install.sh"], cwd=dest, check=True, capture_output=True)
        self.assertTrue(self.src.exists())
        self.assertFalse((dest / "INVALID").exists())
        (self.src / "user-content").touch()
        result = subprocess.run(["bash", "uninstall.sh"], cwd=dest, capture_output=True)
        self.assertNotEqual(0, result.returncode)
        self.assertTrue((self.src / "user-content").exists())

    def test_no_upload_for_invalid_dependencies(self):
        with patch.object(backend, "github_status", return_value={"login": self.login, "ready": True}), \
             patch.object(backend, "catalog", return_value=self.items), patch.object(backend, "_run") as run, \
             patch.object(backend, "_git") as git, self.assertRaises(marketplace.StoreError):
            backend.publish_theme("Pack", "", "1", ["app/gone"], [], "", self.log)
        git.assert_not_called()
        run.assert_not_called()

    def test_permission_denial_does_not_touch_worktree(self):
        with patch.object(backend, "github_status", return_value={"ready": False, "message": "Sign in"}), \
             self.assertRaisesRegex(marketplace.StoreError, "Sign in"):
            backend.publish("widget", str(self.src), "Time", "", "", self.log)
        self.assertFalse(backend.WORK.exists())

    def test_local_publisher_edits_survive(self):
        (backend.WORK / ".git").mkdir(parents=True)
        with patch.object(backend, "github_status", return_value={"login": self.login, "ready": True}), \
             patch.object(backend, "catalog", return_value=self.items), patch.object(backend, "_run") as run, \
             patch.object(backend, "_git", return_value=" M items/notes") as git, \
             self.assertRaisesRegex(marketplace.StoreError, "local changes"):
            backend.publish("widget", str(self.src), "Time", "", "", self.log)
        git.assert_called_once_with("status", "--porcelain", cwd=backend.WORK)
        run.assert_not_called()

    def _simulate_upload(self, is_pack, branch_exists):
        # Never run real GitHub, branch creation, commit or push operations.
        (backend.WORK / ".git").mkdir(parents=True, exist_ok=True)
        def simulate(*args, **kwargs):
            if args[0] == "ls-remote":
                return "exists" if branch_exists else ""
            if args[0] == "status" and "--" in args:
                return "added"
            return ""
        with patch.object(backend, "github_status", return_value={"login": self.login, "ready": True}), \
             patch.object(backend, "catalog", return_value=self.items), patch.object(backend, "_run"), \
             patch.object(backend, "_git", side_effect=simulate) as git:
            key = (backend.publish_theme("Winter", "Cool blue", "1.1", ["ks/snap"],
                                         ["@nora/fx/blur"], "", self.log)
                   if is_pack else backend.publish("widget", str(self.src), "Time", "A clock", "1.2", self.log))
        commands = [call.args for call in git.call_args_list]
        self.assertIn(("push", "origin", "HEAD:refs/heads/user/zoe"), commands)
        self.assertEqual(not branch_exists, any("--orphan" in args for args in commands))
        self.assertIn(("add", "-A", "--", "items/" + key.split("/", 1)[1]), commands)
        dest = backend.WORK / "items" / key.split("/", 1)[1]
        meta = json.loads((dest / "store.json").read_text())
        self.assertEqual(self.login, meta["author"])
        self.assertEqual(not is_pack, (dest / "install.sh").exists())
        self.assertEqual(is_pack, meta.get("kind") == "theme-pack")

    def test_publish_component_existing_branch(self):
        self._simulate_upload(False, True)

    def test_publish_theme_new_branch(self):
        self._simulate_upload(True, False)


class CliTests(Sandbox):
    def run_cli(self, args):
        out, errors = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(errors):
            code = cli.main(args.split())
        return code, out.getvalue(), errors.getvalue()

    def test_original_and_new_commands(self):
        self.managed("app/panel")
        self.managed("app/extra")
        self.bundle("setup/modern", ["app/panel"], ["app/extra"])
        self.assertIn("Complete Themes", self.run_cli("list")[1])
        code, output, _ = self.run_cli("preview setup/modern --with app/extra --json")
        self.assertEqual(0, code)
        self.assertEqual(3, json.loads(output)["changes"])
        self.assertFalse(backend.STATE_FILE.exists())
        self.assertEqual(0, self.run_cli("install setup/modern --with app/extra")[0])
        self.assertIn("setup/modern", self.run_cli("info app/extra")[1])
        self.managed("app/panel", version="2.0", contents="v2")
        self.assertEqual(0, self.run_cli("update")[0])
        self.assertEqual("v2", self.payload("app/panel").read_text())
        self.assertEqual(0, self.run_cli("install setup/modern --required-only")[0])
        self.assertNotIn("app/extra", backend.load_state())
        self.assertEqual(0, self.run_cli("remove setup/modern")[0])
        self.assertFalse(backend.load_state())

    def test_theme_dry_run_does_not_contact_github(self):
        self.managed("app/a")
        with patch.object(backend, "github_status") as gh:
            code, output, _ = self.run_cli("publish theme-pack Test --required app/a --dry-run")
        gh.assert_not_called()
        self.assertEqual(0, code)
        self.assertEqual(["main/app/a"], json.loads(output)["requires"])

    def test_consent_and_force(self):
        folder = self.item("layout/new", managed={"layout": "layout.js"})
        (folder / "layout.js").write_text('throw new Error("Must not execute")')
        code, output, error = self.run_cli("install layout/new --force")
        self.assertEqual(1, code)
        self.assertIn("--confirm-layout", error)
        self.assertIn("replaces my panels", output)
        self.assertEqual(0, self.run_cli("install --all")[0])
        self.assertFalse(backend.STATE_FILE.exists())
