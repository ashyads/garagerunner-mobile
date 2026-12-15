"""Draws the GarageRunner mark (speedometer G) and writes every icon size.

Usage (needs Pillow):
    python tool/icons/make_icons.py mobile .          # Android + iOS icons
    python tool/icons/make_icons.py splash .          # launch screen marks
    python tool/icons/make_icons.py web <out dir>     # favicon, touch icons

Geometry is in the canvas's 120-unit box: arc centre (60, 60), radius 36,
stroke 13, open from -39.9 deg to 15 deg; needle (60,60)->(99.1,51.7),
stroke 9; hub radius 8.5. Everything is drawn 8x oversize, then reduced.
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

BLUE = (50, 68, 249)      # #3244F9, the app and dashboard primary
NAVY = (14, 19, 48)       # #0E1330
AMBER = (255, 176, 32)    # #FFB020
WHITE = (255, 255, 255)
SS = 8                    # supersampling


def draw_mark(px, *, tile, rounded, arc_col, needle_col, scale_units=None,
              heavy=False, hub=True):
    """Returns an RGBA image px x px.

    tile: background colour or None (transparent).
    rounded: corner radius as a share of the side (28/120), or 0.
    scale_units: how many px one canvas unit takes (default px/120), with the
    arc centre kept in the middle of the image.
    heavy: thicker strokes for 24 px and below.
    """
    big = px * SS
    im = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    if tile is not None:
        r = int(big * rounded)
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=r, fill=tile + (255,))
    u = (scale_units or px / 120) * SS
    cx = cy = big / 2

    def pt(x, y):
        return (cx + (x - 60) * u, cy + (y - 60) * u)

    arc_w = (17 if heavy else 13) * u
    needle_w = (13 if heavy else 9) * u
    ro = 36 * u + arc_w / 2
    # PIL draws arcs clockwise (screen) from start to end; the G runs from
    # the lower opening (15 deg) round the top back to -39.9 deg.
    d.arc([cx - ro, cy - ro, cx + ro, cy + ro], start=15, end=320.1,
          fill=arc_col + (255,), width=round(arc_w))
    for ang in (15, -39.9):
        a = math.radians(ang)
        ex, ey = cx + 36 * u * math.cos(a), cy + 36 * u * math.sin(a)
        rr = arc_w / 2
        d.ellipse([ex - rr, ey - rr, ex + rr, ey + rr], fill=arc_col + (255,))
    x0, y0 = pt(60, 60)
    x1, y1 = pt(99.1, 51.7)
    d.line([x0, y0, x1, y1], fill=needle_col + (255,), width=round(needle_w))
    for (x, y) in ((x0, y0), (x1, y1)):
        rr = needle_w / 2
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=needle_col + (255,))
    if hub:
        rr = (10 if heavy else 8.5) * u
        d.ellipse([x0 - rr, y0 - rr, x0 + rr, y0 + rr], fill=needle_col + (255,))
    return im.resize((px, px), Image.LANCZOS)


def app_icon(px, rounded=28 / 120):
    return draw_mark(px, tile=BLUE, rounded=rounded, arc_col=WHITE,
                     needle_col=AMBER, heavy=px <= 24, hub=px > 16)


def opaque(im):
    bg = Image.new('RGB', im.size, BLUE)
    bg.paste(im, mask=im.split()[3])
    return bg


def mobile(root: Path):
    res = root / 'android/app/src/main/res'
    dens = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
    for name, k in dens.items():
        # Legacy icon: the rounded tile, as before.
        app_icon(round(48 * k)).save(res / f'mipmap-{name}/ic_launcher.png')
        # Adaptive foreground: 108 dp, the mark inside the 66 dp safe circle.
        fg = round(108 * k)
        draw_mark(fg, tile=None, rounded=0, arc_col=WHITE, needle_col=AMBER,
                  scale_units=0.70 * k).save(
            res / f'mipmap-{name}/ic_launcher_foreground.png')
    ios = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    meta = json.loads((ios / 'Contents.json').read_text())
    for img in meta['images']:
        side = float(img['size'].split('x')[0]) * int(img['scale'][0])
        # iOS rounds the corners itself and wants no transparency.
        opaque(app_icon(round(side), rounded=0)).save(ios / img['filename'])


def splash_mark(px):
    """The white-and-amber mark alone, for the brand-blue launch screen."""
    return draw_mark(px, tile=None, rounded=0, arc_col=WHITE,
                     needle_col=AMBER)


def splash(root: Path):
    # Android (before 12): a 120 dp mark centred on the blue window.
    res = root / 'android/app/src/main/res'
    dens = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}
    for name, k in dens.items():
        d = res / f'drawable-{name}'
        d.mkdir(exist_ok=True)
        splash_mark(round(120 * k)).save(d / 'splash_mark.png')
    # iOS: the same mark at 120 pt.
    ios = root / 'ios/Runner/Assets.xcassets/LaunchImage.imageset'
    for name, k in (('LaunchImage.png', 1), ('LaunchImage@2x.png', 2),
                    ('LaunchImage@3x.png', 3)):
        splash_mark(120 * k).save(ios / name)


def web(out: Path):
    out.mkdir(parents=True, exist_ok=True)
    full = opaque(app_icon(180, rounded=0))
    full.save(out / 'apple-touch-icon.png')
    for s in (192, 512):
        app_icon(s).save(out / f'icon-{s}.png')
    sizes = [16, 32, 48]
    frames = [app_icon(s) for s in sizes]
    frames[-1].save(out / 'favicon.ico', sizes=[(s, s) for s in sizes],
                    append_images=frames[:-1])
    app_icon(1024).save(out / 'logo-mark-1024.png')


if __name__ == '__main__':
    what, path = sys.argv[1], Path(sys.argv[2])
    {'mobile': mobile, 'splash': splash, 'web': web}[what](path)
    print('wrote', what, path)
