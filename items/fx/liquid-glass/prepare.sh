#!/usr/bin/env bash
set -euo pipefail
scheme=$(kreadconfig6 --file kdeglobals --group General --key ColorScheme)
python3 - "$scheme" <<'PY'
import json, os, sys
from pathlib import Path
source = Path(os.environ["STORE_SOURCE_GLASS"])
stage = Path(os.environ["STORE_STAGE"])
settings = dict(line.split("=", 1) for line in (source/"glass-settings.conf").read_text().splitlines()
                if line and not line.startswith("#"))
# Match the Clean Shell masks. Retain the frost on edge panels and soften
# refraction so narrow text and task indicators remain readable.
settings.update(GlassCornerRadius="16", DockCornerRadius="16", RefractionCornerRadius="16",
                RefractionStrength="14", RimStrength="84", RimWidth="10", Saturation="116",
                ClearEdgeBars="false")
if "dark" not in sys.argv[1].lower():
    settings.update(GlassLumaCeiling="100", GlassShadeTop="0", GlassShadeBottom="0", ClearEdgeBars="false")
# Match the radius of the companion style if it is selected.
if "style/liquid-glass" in json.loads(os.environ["STORE_COMPONENTS"]):
    settings["MenuCornerRadius"] = "16"
(stage/"settings.json").write_text(json.dumps({"kwinrc": {"Effect-better-blur-dx": settings}}))
PY
cat > "$STORE_STAGE/guard.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Clean Glass compatibility check
Exec="$HOME/.local/bin/setup-store-glass-guard"
OnlyShowIn=KDE;
NoDisplay=true
X-KDE-autostart-phase=2
EOF
