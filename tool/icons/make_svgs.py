"""Writes the GarageRunner SVG logo files, the wordmark outlined in Sora Bold.

usage (needs fonttools + brotli): make_svgs.py <Sora variable .woff2> <out dir>
The app copies drop the <title> and role attributes (flutter_svg ignores them).
"""
import sys
from pathlib import Path

from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

BLUE, NAVY, AMBER, WHITE, LILAC = '#3244F9', '#0E1330', '#FFB020', '#FFFFFF', '#8E9BFF'
TRACK = -0.02  # letter spacing, em

ARC = 'M87.6 36.9 A36 36 0 1 0 94.8 69.3'
NEEDLE = 'M60 60 L99.1 51.7'


def mark_body(arc, needle, hub=True):
    s = (f'<path d="{ARC}" fill="none" stroke="{arc}" stroke-width="13" stroke-linecap="round"/>'
         f'<path d="{NEEDLE}" stroke="{needle}" stroke-width="9" stroke-linecap="round"/>')
    if hub:
        s += f'<circle cx="60" cy="60" r="8.5" fill="{needle}"/>'
    return s


def tile():
    return f'<rect width="120" height="120" rx="28" fill="{BLUE}"/>' + mark_body(WHITE, AMBER)


def svg(w, h, body, label):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:g} {h:g}" '
            f'role="img" aria-label="{label}">'
            f'<title>{label}</title>{body}</svg>\n')


class Word:
    def __init__(self, font_path):
        f = TTFont(font_path)
        self.f = instantiateVariableFont(f, {'wght': 700})
        self.upm = self.f['head'].unitsPerEm
        self.cmap = self.f.getBestCmap()
        self.gs = self.f.getGlyphSet()
        self.cap = self.f['OS/2'].sCapHeight

    def paths(self, parts):
        """parts: [(text, colour)] -> (svg body, width, top, bottom) in font units, y down."""
        x = 0
        out = []
        bp = BoundsPen(self.gs)
        for text, colour in parts:
            pen = SVGPathPen(self.gs)
            for ch in text:
                g = self.cmap[ord(ch)]
                tp = TransformPen(pen, (1, 0, 0, -1, x, 0))
                self.gs[g].draw(tp)
                self.gs[g].draw(TransformPen(bp, (1, 0, 0, -1, x, 0)))
                x += self.gs[g].width + TRACK * self.upm
            out.append(f'<path fill="{colour}" d="{pen.getCommands()}"/>')
        x -= TRACK * self.upm
        xmin, ymin, xmax, ymax = bp.bounds
        return ''.join(out), xmax, ymin, ymax


def main(font, out):
    out.mkdir(parents=True, exist_ok=True)
    w = Word(font)
    files = {
        'logo-mark.svg': svg(120, 120, tile(), 'GarageRunner'),
        'logo-mark-white.svg': svg(120, 120, mark_body(WHITE, AMBER), 'GarageRunner'),
        'logo-mark-blue.svg': svg(120, 120, mark_body(BLUE, NAVY), 'GarageRunner'),
        'logo-mark-mono.svg': svg(120, 120, mark_body(NAVY, NAVY), 'GarageRunner'),
    }
    for name, garage, runner in (('light', NAVY, BLUE), ('dark', WHITE, LILAC)):
        body, width, top, bottom = w.paths([('Garage', garage), ('Runner', runner)])
        # Wordmark alone, cropped to the ink.
        files[f'logo-wordmark-{name}.svg'] = svg(
            width, bottom - top, f'<g transform="translate(0 {-top:g})">{body}</g>',
            'GarageRunner')
        # Horizontal lockup: the tile is 2.1 cap heights tall, centred on the caps.
        side = 2.1 * w.cap
        gap = 0.42 * w.upm
        s = side / 120
        mark_top = -w.cap / 2 - side / 2
        top2 = min(top, mark_top)
        bottom2 = max(bottom, mark_top + side)
        total_w = side + gap + width
        body2 = (f'<g transform="translate(0 {-top2:g})">'
                 f'<g transform="translate(0 {mark_top:g}) scale({s:g})">{tile()}</g>'
                 f'<g transform="translate({side + gap:g} 0)">{body}</g></g>')
        files[f'logo-{name}.svg'] = svg(total_w, bottom2 - top2, body2, 'GarageRunner')
    for n, t in files.items():
        (out / n).write_text(t, encoding='utf-8')
        print(n, len(t))


if __name__ == '__main__':
    main(sys.argv[1], Path(sys.argv[2]))
