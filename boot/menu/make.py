#!/usr/bin/env python3
"""Draws what the boot menu needs. Needs numpy, Pillow, fontTools and grub-mkfont.

GRUB's letters have no greys, so Doto is set dot by dot here: every dot a whole number of pixels, every gap one."""
import math, pathlib, subprocess, sys, tempfile
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw
here = pathlib.Path(__file__).parent
sys.path.insert(0, str(here.parent / "splash"))
from make import ball, EDGE

INK, PAPER = (239, 239, 239), (10, 10, 10)
HEIGHTS = (1080, 1200, 1440, 1600, 2160)             # of screens; the backdrop is for one of them, others are scaled
RING, TICKS = 0.2343, 64                              # radius of the countdown, in screen heights; see theme.txt

def letters():
    font = TTFont(here.parent / "login/Doto.ttf")
    glyphs, cmap = font.getGlyphSet(), font.getBestCmap()
    for code in range(0x20, 0x7f):
        pen, dots, points = DecomposingRecordingPen(glyphs), set(), []
        glyphs[cmap[code]].draw(pen)
        for op, args in pen.value:
            if op == "moveTo": points = [args[0]]
            elif op in ("closePath", "endPath"):
                xs, ys = [p[0] for p in points], [p[1] for p in points]
                dots.add((int((min(xs) + max(xs)) / 2 // 100), int((min(ys) + max(ys)) / 2 // 100)))
            else: points += [p for p in args if p]
        yield code, {".": {(2, 0), (3, 0), (2, 1), (3, 1)}, ",": {(2, 0), (3, 0), (2, 1), (3, 1), (2, -1)}, ":": {(2, 1), (3, 1), (2, 4), (3, 4)}}.get(chr(code), dots)     # Doto's are crosses
    # what GRUB draws its own frames and hints with
    across, down = {(x, 2) for x in range(-1, 6)}, {(2, y) for y in range(-2, 8)}
    right, left, up, low = {(x, 2) for x in range(2, 6)}, {(x, 2) for x in range(-1, 3)}, {(2, y) for y in range(2, 8)}, {(2, y) for y in range(-2, 3)}
    yield from {0x2190: {(x, 3) for x in range(5)} | {(1, 4), (2, 5), (1, 2), (2, 1)}, 0x2191: {(2, y) for y in range(1, 6)} | {(1, 4), (0, 3), (3, 4), (4, 3)},
                0x2192: {(x, 3) for x in range(5)} | {(3, 4), (2, 5), (3, 2), (2, 1)}, 0x2193: {(2, y) for y in range(1, 6)} | {(1, 2), (0, 3), (3, 2), (4, 3)},
                0x2501: across, 0x2503: down, 0x250f: right | low, 0x2513: left | low, 0x2517: right | up, 0x251b: left | up}.items()

def font(pitch):
    """Doto's grid is 6 dots wide, and goes from 2 under the line to 7 above it"""
    w, h, under, size = 6 * pitch, 10 * pitch, 2 * pitch, pitch - 1
    out = [f"STARTFONT 2.1\nFONT -nex-Doto-Medium-R-Normal--{h}-{h * 10}-72-72-C-{w * 10}-ISO10646-1\nSIZE {h} 72 72\nFONTBOUNDINGBOX {w} {h} 0 {-under}",
           f'STARTPROPERTIES 4\nPIXEL_SIZE {h}\nFONT_ASCENT {h - under}\nFONT_DESCENT {under}\nFAMILY_NAME "Doto"\nENDPROPERTIES\nCHARS 95']
    all = list(letters())
    out[1] = out[1].replace("CHARS 95", f"CHARS {len(all)}")
    for code, dots in all:
        rows = [0] * h
        for x, y in dots:
            for i in range(size):
                for j in range(size):
                    if size > 3 and i in (0, size - 1) and j in (0, size - 1): continue       # round
                    row = h - under - 1 - (y * pitch + j)
                    if 0 <= row < h and 0 <= x * pitch + i < w: rows[row] |= 1 << (w - 1 - (x * pitch + i))
        wide = (w + 7) // 8
        out.append(f"STARTCHAR U{code:04X}\nENCODING {code}\nSWIDTH 600 0\nDWIDTH {w} 0\nBBX {w} {h} 0 {-under}\nBITMAP")
        out += [f"{r << (wide * 8 - w):0{wide * 2}X}" for r in rows] + ["ENDCHAR"]
    with tempfile.NamedTemporaryFile("w", suffix=".bdf") as f:
        f.write("\n".join(out + ["ENDFONT\n"])); f.flush()
        subprocess.run(["grub-mkfont", "-n", "Doto", "-s", str(h), "-o", here / f"doto-{h}.pf2", f.name], check=True)

def disc(size, colour, d, fine=8):
    img = Image.new("L", (size * fine, size * fine), 0)
    m = (size - d) / 2 * fine
    ImageDraw.Draw(img).ellipse((m, m, size * fine - m - 1, size * fine - m - 1), fill=255)
    out = Image.new("RGBA", (size, size), colour + (0,)); out.putalpha(img.resize((size, size), Image.BOX))
    return out

def backdrop(h):
    img, size = Image.new("RGB", (h * 16 // 9 // 2 * 2, h), PAPER), round(h * .19 * 2 * EDGE / 2) * 2
    img.paste(INK, (img.width // 2 - size // 2, round(h * .4) - size // 2), ball(size, fine=4))
    fine = 4
    ring = Image.new("L", (img.width * fine, img.height * fine), 0); pen = ImageDraw.Draw(ring)
    for i in range(TICKS):
        a, r = i / TICKS * 2 * math.pi, 2.4 * h / 1200 * fine
        x, y = (img.width / 2 + math.cos(a) * RING * h) * fine, (h * .4 + math.sin(a) * RING * h) * fine
        pen.ellipse((x - r, y - r, x + r, y + r), fill=70)
    img.paste(INK, (0, 0), ring.resize(img.size, Image.BOX))
    img.save(here / f"back-{h}.png", optimize=True)

def pill():
    """The box behind the chosen line, cut in nine: GRUB stretches the middle"""
    c, w, h, fine = 14, 120, 60, 8
    img = Image.new("L", (w * fine, h * fine), PAPER[0]); pen = ImageDraw.Draw(img)
    pen.rounded_rectangle((0, 0, w * fine - 1, h * fine - 1), c * fine, fill=96)
    pen.rounded_rectangle((fine, fine, (w - 1) * fine - 1, (h - 1) * fine - 1), (c - 1) * fine, fill=26)
    img = img.resize((w, h), Image.BOX).convert("RGB")
    xs, ys = {"w": (0, c), "": (c, w - c), "e": (w - c, w)}, {"n": (0, c), "": (c, h - c), "s": (h - c, h)}
    for v, (y0, y1) in ys.items():
        for u, (x0, x1) in xs.items():
            img.crop((x0, y0, x1, y1)).save(here / f"pill_{v + u or 'c'}.png")
            Image.new("RGBA", (x1 - x0, y1 - y0), (0, 0, 0, 0)).save(here / f"line_{v + u or 'c'}.png")     # as much room for the others

for pitch in (3, 4): font(pitch)
for h in HEIGHTS: backdrop(h)
pill()
disc(10, INK, 9).save(here / "tick.png")
Image.new("RGBA", (1, 1), (0, 0, 0, 0)).save(here / "none.png")
