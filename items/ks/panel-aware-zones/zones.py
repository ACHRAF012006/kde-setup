"""Adapt the installed KZones in place without replacing other customizations."""
from pathlib import Path
import sys

path = Path.home() / ".local/share/kwin/scripts/kzones/contents/ui/main.qml"
if not path.is_file():
    sys.exit("Install KZones first.")
changes = [
    ("Workspace.clientArea(KWin.FullScreenArea,", "Workspace.clientArea(KWin.MaximizeArea,"),
    ("const zoneX = ((zone.x / 100) * (clientArea", "const zoneX = clientArea.x + ((zone.x / 100) * (clientArea"),
    ("const zoneY = ((", "const zoneY = clientArea.y + (("),
]
for axis, size in [('x', 'width'), ('y', 'height')]:
    changes.extend([
        (f"zoneGeometry.{axis} <= halfPadding ) {{ zoneGeometry.{axis} = 0;",
         f"zoneGeometry.{axis} <= clientArea.{axis} + halfPadding ) {{ zoneGeometry.{axis} = clientArea.{axis};"),
        (f">= clientArea.{size} - halfPadding", f">= clientArea.{axis} + clientArea.{size} - halfPadding"),
    ])
source = path.read_text()
result = source
for before, after in changes:
    if sys.argv[1] == 'restore':
        before, after = after, before
    if result.count(after) == 1 and before not in result:
        continue
    if result.count(before) != 1:
        sys.exit("Unexpected KZones version. No files changed.")
    result = result.replace(before, after)
if source != result:
    path.write_text(result)
    print("Log back in and re-snap existing windows.")
