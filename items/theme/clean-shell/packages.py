"""Stage both native packages, leaving selections to System Settings."""
import shutil
import sys
import tempfile
from pathlib import Path

from frames import generate


def main(action, root):
    packages = {"style": "plasma/desktoptheme", "switcher": "kwin/tabbox"}
    targets = {src: root / folder / "org.achref.cleanshell" for src, folder in packages.items()}
    marker = ".clean-shell-owned"
    for target in targets.values():
        if target.is_symlink() or (target.exists() and not (target / marker).is_file()):
            sys.exit(f"Refusing to replace unmanaged package {target}")
    if action == "remove":
        import selection
        selection.configure(dict.fromkeys(selection.KEYS, False))
        for target in targets.values():
            if target.exists():
                shutil.rmtree(target)
        selection.STATE.unlink(missing_ok=True)
        return
    if action != "install":
        sys.exit("Expected install or remove")
    root.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=root) as tmp:
        for src in targets:
            stage = Path(tmp) / src
            shutil.copytree(Path(__file__).parent / src, stage)
            (stage / marker).touch()
        generate(Path(tmp) / "style")
        backups = {}
        installed = []
        try:
            for src, target in targets.items():
                target.parent.mkdir(parents=True, exist_ok=True)
                if target.exists():
                    backup = Path(tmp) / (src + ".old")
                    target.rename(backup)
                    backups[target] = backup
                (Path(tmp) / src).rename(target)
                installed.append(target)
        except OSError:
            for target in reversed(installed):
                shutil.rmtree(target)
            for target, backup in backups.items():
                backup.rename(target)
            raise


if __name__ == "__main__":
    main(sys.argv[1], Path(sys.argv[2]))
