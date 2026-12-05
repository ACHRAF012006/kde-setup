"""setup-store command line:  setup-store list | install <item> | remove <item> | update | repo [owner/name]"""
from __future__ import annotations

import json
import sys

from . import backend


def main(argv: list[str]) -> int:
    cmd, args = (argv[0], argv[1:]) if argv else ("help", [])
    try:
        if cmd == "list":
            items = backend.catalog()
            for cat in sorted({i["categoryLabel"] for i in items}):
                print(f"\n{cat}")
                for i in (i for i in items if i["categoryLabel"] == cat):
                    mark = "↑" if i["updateAvailable"] else ("✓" if i["installed"] else " ")
                    print(f"  {mark} {i['branch']:<24} {i['name']}  {i['version']}")
        elif cmd == "install" and args:
            for b in args:
                backend.install(b, print)
        elif cmd in ("remove", "uninstall") and args:
            for b in args:
                backend.uninstall(b, print)
        elif cmd == "update":
            todo = [i["branch"] for i in backend.catalog() if i["updateAvailable"]]
            if not todo:
                print("Everything is up to date.")
            for b in todo:
                backend.install(b, print)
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
