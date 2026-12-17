#!/usr/bin/env bash
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kde-setup/workspace-counter"
mkdir -p "$state"
mode=off
if [[ $1 != uninstall ]]; then
    mode=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("panels","manual"))' "$1")
fi
case "$mode" in
    manual) mode=off ;;
    all|off) ;;
    *) exit 2 ;;
esac
owned=$(python3 - "$state/panels.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
ids = json.loads(p.read_text()) if p.exists() else []
if not isinstance(ids, list) or not all(type(i) is int for i in ids):
    sys.exit("Invalid panel state")
print(json.dumps(ids))
PY
)
if [[ $mode == off && $owned == '[]' ]]; then exit 0; fi
result=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
const owned = $owned;
const keep = [];
const plugin = 'local.workspace.counter';
for (const p of panels()) {
    const widgets = p.widgets();
    const existing = widgets.filter(w => w.type === plugin);
    for (const w of existing) {
        if (!owned.includes(w.id)) continue;
        if ('$mode' === 'off') w.remove();
        else keep.push(w.id);
    }
    if ('$mode' !== 'all' || existing.length || p.locked) continue;
    const tasks = widgets.find(w => ['org.kde.plasma.icontasks','org.kde.plasma.taskmanager'].includes(w.type));
    if (!tasks || !['top','bottom'].includes(p.location)) continue;
    const w = p.addWidget(plugin);
    if (w) {
        keep.push(w.id);
        w.index = tasks.index;
    }
}
print(JSON.stringify(keep));")
python3 -c 'import json,sys; ids=json.loads(sys.argv[1]); assert isinstance(ids,list) and all(type(i) is int for i in ids)' "$result"
printf '%s\n' "$result" > "$state/panels.json"
