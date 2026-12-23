#!/usr/bin/env python3
"""Dot-matrix wallpapers for nex-dots' dot-pixel style (original designs, monochrome).

    python3 wallpapers/dotgen.py [outdir]     (default ~/Pictures/Wallpapers/nex-dots)

Every design comes as <name>.png (light: black dots on paper white, used by day) and
<name>-night.png (dark: white dots on black). Drawn at 2x and scaled down for clean dots.
"""
import math, os, sys
from PIL import Image, ImageDraw

W, H = 1920, 1200
S = 2                      # supersampling
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/Pictures/Wallpapers/nex-dots")
INK_DARK, PAPER_DARK = (238, 238, 238), (6, 6, 6)
INK_LIGHT, PAPER_LIGHT = (18, 18, 18), (242, 242, 238)


def canvas(dark):
    return Image.new("RGB", (W * S, H * S), PAPER_DARK if dark else PAPER_LIGHT)


def dot(d, x, y, r, ink):
    if r <= 0.15: return
    d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=ink)


def save(img, name):
    img.resize((W, H), Image.LANCZOS).save(os.path.join(OUT, name + ".png"), optimize=True)


def halftone(dark):
    """A big sphere shaded with halftone dots, lit from the upper left."""
    img = canvas(dark); d = ImageDraw.Draw(img); ink = INK_DARK if dark else INK_LIGHT
    step = 16; cx, cy, R = W * 0.64, H * 0.56, H * 0.36
    lx, ly, lz = -0.55, -0.6, 0.58
    for y in range(step // 2, H, step):
        for x in range(step // 2, W, step):
            dx, dy = (x - cx) / R, (y - cy) / R
            q = dx * dx + dy * dy
            if q <= 1:
                dz = math.sqrt(1 - q)
                light = max(0, dx * lx + dy * ly + dz * lz)
                r = (step * 0.46) * (0.12 + 0.88 * light ** 1.3)
            else:
                r = 1.0                              # the faint field around it
            dot(d, x, y, r, ink)
    save(img, "dot-halftone" + ("-night" if dark else ""))


def field(dark):
    """An even dot field that swells towards the middle."""
    img = canvas(dark); d = ImageDraw.Draw(img); ink = INK_DARK if dark else INK_LIGHT
    step = 18
    for y in range(step // 2, H, step):
        for x in range(step // 2, W, step):
            t = math.hypot((x - W / 2) / (W / 2), (y - H / 2) / (H / 2))
            r = 1.0 + 5.2 * max(0, 1 - t) ** 2.2
            dot(d, x, y, r, ink)
    save(img, "dot-field" + ("-night" if dark else ""))


def wave(dark):
    """Rows of dots whose size rides two crossing waves."""
    img = canvas(dark); d = ImageDraw.Draw(img); ink = INK_DARK if dark else INK_LIGHT
    step = 14
    for y in range(step // 2, H, step):
        for x in range(step // 2, W, step):
            a = math.sin(x / W * math.pi * 2.2 + y / H * 1.4)
            b = math.sin(x / W * math.pi * 0.9 - y / H * 3.1 + 1.2)
            v = (a * 0.6 + b * 0.4 + 1) / 2
            band = math.exp(-((y / H - 0.55 - 0.18 * a) ** 2) / 0.02)
            r = 0.9 + 5.4 * (v ** 2) * band
            dot(d, x, y, r, ink)
    save(img, "dot-wave" + ("-night" if dark else ""))


def signal(dark):
    """Columns of dots stacked like a level meter, a quiet line of dots across."""
    img = canvas(dark); d = ImageDraw.Draw(img); ink = INK_DARK if dark else INK_LIGHT
    step = 16; base = H * 0.72
    for x in range(step // 2, W, step):
        h = 0.5 + 0.5 * math.sin(x * 0.011) * math.sin(x * 0.0037 + 0.8)
        n = int(6 + 26 * h ** 1.6)
        for y in range(step // 2, H, step):
            dot(d, x, y, 0.9, ink)                   # the faint matrix
        for k in range(n):
            y = base - k * step
            if y < step: break
            dot(d, x, y, step * 0.36 * (1 - 0.45 * k / max(1, n)), ink)
    save(img, "dot-signal" + ("-night" if dark else ""))


def text_logo(dark):
    """The word "nex" set in big dots on a faint grid."""
    img = canvas(dark); d = ImageDraw.Draw(img); ink = INK_DARK if dark else INK_LIGHT
    step = 16
    mid = tuple(int(a * 0.22 + b * 0.78) for a, b in zip(ink, PAPER_DARK if dark else PAPER_LIGHT))
    for y in range(step // 2, H, step):
        for x in range(step // 2, W, step):
            dot(d, x, y, 0.9, mid)
    rows = ["x.xx...xxx..x...x",
            "xx..x.x...x..x.x.",
            "x...x.xxxxx...x..",
            "x...x.x......x.x.",
            "x...x..xxx..x...x"]
    grid = step * 2                                          # every big dot sits on the faint ones
    x0 = step // 2 + round((W - (len(rows[0]) - 1) * grid) / 2 / step) * step
    y0 = step // 2 + round((H - (len(rows) - 1) * grid) / 2 / step) * step
    for j, row in enumerate(rows):
        for i, c in enumerate(row):
            if c == "x": dot(d, x0 + i * grid, y0 + j * grid, grid * 0.38, ink)
    save(img, "dot-text" + ("-night" if dark else ""))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for f in (halftone, field, wave, signal, text_logo):
        for dark in (False, True):
            f(dark)
    print("wrote", sorted(os.listdir(OUT)))
