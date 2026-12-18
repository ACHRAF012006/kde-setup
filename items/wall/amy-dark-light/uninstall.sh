#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
dest="$HOME/.local/share/wallpapers/Amy-Dark and Light-Wallpaper"
[[ -d "$dest" ]] || exit 0
if [[ -L "$dest" || -n $(find "$dest" -type l -print -quit) ]] ||
   ! cmp -s wallpaper/metadata.json "$dest/metadata.json"; then
    echo "Refusing to remove an unknown wallpaper package at $dest." >&2
    exit 1
fi

# Match both Plasma's literal spaces and the Store's encoded file URLs.
# Leave every other screen and every non-image wallpaper plugin alone.
python3 - "$dest" <<'PY'
import json
from pathlib import Path
import subprocess
import sys

dest = Path(sys.argv[1])
urls = [str(dest), "file://" + str(dest), dest.as_uri()]
fallback = Path("/usr/share/wallpapers/Next")
if not fallback.is_dir():
    sys.exit("Cannot find Plasma's fallback wallpaper. Keep Amy installed until a fallback is available.")
script = "var current = " + json.dumps(urls) + ";" + r"""
desktops().forEach(function(d) {
    if (d.wallpaperPlugin !== "org.kde.image") return;
    d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    var image = d.readConfig("Image", "").replace(/\/$/, "");
    if (current.indexOf(image) >= 0) d.writeConfig("Image", "file:///usr/share/wallpapers/Next/");
});
"""
subprocess.run(["qdbus6", "org.kde.plasmashell", "/PlasmaShell",
                "org.kde.PlasmaShell.evaluateScript", script], check=True, timeout=15)
PY

# Never remove unrelated or locally edited pictures.
while IFS= read -r -d '' file; do
    target="$dest/${file#wallpaper/}"
    if cmp -s "$file" "$target"; then rm -- "$target"; fi
done < <(find wallpaper -type f -print0)
rmdir "$dest"/contents/{images,images_dark} "$dest/contents" "$dest" 2>/dev/null || true
