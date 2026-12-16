"""Opt-in end-to-end test. Run with python3 -m tests.plasma_smoke.

Creates an empty home, private D-Bus and virtual Wayland compositor. Runs real
KWin, Plasma, native builds and the reviewed managed recipes. The shell process
is supervised here in place of the user's systemd. Never installs packages.
"""
from __future__ import annotations

import argparse
import json
import os
import resource
import shutil
import subprocess
import sys
import tempfile
import time
from contextlib import contextmanager
from pathlib import Path
from unittest.mock import patch

PROJECT = Path(__file__).resolve().parents[1]
SOCKET = "setup-store-virtual"
THEME = "setup/achref"
EFFECT = "better_blur_dx_local"


def run(full=False, dual=False, previous=None):
    if not __debug__ or os.getuid() == 0:
        raise RuntimeError("Use ordinary, unoptimized Python as a desktop user.")
    with tempfile.TemporaryDirectory(prefix="setup-store-plasma-", dir="/tmp") as directory:
        home = Path(directory)
        for folder in ("run", ".config", ".local/share", "bin", "services"):
            (home / folder).mkdir(parents=True, mode=0o700)
        # A private socket under this test's runtime directory, no system services.
        (home / "bus.conf").write_text(f"""<busconfig>
            <type>session</type><listen>unix:path={home}/run/test-bus</listen><auth>EXTERNAL</auth>
            <servicedir>{home}/services</servicedir>
            <policy context="default">
                <allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/>
            </policy>
        </busconfig>""")
        for name in ("org.kde.kiod6", "org.kde.ActivityManager"):
            shutil.copy(f"/usr/share/dbus-1/services/{name}.service", home / "services")
        # Deny elevation and never connect to the user's service manager.
        for name in ("sudo", "pkexec", "systemctl"):
            script = home / "bin" / name
            script.write_text("""#!/bin/sh
case "$1 $2 $3" in
    "--user daemon-reload "|"--user restart setup-store-"*"-sync.path"|"--user stop setup-store-"*"-sync."*|"--user start setup-store-"*"-sync.path") exit 0 ;;
esac
echo "Unexpected command $0 $*" >&2
exit 95
""")
            script.chmod(0o700)
        if cache := os.getenv("STORE_TEST_SOURCE_CACHE"):
            shutil.copytree(cache, home / ".cache/setup-store/sources", symlinks=True)
        env = {
            "HOME": directory, "USER": os.getenv("USER", "test"), "LANG": "C.UTF-8",
            "PATH": f"{home}/bin:/usr/bin:/usr/lib/qt6/bin", "SHELL": "/usr/bin/fish",
            "XDG_RUNTIME_DIR": f"{home}/run", "XDG_CONFIG_DIRS": f"{home}/.config/kdedefaults:/etc/xdg",
            "DBUS_SYSTEM_BUS_ADDRESS": f"unix:path={home}/run/no-system-bus",
            "XDG_SESSION_TYPE": "wayland", "WAYLAND_DISPLAY": SOCKET, "KDE_SESSION_VERSION": "6",
            "XDG_CURRENT_DESKTOP": "KDE", "XDG_MENU_PREFIX": "plasma-", "QT_FORCE_STDERR_LOGGING": "1",
            "SETUP_STORE_LOCAL_REPO": str(PROJECT), "PYTHONDONTWRITEBYTECODE": "1",
        }
        if full:
            env["STORE_TEST_ALL_AT_ONCE"] = "1"
        if previous:
            env["STORE_TEST_PREVIOUS"] = str(previous.resolve(strict=True))
        env["STORE_TEST_OUTPUTS"] = "2" if dual else "1"
        proc = subprocess.run(["dbus-run-session", "--config-file=" + str(home / "bus.conf"), "--",
                               sys.executable, "-u", "-m", "tests.plasma_smoke", "--child"], env=env, cwd=PROJECT)
        if proc.returncode:
            for path in home.glob("*.log"):
                print(path.name, *path.read_text(errors="replace").splitlines()[-20:], sep="\n")
            raise SystemExit(proc.returncode)


def stop(proc):
    if proc is not None and proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=40)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
            raise


def login_environment():
    loader = """
    for script in "$HOME"/.config/plasma-workspace/env/setup-store-*.sh; do
        if [ -f "$script" ]; then . "$script"; fi
    done
    env -0
    """
    values = subprocess.check_output(["/bin/sh", "-ec", loader])
    return dict(pair.split("=", 1) for pair in values.decode().split("\0") if pair)


@contextmanager
def desktop(home):
    from store import marketplace, panels
    env = login_environment()
    shell_process = None
    with (home / "kwin.log").open("a") as kwin_log, (home / "plasma.log").open("a") as plasma_log:
        def shell(action):
            nonlocal shell_process
            if action == "stop":
                stop(shell_process)
                shell_process = None
            elif action == "start":
                assert shell_process is None
                paths = env.copy()
                override = home / "run/systemd/user/plasma-plasmashell.service.d/90-setup-store-layout.conf"
                if override.is_file():
                    for line in override.read_text().splitlines():
                        if line.startswith('Environment="'):
                            key, value = line[13:-1].split("=", 1)
                            assert key in ("QT_PLUGIN_PATH", "QML_IMPORT_PATH")
                            paths[key] = value
                shell_process = subprocess.Popen(["plasmashell", "--no-respawn"], env=paths,
                                                 stdout=plasma_log, stderr=subprocess.STDOUT)
            else:
                assert action == "is-active" and shell_process and shell_process.poll() is None

        kwin = subprocess.Popen(["kwin_wayland", "--virtual", "--no-lockscreen", "--no-global-shortcuts",
                                 "--no-kactivities", "--socket", SOCKET, "--width", "1440", "--height", "900",
                                 "--output-count", env["STORE_TEST_OUTPUTS"]],
                                env=env, stdout=kwin_log, stderr=subprocess.STDOUT)
        try:
            for _ in range(60):
                assert kwin.poll() is None
                if (home / "run" / SOCKET).is_socket() and marketplace.detect_system()["renderer"]:
                    break
                time.sleep(0.25)
            else:
                raise RuntimeError("Virtual KWin did not start with a detectable compositor")
            with patch.object(panels, "shell", shell):
                shell("start")
                panels.wait_ready()
                time.sleep(2)
                yield env
        finally:
            try:
                shell("stop")
            finally:
                stop(kwin)


def widgets():
    from store import panels
    return json.loads(panels.evaluate(
        "print(JSON.stringify(panels().map(p => p.widgets().map(w => w.type))));"))


def panel_locations():
    from store import panels
    return sorted(json.loads(panels.evaluate(
        "print(JSON.stringify(panels().map(p => [p.screen, p.location])));")))


def loaded(effect):
    return subprocess.check_output(["qdbus6", "org.kde.KWin", "/Effects",
                                    "org.kde.kwin.Effects.isEffectLoaded", effect], text=True).strip() == "true"


def no_packages(pacman, aur, log, gui):
    if pacman or aur:
        raise RuntimeError(f"Smoke test requires installed packages {pacman + aur}")


def check_plugins(env):
    subprocess.run([sys.executable, "-c", """
from PyQt6.QtWidgets import QApplication, QMenu, QStyleFactory
app = QApplication([])
style = QStyleFactory.create("CleanGlass")
assert style, QStyleFactory.keys()
app.setStyle(style)
menu = QMenu()
menu.addAction("Open")
menu.addAction("Close")
menu.show()
app.processEvents()
assert not menu.grab().isNull()
menu.close()
"""], env=env, check=True, timeout=15)
    assert loaded(EFFECT) and not loaded("blur")


def setting(filename, group, key):
    return subprocess.check_output(["kreadconfig6", "--file", filename, "--group", group, "--key", key],
                                   text=True).strip()


def install_previous(home, previous, log, full):
    """Exercise a trusted archived release with either a pack or individual installs."""
    from store import backend, legacy
    old_pack = "setup/liquid-glass"
    with patch.object(backend, "LOCAL_REPO", str(previous)):
        catalog = {i["id"]: i for i in backend.catalog()}
        pack = catalog[old_pack]
        if full:
            backend.install(old_pack, log, optional=pack["optional"], confirmed=True)
            return
        selected = pack["requires"] + [k for k in pack["optional"] if not k.startswith(("layout/", "wall/"))]
        backend.execute_plan(backend.preview(selected), log)
    # Mixed installations can already have Full Setup 1.x and Clean assets.
    # Seed only its payloads, with no untracked shell scripts or system writes.
    state = backend.load_state()
    for key, payloads in legacy.PAYLOADS.items():
        folder = PROJECT / "items" / key
        if key == "theme/clean-shell":
            subprocess.run([sys.executable, "-B", previous / "items" / key / "packages.py",
                            "install", home / ".local/share"], check=True)
        else:
            for source, target in payloads.items():
                dest = home / ".local/share" / target
                dest.parent.mkdir(parents=True, exist_ok=True)
                if (folder / source).is_dir():
                    shutil.copytree(folder / source, dest)
                else:
                    shutil.copy2(folder / source, dest)
        state[key] = {"version": "1.0", "tree": "v1"}
    state[THEME] = {"version": "1.3", "tree": "v1"}
    backend.save_state(state)


def exercise():
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    home = Path.home()
    if not (__debug__ and home.parent == Path("/tmp") and home.name.startswith("setup-store-plasma-")
            and os.environ["XDG_RUNTIME_DIR"] == f"{home}/run"
            and os.environ["DBUS_SESSION_BUS_ADDRESS"].split(",")[0] == f"unix:path={home}/run/test-bus"
            and os.environ["WAYLAND_DISPLAY"] == SOCKET and not os.getenv("DISPLAY")
            and shutil.which("systemctl") == f"{home}/bin/systemctl"):
        raise RuntimeError("Refusing to run outside the private test profile.")
    from store import backend, marketplace, panels, wallpaper
    from store.transaction import keys
    backend.install_packages = no_packages
    log_path = home / "build.log"

    def log(line):
        with log_path.open("a") as stream:
            print(line, file=stream)
        if line.startswith(("Preparing", "✓", "Rolling", "Restored", "──", "Fetching")):
            print(line)

    assert not backend.load_state() and backend.LOCAL_REPO == str(PROJECT)
    catalog = {i["id"]: i for i in backend.catalog()}
    theme = catalog[THEME]
    plan = backend.preview([THEME])
    no_packages(plan["pacman"], plan["aur"], log, False)
    assert not plan["confirmation"] and set(plan["edges"]) == {THEME, *theme["requires"]}
    assert all(catalog[key]["managed"] for key in plan["edges"] if key != THEME)
    splash = home / ".config/ksplashrc"
    splash.write_text("[KSplash]\nTheme=MySplash\n")
    darkly = home / ".config/darklyrc"
    darkly.write_text("[Personal]\nPreserveMe=yes\n")
    full = os.getenv("STORE_TEST_ALL_AT_ONCE") == "1"
    previous = os.getenv("STORE_TEST_PREVIOUS")
    if full:
        (home / ".config/kdeglobals").write_text("[General]\nColorScheme=BreezeDark\n[Icons]\nTheme=breeze-dark\n")
    with desktop(home):
        print("Environment", marketplace.detect_system())
        original = widgets()
        screens = int(os.environ["STORE_TEST_OUTPUTS"])
        actual = panels.evaluate("print(screenCount);")
        assert int(actual) == screens, f"Requested {screens} virtual screens, but Plasma reported {actual}"
        prior_locations = panel_locations()
        background = wallpaper.read()
        assert original and len(background) >= screens
        if previous:
            install_previous(home, Path(previous), log, full)
            plan = backend.preview([THEME])
            assert plan["replacements"] and bool(plan["confirmation"]) == full
            assert "fx/liquid-glass" not in plan["replacements"]
            assert "style/liquid-glass" not in plan["replacements"]
            backend.execute_plan(plan, log, confirmed=full, replace_conflicts=True)
            assert not set(theme["conflicts"]).intersection(backend.load_state())
            assert not (home / ".config/Kvantum/WhiteSurGlass").exists()
            assert not list((home / ".local/share/plasma/plasmoids").glob("org.liquidglass.*"))
            print("Verified retirement of the previous appearance and migration to Clean")
        else:
            backend.install(THEME, log)
        assert widgets() == original and splash.read_text() == "[KSplash]\nTheme=MySplash\n"
        assert panel_locations() == prior_locations
        assert set(backend.load_state()) == {THEME, *theme["requires"]}
        assert not backend.preview([THEME])["changes"]
        assert setting("darklyrc", "Personal", "PreserveMe") == "yes"
        assert setting("kwinrc", "TabBox", "LayoutName") == "org.achref.cleanshell"
        for mode in ("calm", "balanced"):
            backend.apply_custom(THEME, {"motion": mode}, log)
            assert setting("kwinrc", "Plugins", "wobblywindowsEnabled") == ("true" if mode == "balanced" else "false")
        for variant in ("light", "dark"):
            backend.apply_custom("theme/clean", {"variant": variant}, log)
            assert setting("kdeglobals", "KDE", "LookAndFeelPackage") == f"org.achref.clean{variant}.desktop"
            assert setting("kdeglobals", "KDE", "widgetStyle") == "CleanGlass"
            assert setting("kdeglobals", "General", "ColorScheme") == "Willow" + variant.title() + "Blur"
            assert setting("kdeglobals", "Icons", "Theme") == "Papirus-" + variant.title()
            assert setting("plasmarc", "Theme", "name") == "org.achref.cleanshell"
            subprocess.run([home / ".local/bin/setup-store-clean-sync"], check=True, timeout=15)
            assert setting("kwinrc", "Effect-better-blur-dx", "GlassLumaCeiling") == ("45" if variant == "dark" else "100")
            assert setting("kwinrc", "Effect-better-blur-dx", "ClearEdgeBars") == "false"
        assert all("Amy" in w["image"] for w in wallpaper.read().values())
        print(f"Verified Clean, both modes and motion presets with {screens} virtual display(s)")
    with desktop(home) as env:
        check_plugins(env)
        assert widgets() == original and panel_locations() == prior_locations
        print("Verified CleanGlass menus, KWin glass and original panel layout after login")
    fragment = home / ".config/plasma-workspace/env/setup-store-effect.sh"
    current = fragment.read_text()
    package = marketplace.detect_system()["packages"]["kwin"]
    fragment.write_text(current.replace(package, "0.0.0-0"))
    try:
        with desktop(home) as stale:
            assert "/native/effect/" not in stale.get("QT_PLUGIN_PATH", "") and not loaded(EFFECT)
            subprocess.run([home / ".local/bin/setup-store-glass-guard"], env=stale, check=True, timeout=30)
            assert loaded("blur")
            print("Verified fallback to standard blur after a simulated ABI change")
    finally:
        fragment.write_text(current)
    with desktop(home):
        assert loaded(EFFECT)
        backend.uninstall(THEME, log)
        if previous and not full:
            # The old individual installs stay independent after theme removal.
            state = backend.load_state()
            assert state and all(not record["automatic"] for record in state.values())
            backend.execute_plan(backend.preview(list(state), operation="remove"), log)
        assert widgets() == original and panel_locations() == prior_locations
        assert background == wallpaper.read(), (wallpaper.read(), background)
        assert not backend.load_state() and not loaded(EFFECT) and loaded("blur")
        assert not list((backend.DATA_DIR / "receipts").glob("*.json"))
        assert not list((home / ".config/plasma-workspace/env").glob("setup-store-*.sh"))
        assert splash.read_text() == "[KSplash]\nTheme=MySplash\n"
        assert setting("darklyrc", "Personal", "PreserveMe") == "yes"
        for name in ("kdeglobals", "kwinrc", "kdedefaults/kdeglobals", "kdedefaults/package",
                     "plasmarc", "kdedefaults/plasmarc"):
            path = home / ".config" / name
            if path.exists():
                assert not any(k in path.read_text() for k in ("org.achref.clean", "Willow", "CleanGlass",
                                                                "LiquidGlass", "WhiteSur", "better_blur_dx_local")), name
        if full:
            values = keys((home / ".config/kdeglobals").read_bytes())
            assert values.get("[Icons]\nTheme") == "breeze-dark"
            assert values.get("[General]\nColorScheme") == "BreezeDark"
        print("Verified restoration of desktop, wallpaper and KWin blur")


if __name__ == "__main__":
    if sys.argv[1:] == ["--child"]:
        exercise()
    else:
        parser = argparse.ArgumentParser(description=__doc__)
        parser.add_argument("--full", action="store_true", help="Start in Breeze Dark and include any legacy layout")
        parser.add_argument("--dual", action="store_true", help="Test with two virtual displays")
        parser.add_argument("--previous", type=Path, help="Migrate an explicitly trusted, archived 1.0 preview")
        run(**vars(parser.parse_args()))
