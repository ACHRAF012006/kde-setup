#!/usr/bin/env bash
set -euo pipefail
# Use the pinned release's artwork under its own name so upgrades of Breeze cannot change it.
cp -a "$STORE_SOURCE_BREEZE/wallpapers/Next" "$STORE_STAGE/HanabiStore"
python3 - "$STORE_STAGE/HanabiStore/metadata.json" <<'PY'
import json, sys
from pathlib import Path
path = Path(sys.argv[1])
meta = json.loads(path.read_text())
for key in list(meta['KPlugin']):
    if key.startswith('Name['):
        del meta['KPlugin'][key]
meta['KPlugin'].update(Id="HanabiStore", Name="Hanabi (Setup Store)")
path.write_text(json.dumps(meta, indent=2, ensure_ascii=False))
PY
