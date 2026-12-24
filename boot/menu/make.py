#!/usr/bin/env python3
"""Draws what the boot menu needs: Doto as GRUB fonts, and the backdrop. Needs fontTools, Pillow and grub-mkfont."""
import pathlib, subprocess, tempfile
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from PIL import Image
here = pathlib.Path(__file__).parent
with tempfile.TemporaryDirectory() as t:
    font = instancer.instantiateVariableFont(TTFont(here.parent / "login/Doto.ttf"), {"wght": 900, "ROND": 0})
    font.save(t + "/d.ttf")
    for size in (20, 30):
        subprocess.run(["grub-mkfont", "-n", "Doto", "-s", str(size), "-r", "0x20-0x7e", "-o", here / f"doto-{size}.pf2", t + "/d.ttf"], check=True)
H = 1200
size = int(H * .19 * 2 * 1.04)
ball = Image.open(here.parent / "splash/ball-0.png").resize((size, size), Image.LANCZOS)
ball.putalpha(ball.getchannel("A").point(lambda a: int(a * .2)))
back = Image.new("RGB", (1920, H), (10, 10, 10))
back.paste(ball.convert("RGB"), (960 - size // 2, int(H * .4 - size / 2)), ball.getchannel("A"))
back.save(here / "back.png", optimize=True)
