"""setup-store: KDE Plasma customization marketplace

  setup-store                        open the app
  setup-store list                   ✓ installed, ↑ update available
  setup-store info <id>              versions, compatibility, dependencies and owners
  setup-store preview <id>...        review a plan without applying changes (--json, --remove)
  setup-store install <id>...        install components or a complete theme
    --with <optional-id>             add a theme option (repeatable, saves the selection)
    --required-only                  drop optional components from this theme
    --force                          override hardware requirements
    --reinstall                      reapply a current item
    --confirm-layout                 explicitly approve panel replacement or restore
    --replace-conflicts              approve the listed incompatible items and dependent themes
  setup-store install --all          compatible bulk items, skipping opt-in customizations
  setup-store remove <id>...         uninstall and restore managed files and settings
  setup-store update [id]...         update all installed items or a specific theme/component
  setup-store rebuild <id>           recompile a native plugin
  setup-store rollback               recover interrupted changes
  setup-store self-update            update Setup Store
  setup-store sources <kind>         list things on this PC you can publish
  setup-store publish <kind> <path> <name> [description] [version]
  setup-store publish theme-pack <name> --required <id> [--optional <id>]...
    [--description TEXT] [--version VERSION] [--preview IMAGE] [--dry-run]
  setup-store repo [owner/name]      show or change the store repository

kinds: kwin-script kwin-effect widget global-theme splash plasma-theme color-scheme
       icon-theme cursor-theme wallpaper theme-pack
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys

from . import backend


def display_plan(plan):
    for row in plan["rows"]:
        labels = [row["reason"], "optional" if row["optional"] else ""]
        version = row["version"]
        if row["action"] == "Update":
            version = row["installedVersion"] + " → " + version
        print(f"  {row['action']:<11} {row['id']}  {version}  {' · '.join(filter(None, labels))}".rstrip())
    for label, key in (("pacman (administrator)", "pacman"), ("AUR", "aur"), ("Already installed", "present")):
        if plan[key]:
            print(label + " • " + ", ".join(plan[key]))
    for warning in plan["warnings"]:
        print("! " + warning)
    if plan["confirmation"]:
        print("! " + plan["confirmation"])


def operation(cmd, args):
    parser = argparse.ArgumentParser(prog=f"setup-store {cmd}")
    parser.add_argument("ids", nargs="*")
    parser.add_argument("--with", dest="optional", action="append")
    parser.add_argument("--required-only", action="store_true")
    parser.add_argument("--confirm-layout", action="store_true")
    parser.add_argument("--replace-conflicts", action="store_true")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--reinstall", action="store_true")
    if cmd == "preview":
        parser.add_argument("--json", action="store_true")
        parser.add_argument("--remove", action="store_true")
    opts = parser.parse_intermixed_args(args)
    ids = opts.ids
    items = backend.catalog()
    update_all = cmd == "update" and not ids
    if update_all:
        ids = [i["id"] for i in items if i["updateAvailable"] and i["compatible"]
               and not i["confirmation"] and not i["needsLayoutReview"]]
        for item in items:
            if item["updateAvailable"] and item["id"] not in ids:
                print(f"Review separately: {item['id']} " + " ".join(item["issues"]))
        if not ids:
            print("No automatic updates available.")
            return
    if not ids:
        raise backend.StoreError("Specify an item ID.")
    if cmd in {"update", "rebuild"}:
        for key in ids:
            item = next((i for i in items if i["id"] == key), None)
            if not item or not item["installed"]:
                raise backend.StoreError(f"{key} is not installed")
            if cmd == "rebuild" and not item["native"]:
                raise backend.StoreError(f"{key} is not a native plugin")
    selections = {}
    if opts.optional or opts.required_only:
        if len(ids) != 1 or (opts.optional and opts.required_only):
            raise backend.StoreError("Choose one theme and use either --with or --required-only.")
        current = next((i["selectedOptional"] for i in items if i["id"] == ids[0]), [])
        selections[ids[0]] = list(dict.fromkeys(current + opts.optional)) if opts.optional else []
    action = ("remove" if cmd in ("remove", "uninstall") or getattr(opts, "remove", False)
              else "update-all" if update_all else "force" if opts.force else "reinstall" if opts.reinstall
              else cmd if cmd in ("update", "rebuild") else "install")
    plan = backend.preview(ids, selections, action, items=items)
    if getattr(opts, "json", False):
        print(json.dumps(plan, ensure_ascii=False, indent=2))
    else:
        display_plan(plan)
    if cmd == "preview":
        return
    if plan["replacements"] and not opts.replace_conflicts:
        raise backend.StoreError("Cancelled. Review the removals and pass --replace-conflicts to approve them.")
    if plan["confirmation"] and not opts.confirm_layout:
        raise backend.StoreError("Cancelled. Pass --confirm-layout to explicitly approve these changes.")
    backend.execute_plan(plan, print, confirmed=opts.confirm_layout, replace_conflicts=opts.replace_conflicts)


def publish_theme(args):
    parser = argparse.ArgumentParser(prog="setup-store publish theme-pack")
    parser.add_argument("name")
    parser.add_argument("--required", action="append", required=True)
    parser.add_argument("--optional", action="append", default=[])
    parser.add_argument("--description", default="")
    parser.add_argument("--version", default="")
    parser.add_argument("--preview", default="")
    parser.add_argument("--dry-run", action="store_true")
    opts = parser.parse_args(args)
    if opts.dry_run:
        from .publishing import prepare
        draft = prepare("local", backend.catalog(), "theme-pack", "", opts.name, opts.description,
                        opts.version, required=opts.required, optional=opts.optional, preview=opts.preview)
        print(json.dumps(draft.manifest, ensure_ascii=False, indent=2))
        return
    print("Published as", backend.publish_theme(opts.name, opts.description, opts.version,
                                               opts.required, opts.optional, opts.preview, print))


def main(argv: list[str]) -> int:
    cmd, args = (argv[0], argv[1:]) if argv else ("help", [])
    try:
        if cmd == "list":
            items = backend.catalog()
            for cat in sorted({i["categoryLabel"] for i in items}):
                print(f"\n{cat}")
                for i in (i for i in items if i["categoryLabel"] == cat):
                    mark = "↑" if i["updateAvailable"] else ("✓" if i["installed"] else " ")
                    print(f"  {mark} {i['id']:<30} {i['name']}  {i['version']}")
        elif cmd == "info" and len(args) == 1:
            item = next((i for i in backend.catalog() if i["id"] == args[0]), None)
            if not item:
                raise backend.StoreError(f"No item {args[0]}")
            print(f"{item['name']} • {item['version']}\n{item['description']}")
            if item["installed"]:
                print("Installed", item["installedVersion"])
            for field in item["support"]:
                print(field["label"], field["value"])
            for field in ("requires", "optional", "selectedOptional", "installedDependencies", "usedBy",
                          "themes", "conflicts", "issues", "warnings"):
                if item[field]:
                    print(field, ", ".join(item[field]))
            for key, requirement in item["constraints"].items():
                print(f"  {key} {requirement}")
        elif cmd == "install" and args == ["--all"]:
            pending = [i for i in backend.catalog() if not i["installed"] or i["updateAvailable"]]
            todo = []
            for item in pending:
                if not item["compatible"] or item["manual"]:
                    print(f"  skipping {item['id']}: " + (", ".join(item["issues"]) or "opt-in item"))
                else:
                    todo.append(item["id"])
            if todo:
                backend.install_all(todo, print)
            else:
                print("Everything is installed and up to date.")
        elif cmd in ("install", "preview", "update", "rebuild", "remove", "uninstall"):
            operation(cmd, args)
        elif cmd == "rollback":
            from .engine import rollback
            rollback(print)
        elif cmd == "self-update":
            backend.self_update(print)
        elif cmd == "sources" and args:
            for s in backend.local_sources(args[0]):
                print(f"{s['label']}\n    {s['path']}")
        elif cmd == "publish" and args and args[0] == "theme-pack":
            publish_theme(args[1:])
        elif cmd == "publish" and len(args) >= 3:
            kind, path, name = args[:3]
            desc = args[3] if len(args) > 3 else ""
            version = args[4] if len(args) > 4 else ""
            print(backend.github_status()["message"])
            print("Published as", backend.publish(kind, path, name, desc, version, print))
        elif cmd == "repo":
            if args:
                backend.CONFIG_FILE.parent.mkdir(parents=True, exist_ok=True)
                backend.CONFIG_FILE.write_text(json.dumps({"repo": args[0]}))
            print(backend.repo_slug())
        else:
            print(__doc__)
            return 0 if cmd in ("help", "-h", "--help") else 1
    except (backend.StoreError, OSError, ValueError, subprocess.SubprocessError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0
