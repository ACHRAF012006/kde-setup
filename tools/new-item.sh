#!/usr/bin/env bash
# Start a new store item on its own branch:  tools/new-item.sh ks/my-script
# Categories: app/ ks/ fx/ theme/ widget/ wall/ setup/
set -euo pipefail
branch="${1:?usage: tools/new-item.sh <category>/<name>   e.g. ks/my-script}"
[[ "$branch" == */* ]] || { echo "Branch must look like <category>/<name>" >&2; exit 1; }
repo="$(git rev-parse --show-toplevel)"
dir="$repo/../$(basename "$repo")-${branch//\//-}"
git -C "$repo" worktree add --orphan -b "$branch" "$dir"
name="${branch#*/}"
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
echo "Created $dir on branch $branch."
echo "Add your files, then:  cd \"$dir\" && git add -A && git commit -m \"Add $branch\" && git push -u origin $branch"
