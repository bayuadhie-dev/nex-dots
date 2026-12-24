#!/usr/bin/env python3
"""Draws the ball for the boot splash: 50 pictures that loop. Same ball as login/ball.frag. Needs numpy and Pillow."""
import math, pathlib
import numpy as np
from PIL import Image, ImageDraw

ROWS, FOLD, TILT, DOT = 28, 12, 0.35, 0.056          # every row has a multiple of FOLD dots, so 1/FOLD of a turn looks the same
L = np.array([-0.5, 0.55, 0.62]); L = L / np.linalg.norm(L)
EDGE = 1.04                                          # the picture is this much wider than the ball

def ball(size, turn=0.0, fine=3):
    """How much of each pixel is dot, as a picture of size x size"""
    n = size * fine
    y, x = np.mgrid[0:n, 0:n]
    x, y = ((x + .5) / n * 2 - 1) * EDGE, -((y + .5) / n * 2 - 1) * EDGE
    d = x * x + y * y
    z = np.sqrt(np.clip(1 - d, 0, 1))
    ct, st = math.cos(TILT), math.sin(TILT)
    qy, qz = y * ct - z * st, y * st + z * ct
    lat = np.arcsin(np.clip(qy, -1, 1)) / math.pi + .5
    mid = ((np.clip(np.floor(lat * ROWS), 0, ROWS - 1) + .5) / ROWS - .5) * math.pi
    cols = np.maximum(FOLD, np.floor(np.cos(mid) * ROWS * 2 / FOLD + .5) * FOLD)
    lon = (np.arctan2(x, qz) - turn) / (2 * math.pi) * cols
    a = (np.floor(lon) + .5) / cols * 2 * math.pi + turn
    cx, cy, cz = np.cos(mid) * np.sin(a), np.sin(mid), np.cos(mid) * np.cos(a)
    vy, vz = cy * ct + cz * st, cz * ct - cy * st                    # as seen: tilted back
    light = .16 + .95 * np.clip(cx * L[0] + vy * L[1] + vz * L[2], 0, 1)
    r = np.minimum(DOT, np.cos(mid) * math.pi / cols * .9) * np.minimum(1, light)
    hit = (d < 1) & (np.sqrt((x - cx) ** 2 + (y - vy) ** 2 + (z - vz) ** 2) < r)
    return Image.fromarray((hit * 255).astype("uint8")).resize((size, size), Image.BOX)

if __name__ == "__main__":
    here, frames = pathlib.Path(__file__).parent, 50
    for f in range(frames):
        img = ball(520, f / frames * 2 * math.pi / FOLD)
        Image.merge("LA", (Image.new("L", img.size, 239), img)).save(here / f"ball-{f}.png", optimize=True)
    dot = Image.new("L", (96, 96), 0)
    ImageDraw.Draw(dot).ellipse((4, 4, 91, 91), fill=255)
    dot = dot.resize((24, 24), Image.LANCZOS)
    Image.merge("LA", (Image.new("L", dot.size, 239), dot)).save(here / "dot.png")
