"""Build KSvg nine-slice frames. Only straight edges stretch with the widget."""
from pathlib import Path

PALETTE = {"Background": "#202123", "Text": "#eef3fa", "Highlight": "#38b3ef",
           "NegativeText": "#fa765d"}


class Sheet:
    def __init__(self):
        self.parts = []
        self.row = 0

    def frame(self, state, color, opacity, radius, border=0, rail=None, margin=None, glass=False):
        prefix = state + "-" if state else ""
        r = radius
        paint = f'class="ColorScheme-{color}" fill="currentColor" fill-opacity="{opacity}"'
        # Draw the upper left quadrant and upper edge, then rotate for each side.
        for i, (corner, edge) in enumerate(zip(
                ("topleft", "topright", "bottomright", "bottomleft"),
                ("top", "right", "bottom", "left"))):
            # Illumination falls from the upper edge. Keep one logical pixel
            # around the corner arcs so the highlights survive nine-slicing.
            line = (0.44, 0.22, 0.12, 0.25)[i] if glass else border
            tint = 'fill="#ffffff"' if glass else 'class="ColorScheme-Text" fill="currentColor"'
            transform = f'translate(0 {self.row}) rotate({90*i} {2*r} {2*r})'
            arc = f'M0 {r} A{r} {r} 0 0 1 {r} 0'
            self.parts.append(f'<g id="{prefix}{corner}" transform="{transform}">'
                              f'<path {paint} d="{arc} V{r} Z"/>')
            if line:
                self.parts.append(f'<path {tint} fill-opacity="{line}" '
                                  f'd="{arc} v1 A{r-1} {r-1} 0 0 0 1 {r} Z"/>')
            self.parts.append('</g>')
            self.parts.append(f'<g id="{prefix}{edge}" transform="{transform}">'
                              f'<rect {paint} x="{r}" width="{2*r}" height="{r}"/>')
            if line:
                self.parts.append(f'<rect {tint} fill-opacity="{line}" x="{r}" width="{2*r}" height="1"/>')
            if rail and rail[0] == edge:
                _, ink, alpha, thickness = rail
                self.parts.append(f'<rect class="ColorScheme-{ink}" fill="currentColor" '
                                  f'fill-opacity="{alpha}" x="{r}" width="{2*r}" '
                                  f'height="{thickness}"/>')
            self.parts.append('</g>')
            if margin is not None:
                self.parts.append(f'<rect id="{prefix}hint-{edge}-margin" x="68" y="{self.row+i*12}" '
                                  f'width="{margin}" height="{margin}"/>')
        self.parts.append(f'<rect id="{prefix}center" {paint} x="{r}" y="{self.row+r}" '
                          f'width="{2*r}" height="{2*r}"/>')
        self.row += max(4*r, 48)

    def save(self, path):
        css = ''.join(f'.ColorScheme-{key} {{color:{value};}}' for key, value in PALETTE.items())
        path.parent.mkdir(exist_ok=True)
        path.write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="96" height="{self.row}">\n'
                        f'<style id="current-color-scheme" type="text/css">{css}</style>\n'
                        + '\n'.join(self.parts) + '\n</svg>\n')


def generate(style: Path):
    widgets = style / "widgets"
    tasks = Sheet()
    for direction, edge in [("", "bottom"), ("north-", "top"), ("west-", "left"), ("east-", "right")]:
        for state, ink, tint, alpha, size in [
                ("normal", "Text", .025, .55, 2), ("minimized", "Text", 0, .36, 1),
                ("focus", "Highlight", .22, 1, 3), ("attention", "NegativeText", .26, 1, 3),
                ("hover", "Highlight", .14, .76, 2), ("progress", "Highlight", .4, 1, 3)]:
            tasks.frame(direction + state, ink, tint, 8, rail=(edge, ink, alpha, size), margin=3)
    for i, edge in enumerate(("top", "right", "bottom", "left")):
        tasks.parts.append(f'<path id="group-expander-{edge}" class="ColorScheme-Text" '
                           f'fill="currentColor" transform="translate(80 {16*i}) rotate({90*i} 5 5)" '
                           'd="M0 7 L5 2 L10 7 L8 9 L5 6 L2 9 Z"/>')
    tasks.save(widgets / "tasks.svg")

    pager = Sheet()
    pager.frame("normal", "Text", .07, 5, .15)
    pager.frame("hover", "Highlight", .18, 5, .32)
    pager.frame("active", "Highlight", .32, 5, .28, ("bottom", "Highlight", 1, 2))
    pager.save(widgets / "pager.svg")

    items = Sheet()
    for state, tint in [("normal", .12), ("hover", .18), ("selected", .26), ("selected+hover", .34)]:
        rail = ("bottom", "Highlight", .95, 2) if state.startswith("selected") else None
        items.frame(state, "Highlight", tint, 7, .12, rail, margin=4)
    items.save(widgets / "viewitem.svg")

    for name, radius, margin in [("widgets/panel-background", 16, 5), ("dialogs/background", 16, 10)]:
        surface = Sheet()
        surface.frame("", "Background", .68 if name.startswith("widgets") else .80, radius, margin=margin, glass=True)
        surface.frame("mask", "Background", 1, radius)
        if name.startswith("widgets"):
            surface.frame("thick", "Background", .88, radius, margin=margin, glass=True)
        surface.save(style / (name + ".svg"))
        # Plasma requests opaque artwork when adaptive transparency is off.
        solid = Sheet()
        solid.frame("", "Background", 1, radius, .16, margin=margin)
        solid.frame("mask", "Background", 1, radius)
        (style / "opaque").mkdir(exist_ok=True)
        solid.save(style / "opaque" / (name + ".svg"))
