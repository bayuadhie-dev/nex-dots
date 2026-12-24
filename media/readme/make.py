#!/usr/bin/env python3
"""Draws the README's pictures: the banner, the headings and the names, in the shell's own dots.

    python3 media/readme/make.py path/to/Doto.ttf path/to/SpaceGrotesk-Medium.otf

Needs PyQt6. Headings come twice, for GitHub's dark and light pages.
"""
import math, os, sys
from PyQt6.QtGui import QFont, QFontDatabase, QFontMetricsF, QGuiApplication, QPainterPath

OUT = os.path.dirname(os.path.abspath(__file__))
app = QGuiApplication(["make", "-platform", "offscreen"])
INK = {"dark": "#eeeeee", "light": "#121212"}


def family(path, **axes):
    font = QFont(QFontDatabase.applicationFontFamilies(QFontDatabase.addApplicationFont(path))[0])
    font.setHintingPreference(QFont.HintingPreference.PreferNoHinting)
    for axis, value in axes.items():
        font.setVariableAxis(QFont.Tag(axis.encode()), value)
    return font


doto = family(sys.argv[1], wght=900, ROND=100)
plain = family(sys.argv[2])


def text(font, s, x, y, size):
    """The outline of s with its baseline at y; returns (path, where it ends)."""
    font = QFont(font)
    font.setPixelSize(400)
    k, path = size / 400, QPainterPath()
    path.addText(0, 0, font, s)
    n = lambda v: f"{v:.1f}".removesuffix(".0")
    out, i = [], 0
    while i < path.elementCount():
        e = path.elementAt(i)
        pts = [e]
        if e.type == QPainterPath.ElementType.CurveToElement:
            pts += [path.elementAt(i + 1), path.elementAt(i + 2)]
        out.append(("M" if e.isMoveTo() else "L" if e.isLineTo() else "C") + " ".join(f"{n(x + q.x * k)} {n(y + q.y * k)}" for q in pts))
        i += len(pts)
    return "".join(out), x + QFontMetricsF(font).horizontalAdvance(s) * k


def dot(x, y, r):
    return f"M{x - r:.1f} {y:.1f}a{r:.1f} {r:.1f} 0 1 0 {2 * r:.1f} 0a{r:.1f} {r:.1f} 0 1 0 {-2 * r:.1f} 0"


def write(name, w, h, body, title):
    with open(os.path.join(OUT, name + ".svg"), "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w:g}" height="{h:g}" viewBox="0 0 {w:g} {h:g}" role="img"><title>{title}</title>{body}</svg>\n')


def banner():
    w, h, step = 1600, 640, 20
    cx, cy, R = w / 2, 236, 150
    phases = [[] for _ in range(8)]      # the field breathes: eight groups, one after the other
    ball = []
    for j in range(h // step):
        for i in range(w // step):
            x, y = (i + .5) * step, (j + .5) * step
            q = math.hypot(x - cx, y - cy)
            if q < R + 34 or (y > 420 and y < 590 and abs(x - cx) < 420): continue
            wave = math.sin(q / 74 - 1.2) * .5 + .5
            r = .9 + 3.6 * wave ** 3 * min(1, abs(x - cx) / 700 + .15)
            phases[int(q / 74 / (2 * math.pi) * 8) % 8].append(dot(x, y, r))
    fine = 13
    n = int(R // fine)
    for j in range(-n, n + 1):
        for i in range(-n, n + 1):
            x, y = i * fine / R, j * fine / R
            q = x * x + y * y
            if q > 1: continue
            light = max(0, -.5 * x - .6 * y + .62 * math.sqrt(1 - q))
            ball.append(dot(cx + i * fine, cy + j * fine, 1 + 5.2 * light ** .9))
    name, end = text(doto, "NEX-DOTS", 0, 0, 150)
    name, _ = text(doto, "NEX-DOTS", cx - end / 2, 528, 150)
    line = "A desktop for Hyprland, drawn in dots"
    _, end = text(plain, line, 0, 0, 27)
    sub, _ = text(plain, line, cx - end / 2, 577, 27)
    css = ("<style>g path{animation:b 9s ease-in-out infinite}@keyframes b{0%,100%{opacity:.75}50%{opacity:.22}}"
           + "".join(f"g path:nth-child({n + 1}){{animation-delay:{n * 9 / 8 - 9:.2f}s}}" for n in range(8))
           + "@media(prefers-reduced-motion:reduce){g path{animation:none;opacity:.55}}</style>")
    body = (css + f'<rect width="{w}" height="{h}" rx="28" fill="#0a0a0a"/><rect x="1" y="1" width="{w - 2}" height="{h - 2}" rx="27" fill="none" stroke="#2a2a2a" stroke-width="2"/>'
            + '<g fill="#eee">' + "".join(f'<path d="{"".join(p)}"/>' for p in phases) + "</g>"
            + f'<path fill="#fff" d="{"".join(ball)}{name}"/><path fill="#a8a8a8" d="{sub}"/>')
    write("banner", w, h, body, "nex-dots: a desktop for Hyprland, drawn in dots")


def heading(slug, s):
    """The words, then a row of dots that runs out."""
    w, h = 1600, 72
    d, end = text(doto, s.upper(), 2, 54, 62)
    x, row = end + 34, []
    while x < w - 6:
        t = (x - end) / (w - end)
        row.append(dot(x, 33, max(.9, 5 * (1 - t) ** 1.6)))
        x += 18
    for mode, ink in INK.items():
        write(f"{slug}-{mode}", w, h, f'<path fill="{ink}" d="{d}"/><path fill="{ink}" opacity=".55" d="{"".join(row)}"/>', s)


def label(s):
    d, end = text(doto, s.upper(), 0, 30, 36)
    for mode, ink in INK.items():
        write(f"{s.lower()}-{mode}", math.ceil(end), 38, f'<path fill="{ink}" d="{d}"/>', s)


def footer():
    w, h, step = 1600, 120, 20
    for mode, ink in INK.items():
        d = "".join(dot((i + .5) * step, (j + .5) * step, .7 + 5.5 * max(0, math.sin((i + .5) * step / w * math.pi)) ** 3 * ((j + 1) / 6) ** 2)
                    for j in range(6) for i in range(w // step))
        write(f"footer-{mode}", w, h, f'<path fill="{ink}" opacity=".8" d="{d}"/>', "")


banner()
footer()
for slug, s in [("only-here", "Only here"), ("around-it", "And around it"), ("terminal", "In the terminal"), ("browser", "In the browser"), ("boot", "From the first second"), ("install", "Install"), ("yours", "Make it yours"), ("network", "On the network"), ("thanks", "Thanks")]:
    heading(slug, s)
for s in ["Nexus", "Cosmos", "Metropolis", "Atrium", "Melt", "Singularity", "Strata", "Versus", "Beam", "Faders", "Cutout", "X-ray", "Rewind", "Notch", "Lock"]:
    label(s)
