"""setup-store: KDE Plasma customization store

  setup-store                        open the app
  setup-store list                   everything in the store (✓ installed, ↑ update available)
  setup-store install <id>...        install items (and what they need), e.g. ks/winsnap
  setup-store review <theme>         preview a theme's components, updates and packages
  setup-store install <theme> --core install just the required theme components
  setup-store install <theme> --with <id>...   choose specific optional components
  setup-store install --all          install everything not installed yet, update the rest
                                     (skips what this PC can't use: no Wi-Fi, not a laptop…)
  setup-store remove <id>...         uninstall items
  setup-store update                 update everything installed
  setup-store self-update            update the Setup Store app itself
  setup-store sources <kind>         things on this PC you can publish
  setup-store publish <kind> <path> <name> [description] [version]
                                     package something from this PC and push it to the store
  setup-store repo [owner/name]      show or change the store repository

kinds: kwin-script kwin-effect widget global-theme splash plasma-theme color-scheme
       icon-theme cursor-theme wallpaper
"""
from __future__ import annotations

import json
import sys

from . import backend


def _review(args: list[str], install: bool) -> None:
    theme = args[0]
    if len(args) == 1:
        optional = None
    elif args[1:] == ["--core"]:
        optional = []
    elif len(args) > 2 and args[1] == "--with":
        optional = args[2:]
    else:
        raise backend.StoreError("Choose --core or --with followed by optional component IDs.")
    plan = backend.theme_plan(backend.catalog(), theme, backend.detect_hardware(), optional)
    for row in plan["rows"]:
        action = "update" if row["updateAvailable"] else "keep" if row["installed"] else "install"
        print(f"  {action if row['selected'] else 'skip':7} {row['id']:<32} "
              + (row["reason"] or ("required" if row["required"] else "optional")))
        if row["notice"] and row["id"] in plan["pending"]:
            print(" " * 10 + row["notice"])
    if plan["packages"]:
        print("Package requirements:", ", ".join(plan["packages"]))
    if plan["problems"]:
        raise backend.StoreError("\n".join(plan["problems"]))
    if install:
        backend.install(theme, print, optional=plan["optional"], token=plan["token"])


def main(argv: list[str]) -> int:
    cmd, args = (argv[0], argv[1:]) if argv else ("help", [])
    try:
        if cmd == "list":
            items = backend.catalog()
            for cat in sorted({i["categoryLabel"] for i in items}):
                print(f"\n{cat}")
                for i in (i for i in items if i["categoryLabel"] == cat):
                    mark = "↑" if i["updateAvailable"] else ("✓" if i["installed"] else " ")
                    print(f"  {mark} {i['id']:<28} {i['name']}  {i['version']}")
        elif args and (cmd == "review" or (cmd == "install" and len(args) > 1 and args[1].startswith("--"))):
            _review(args, cmd == "install")
        elif cmd == "install" and args == ["--all"]:
            hw = backend.detect_hardware()
            pending = [i for i in backend.catalog() if i["kind"] != "theme-pack"
                       and (not i["installed"] or i["updateAvailable"])]
            for i in pending:
                if not backend.fits(i, hw):
                    print(f"  skipping {i['id']}: " + ", ".join(backend.HARDWARE[h] for h in i["hardware"] if not hw.get(h)).lower())
            todo = [i["id"] for i in pending if backend.fits(i, hw)]
            if not todo:
                print("Everything is installed and up to date.")
            else:
                backend.install_all(todo, print)
        elif cmd == "install" and len(args) == 2 and args[0] == "--force":
            backend.install(args[1], print, force=True)
        elif cmd == "install" and args:
            for i in args:
                backend.install(i, print)
        elif cmd in ("remove", "uninstall") and args:
            for i in args:
                backend.uninstall(i, print)
        elif cmd == "update":
            todo = [i["id"] for i in backend.catalog() if i["updateAvailable"]]
            if not todo:
                print("Everything is up to date.")
            for i in todo:
                backend.install(i, print)
        elif cmd == "self-update":
            backend.self_update(print)
        elif cmd == "sources" and args:
            for s in backend.local_sources(args[0]):
                print(f"{s['label']}\n    {s['path']}")
        elif cmd == "publish" and len(args) >= 3:
            kind, path, name = args[:3]
            desc = args[3] if len(args) > 3 else ""
            version = args[4] if len(args) > 4 else ""
            print(backend.github_status()["message"])
            print("Published as", backend.publish(kind, path, name, desc, version, print))
        elif cmd == "repo":
            if args:
                backend.CONFIG_FILE.write_text(json.dumps({"repo": args[0]}))
            print(backend.repo_slug())
        else:
            print(__doc__)
            return 0 if cmd in ("help", "-h", "--help") else 1
    except backend.StoreError as e:
        print(f"error: {e}", file=sys.stderr)
        return 1
    return 0
