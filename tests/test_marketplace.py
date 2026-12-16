import unittest
from unittest.mock import patch

from store import marketplace as m, planner
from .support import SYSTEM, catalog, enrich, node, pack


class MetadataTests(unittest.TestCase):
    def test_original_setup_remains_an_item(self):
        item = node("setup/old", requires=["ks/old", "ks/old"])
        self.assertFalse(item["isPack"])
        self.assertEqual(["ks/old"], item["requires"])

    def test_references_resolve_in_the_correct_publisher(self):
        theme = pack("@zoe/setup/demo", ["fx/my-blur", "main/ks/winsnap"],
                     optional=[{"id": "@yuki/app/clock", "version": ">=2.1,<3"}])
        self.assertEqual(["@zoe/fx/my-blur", "ks/winsnap"], theme["requires"])
        self.assertEqual(["@yuki/app/clock"], theme["optional"])
        self.assertEqual({ "@yuki/app/clock": ">=2.1,<3"}, theme["constraints"])

    def test_invalid_manifests(self):
        for invalid in ({"requires": "fx/a"}, {"optional": [[]]}, {"requires": ["../root"]},
                        {"requires": ["app/a"], "optional": ["app/a"]},
                        {"requires": [{"id": "app/a", "version": "^1.0"}]},
                        {"compatibility": {"sessions": "wayland"}}, {"compatibility": {"kwin": "Plasma"}},
                        {"packages": {"pacman": ["--root"]}}, {"packages": {"aur": ["x; echo hi"]}},
                        {"kind": "theme-pack", "requires": []}, {"managed": "script"},
                        {"kind": "theme-pack", "requires": ["app/a"], "managed": {"files": {}}}):
            with self.subTest(invalid), self.assertRaises(m.StoreError):
                node("setup/bad", **invalid)
        with self.assertRaises(m.StoreError):
            pack("widget/invalid", ["app/a"])

    def test_numeric_version_ranges(self):
        for version, required, ok in (("1.10", ">1.9,<2", True), ("3.0", "3", True),
                                      ("1.0.0", "!=1.0", False), ("1.0.1", "<=1", False),
                                      ("r101", ">=1", False), ("latest", "", True)):
            with self.subTest(version=version, required=required):
                self.assertEqual(ok, m.satisfies(version, required))

    def test_distribution_detection_does_not_source_bash_in_fish(self):
        with patch.dict("os.environ", {"SHELL": "/bin/fish", "XDG_SESSION_TYPE": "wayland"}), \
             patch.object(m.platform, "freedesktop_os_release", return_value={"ID": "cachyos", "ID_LIKE": "arch"}), \
             patch.object(m.shutil, "which", return_value=None):
            info = m.detect_system()
        self.assertEqual(("cachyos", ["arch"], "wayland"), (info["distribution"], info["like"], info["session"]))


class GraphTests(unittest.TestCase):
    def setUp(self):
        self.graph = catalog(pack("setup/bundle", ["theme/a", "fx/blur"], optional=["app/dock"]),
                             node("theme/a", requires=["fx/blur"]), node("fx/blur"),
                             node("app/dock", requires=["fx/blur"]))

    def resolve(self, selection=None, **kwargs):
        return m.resolve(self.graph, ["setup/bundle"], selection or {}, {}, **kwargs)

    def test_topological_and_deduplicated(self):
        order, edges = self.resolve()
        self.assertEqual(["fx/blur", "theme/a", "setup/bundle"], order)
        self.assertEqual(["theme/a", "fx/blur"], edges["setup/bundle"])
        order, _ = self.resolve({"setup/bundle": ["app/dock", "app/dock"]})
        self.assertEqual(["fx/blur", "theme/a", "app/dock", "setup/bundle"], order)

    def test_missing_required_and_optional(self):
        self.graph.pop("app/dock")
        self.resolve()
        for options in ({"publishing": True}, {"selection": {"setup/bundle": ["app/dock"]}}):
            with self.assertRaisesRegex(m.StoreError, "Missing.*app/dock"):
                self.resolve(**options)
        self.graph.pop("fx/blur")
        with self.assertRaisesRegex(m.StoreError, "setup/bundle.*theme/a.*fx/blur"):
            self.resolve()

    def test_reject_unknown_selection(self):
        for selection in ({"app/dock": []}, {"setup/bundle": ["fx/blur"]}, {"setup/bundle": "app/dock"}):
            with self.assertRaisesRegex(m.StoreError, "optional"):
                self.resolve(selection)

    def test_cycles_including_optional(self):
        self.graph["app/dock"]["requires"] = ["theme/a"]
        self.graph["fx/blur"]["requires"] = ["app/dock"]
        with self.assertRaisesRegex(m.StoreError, "Circular.*fx/blur.*app/dock.*theme/a"):
            self.resolve()

    def test_component_cannot_be_another_pack(self):
        self.graph["setup/other"] = pack("setup/other", ["fx/blur"])
        self.graph["setup/bundle"]["requires"].append("setup/other")
        with self.assertRaisesRegex(m.StoreError, "individual components"):
            self.resolve()

    def test_component_cannot_pull_in_a_pack_indirectly(self):
        self.graph["setup/other"] = pack("setup/other", ["fx/blur"])
        self.graph["theme/a"]["requires"].append("setup/other")
        with self.assertRaisesRegex(m.StoreError, "individual components"):
            self.resolve()

    def test_shared_node_checked_against_each_parent(self):
        self.graph["setup/bundle"]["constraints"] = {"fx/blur": ">=1.10"}
        with self.assertRaisesRegex(m.StoreError, "requires fx/blur"):
            self.resolve()

    def test_installed_constraints_block_incompatible_upgrade(self):
        state = {"setup/old": {"dependencies": ["fx/blur"], "constraints": {"fx/blur": "<1.0"}}}
        with self.assertRaisesRegex(m.StoreError, "Installed setup/old"):
            m.resolve(self.graph, ["fx/blur"], {}, state)

    def test_conflicts_both_directions(self):
        self.graph["fx/blur"]["conflicts"] = ["app/dock"]
        with self.assertRaisesRegex(m.StoreError, "conflicts"):
            self.resolve({"setup/bundle": ["app/dock"]})
        with self.assertRaisesRegex(m.StoreError, "conflicts"):
            m.resolve(self.graph, ["app/dock"], {}, {"fx/blur": {"conflicts": ["app/dock"]}})

    def test_hardware_overridable_software_is_not(self):
        self.graph["fx/blur"]["hardware"] = ["bluetooth"]
        enrich(self.graph)
        self.assertTrue(self.graph["setup/bundle"]["forceable"])
        with self.assertRaisesRegex(m.StoreError, "Bluetooth"):
            self.resolve()
        self.resolve(force=True)
        self.graph["fx/blur"]["compatibility"] = {"sessions": ["wayland"], "plasma": ">=6.8", "kwin": "<6.9",
                                                    "distributions": ["arch"]}
        enrich(self.graph, system={**SYSTEM, "plasma": "6.6.0", "kwin": "6.9.1",
                                   "distribution": "fedora", "like": [], "session": "x11"})
        self.assertFalse(self.graph["setup/bundle"]["forceable"])
        with self.assertRaisesRegex(m.StoreError, "Plasma.*KWin.*x11.*fedora"):
            self.resolve(force=True)

    def test_native_rebuild_propagates_to_theme(self):
        item = self.graph["fx/blur"]
        item["native"] = "effect"
        state = {k: {"abi": {}, "tree": "current"} for k in self.graph}
        state["fx/blur"]["abi"] = {**m.abi("effect", SYSTEM), "kwin": "6.8.3-1"}
        entries = enrich(self.graph, state)
        self.assertTrue(item["rebuild"])
        self.assertTrue(self.graph["setup/bundle"]["updateAvailable"])
        review = planner.build(entries, state, ["setup/bundle"], operation="update")
        self.assertEqual([("fx/blur", "Rebuild")], [(r["id"], r["action"]) for r in review["rows"] if r["action"] != "Keep"])

    def test_effect_runtime_headers_renderer_and_packages_are_checked(self):
        self.graph["fx/blur"].update(native="effect", pacman=["kwin"])
        for setting, expected in (({"renderer": "QPainter"}, "OpenGL"),
                                  ({"runningKwin": "6.8.3"}, "Running and installed KWin"),
                                  ({"kwinHeaders": "6.8.3"}, "development files"),
                                  ({"pacman": False}, "requires pacman")):
            with self.subTest(setting):
                enrich(self.graph, system={**SYSTEM, **setting})
                self.assertFalse(self.graph["setup/bundle"]["compatible"])
                with self.assertRaisesRegex(m.StoreError, expected):
                    self.resolve(force=True)

    def test_missing_dependency_package_can_be_repaired_without_reinstall(self):
        self.graph["fx/blur"]["pacman"] = ["cmake"]
        state = {"fx/blur": {"tree": "current", "version": "1.0"}}
        entries = enrich(self.graph, state)
        with patch.object(planner, "missing", return_value=["cmake"]):
            plan = planner.build(entries, state, ["fx/blur"])
        self.assertEqual(["cmake"], plan["pacman"])
        self.assertEqual("Keep", plan["rows"][0]["action"])
        self.assertEqual(1, plan["changes"])

    def test_new_and_retired_layout_require_separate_review(self):
        layout = node("layout/panels", confirmation="Replace my panels")
        self.graph[layout["id"]] = layout
        owner = self.graph["setup/bundle"]
        state = {"setup/bundle": {"tree": "old", "kind": "theme-pack", "dependencies": ["layout/panels"]},
                 "layout/panels": {"tree": "current", "automatic": True, "confirmation": "Replace my panels"}}
        entries = enrich(self.graph, state)
        self.assertTrue(owner["needsLayoutReview"])
        with self.assertRaisesRegex(m.StoreError, "panel layout"):
            planner.build(entries, state, [owner["id"]], operation="update-all")
        plan = planner.build(entries, state, [owner["id"]], operation="update")
        self.assertIn("Restore", plan["confirmation"])
        owner["requires"].append("layout/panels")
        entries = enrich(self.graph)
        with self.assertRaisesRegex(m.StoreError, "panel layout"):
            planner.build(entries, {}, [owner["id"]], operation="bulk")

    def test_compatibility_includes_conflicts_from_existing_owners(self):
        self.graph["app/dock"]["conflicts"] = ["fx/blur"]
        enrich(self.graph, state={"app/dock": {"version": "1.0"}})
        self.assertFalse(self.graph["setup/bundle"]["compatible"])
        self.assertIn("app/dock", self.graph["setup/bundle"]["issues"][0])

    def test_package_preview(self):
        self.graph["fx/blur"].update(pacman=["kwin", "cmake"], aur=[])
        self.graph["theme/a"].update(pacman=["kwin"], aur=["my-theme"])
        items = enrich(self.graph)
        with patch.object(planner, "missing", return_value=["kwin", "my-theme"]):
            review = planner.build(items, {}, ["setup/bundle"])
        self.assertEqual(["cmake"], review["present"])
        self.assertEqual(["kwin"], review["pacman"])
        self.assertEqual(["my-theme"], review["aur"])
        self.assertTrue(any("AUR" in w for w in review["warnings"]))
