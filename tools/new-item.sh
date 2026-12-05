#!/usr/bin/env bash
# Start a new store item by hand:  tools/new-item.sh ks/my-script
# (Usually easier: the app's Publish button packages things for you.)
# Categories: app ks fx theme widget wall setup
set -euo pipefail
item="${1:?usage: tools/new-item.sh <category>/<name>   e.g. ks/my-script}"
[[ "$item" == */* ]] || { echo "Use <category>/<name>" >&2; exit 1; }
dir="$(git rev-parse --show-toplevel)/items/$item"
[[ -e "$dir" ]] && { echo "$dir already exists" >&2; exit 1; }
mkdir -p "$dir"
name="${item#*/}"
cat > "$dir/store.json" <<JSON
{
  "name": "${name//-/ }",
  "description": "What it does, in a sentence or two.",
  "icon": "package-x-generic",
  "version": "1.0",
  "author": "$(git config user.name || echo you)",
  "license": "GPL-3.0-or-later",
  "requires": [],
  "packages": { "pacman": [], "aur": [] }
}
JSON
printf '#!/usr/bin/env bash\nset -euo pipefail\ncd "$(dirname "$0")"\n# copy files into $HOME and apply settings here (no sudo: list packages in store.json)\n' > "$dir/install.sh"
printf '#!/usr/bin/env bash\nset -euo pipefail\n# undo what install.sh did\n' > "$dir/uninstall.sh"
chmod +x "$dir"/*.sh
echo "Created $dir. Add your files, then commit and push."
