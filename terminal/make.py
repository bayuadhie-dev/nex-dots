#!/usr/bin/env python3
"""Draws what the terminal needs: the dots behind the text, the sphere for fastfetch, btop's themes."""
import json, math, os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))


def tile(name, paper, ink):
    """Repeats without a seam: the wave has whole periods in it."""
    n, step, s = 20, 24, 4
    size = n * step
    img = Image.new("RGB", (size * s, size * s), paper)
    d = ImageDraw.Draw(img)
    for j in range(n):
        for i in range(n):
            a, b = 2 * math.pi * i / n, 2 * math.pi * j / n
            wave = (math.sin(a + math.sin(b)) + math.sin(b - a)) / 4 + .5
            r = (.55 + 1.5 * wave ** 2) * s
            x, y = (i + .5) * step * s, (j + .5) * step * s
            d.ellipse((x - r, y - r, x + r, y + r), fill=ink)
    img.resize((size, size), Image.LANCZOS).save(os.path.join(HERE, "kitty", name), optimize=True)


def sphere(rows=13):
    out = []
    for j in range(rows):
        y = (j - (rows - 1) / 2) / (rows / 2)
        line = ""
        for i in range(rows):
            x = (i - (rows - 1) / 2) / (rows / 2)
            q = x * x + y * y
            light = -.5 * x - .6 * y + .62 * math.sqrt(1 - q) if q <= 1 else None
            line += (" " if light is None else "●" if light > .62 else "•" if light > .22 else "·") + " "
        out.append(line.rstrip())
    with open(os.path.join(HERE, "sphere.txt"), "w") as f:
        f.write("\n".join(out) + "\n")


def btop(name, bg, fg, hi, dim, line, low, mid, top, red):
    c = {"main_bg": "", "main_fg": fg, "title": hi, "hi_fg": hi, "selected_bg": hi, "selected_fg": bg, "inactive_fg": dim, "graph_text": dim,
         "meter_bg": line, "proc_misc": mid, "cpu_box": line, "mem_box": line, "net_box": line, "proc_box": line, "div_line": line}
    for k in ("temp", "cpu", "used"):
        c.update({k + "_start": low, k + "_mid": top, k + "_end": red})
    for k in ("free", "cached", "available", "download", "upload", "process"):
        c.update({k + "_start": low, k + "_mid": mid, k + "_end": top})
    with open(os.path.join(HERE, "btop", name), "w") as f:
        f.write("# nex-dots, made by terminal/make.py\n" + "".join(f'theme[{k}]="{v}"\n' for k, v in c.items()))


tile("dots-dark.png", (10, 10, 10), (46, 46, 46))
tile("dots-light.png", (244, 244, 242), (208, 208, 204))
sphere()
btop("nex-dark.theme", "#0a0a0a", "#d0d0d0", "#ffffff", "#707070", "#333333", "#6a6a6a", "#a8a8a8", "#f0f0f0", "#e5484d")
btop("nex-light.theme", "#f4f4f2", "#2c2c2c", "#000000", "#747472", "#c4c4c0", "#a0a09c", "#60605e", "#161616", "#c4262c")
