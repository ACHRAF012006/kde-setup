"""Build the upstream rounded menu contour on Darkly and the active KDE palette."""
# SPDX-License-Identifier: GPL-3.0-only
import json
import sys
from pathlib import Path

project = Path(sys.argv[1])
path = project / "menu_style.cpp"
source = path.read_text()


def replace(start, end, implementation):
    """Fail closed if a future upstream no longer has the expected section."""
    global source
    begin = source.index(start)
    finish = source.index(end, begin)
    source = source[:begin] + implementation + source[finish:]


# Use Qt's actual menu foreground and background. Keep the native drawing of
# items, checkmarks, shortcuts and submenus, plus the upstream blur mask.
replace("// Kvantum's theme name", "int luma(", "")
replace("        const QString theme = kvantumTheme();", "    void drawControl(",
        """        return true;
    }
""")
replace("            const QColor text = menuTextColor(", "            if (item",
        """            const QColor text = option->palette.color(QPalette::WindowText);
""")
replace("    int pixelMetric(", "    void drawPrimitive(", "")
replace("        // Let Kvantum resolve", "        const QRectF surface",
        """        const bool translucent = widget->testAttribute(Qt::WA_TranslucentBackground);
        QColor body = option->palette.color(QPalette::Window);
        if (translucent) body.setAlphaF(body.lightnessF() < 0.5 ? 0.82 : 0.88);
        const qreal shadow = 0;
""")
source = source.replace("sample.pixelColor(0, 0)", "body")
source = source.replace('key.compare("LiquidGlass"', 'key.compare("CleanGlass"')
source = source.replace('QStyleFactory::create("kvantum")', 'QStyleFactory::create("Darkly")')
if 'create("Darkly")' not in source or 'key.compare("CleanGlass"' not in source:
    raise SystemExit("Unexpected upstream menu factory. Check the pinned revision.")
path.write_text("// Clean Glass adaptation for Darkly and Willow by achref, 2026-12-16.\n" + source)
(project / "menu_style.json").write_text(json.dumps({"Keys": ["CleanGlass"]}) + "\n")
cmake = project / "CMakeLists.txt"
cmake.write_text(cmake.read_text().replace("liquidglassstyle", "cleanglassstyle")
                 .replace("LiquidGlassMenuStyle", "CleanGlassMenuStyle"))
