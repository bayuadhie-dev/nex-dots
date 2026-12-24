#!/usr/bin/env python3
"""Draws the ball for the boot splash: 50 pictures that loop. Same ball as login/ball.frag."""
import math, pathlib
import numpy as np
from PIL import Image

HERE, SIZE, FRAMES, SS = pathlib.Path(__file__).parent, 520, 50, 3
ROWS, FOLD, TILT, DOT = 28, 12, 0.35, 0.056          # every row has a multiple of FOLD dots, so 1/FOLD of a turn looks the same
L = np.array([-0.5, 0.55, 0.62]); L = L / np.linalg.norm(L)

n = SIZE * SS
y, x = np.mgrid[0:n, 0:n]
x, y = ((x + .5) / n * 2 - 1) * 1.04, -((y + .5) / n * 2 - 1) * 1.04
d = x * x + y * y
on = d < 1
z = np.sqrt(np.clip(1 - d, 0, 1))
ct, st = math.cos(TILT), math.sin(TILT)
qy, qz = y * ct - z * st, y * st + z * ct
lat = np.arcsin(np.clip(qy, -1, 1)) / math.pi + .5
mid = ((np.clip(np.floor(lat * ROWS), 0, ROWS - 1) + .5) / ROWS - .5) * math.pi
cols = np.maximum(FOLD, np.floor(np.cos(mid) * ROWS * 2 / FOLD + .5) * FOLD)
for f in range(FRAMES):
    turn = f / FRAMES * 2 * math.pi / FOLD
    lon = (np.arctan2(x, qz) - turn) / (2 * math.pi) * cols
    a = (np.floor(lon) + .5) / cols * 2 * math.pi + turn
    cx, cy, cz = np.cos(mid) * np.sin(a), np.sin(mid), np.cos(mid) * np.cos(a)
    vy, vz = cy * ct + cz * st, cz * ct - cy * st                    # as seen: tilted back
    light = .16 + .95 * np.clip(cx * L[0] + vy * L[1] + vz * L[2], 0, 1)
    r = np.minimum(DOT, np.cos(mid) * math.pi / cols * .9) * np.minimum(1, light)
    hit = on & (np.sqrt((x - cx) ** 2 + (y - vy) ** 2 + (z - vz) ** 2) < r)
    img = Image.fromarray((hit * 255).astype("uint8")).resize((SIZE, SIZE), Image.BOX)
    white = Image.new("L", img.size, 239)
    Image.merge("LA", (white, img)).save(HERE / f"ball-{f}.png", optimize=True)
dot = Image.new("L", (96, 96), 0)
from PIL import ImageDraw
ImageDraw.Draw(dot).ellipse((4, 4, 91, 91), fill=255)
dot = dot.resize((24, 24), Image.LANCZOS)
Image.merge("LA", (Image.new("L", dot.size, 239), dot)).save(HERE / "dot.png")
