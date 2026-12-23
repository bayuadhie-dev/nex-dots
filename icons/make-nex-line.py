#!/usr/bin/env python3
"""Build the nex-line icon theme: monochrome line app icons (dot-pixel style).

Each app's icon is a thin Material Symbols Sharp glyph on a dark square key, the same
glyph the shell uses (rules read from shell/services/AppGlyph.qml, so there is
one mapping). Everything that isn't an app icon (folders, mimetypes, actions) is inherited
from Papirus-Dark.  Run again after installing apps:  python3 make-nex-line.py
"""
import configparser, glob, os, re, sys
from PIL import Image, ImageDraw, ImageFont

HOME = os.path.expanduser("~")
QML = f"{os.path.dirname(os.path.abspath(__file__))}/../shell/services/AppGlyph.qml"
FONT = "/usr/share/fonts/TTF/MaterialSymbolsSharp[FILL,GRAD,opsz,wght].ttf"
OUT = f"{HOME}/.local/share/icons/nex-line"
SIZES = [16, 22, 24, 32, 48, 64, 128, 256]

src = open(QML).read()
rules = [(re.compile(p), g) for p, g in re.findall(r'\[/(.+?)/,\s*"([a-z_0-9]+)"\]', src)]
cats = re.findall(r'\["([A-Za-z]+)",\s*"([a-z_0-9]+)"\]', src)

def glyph(icon, did, name, categories):
    hay = " ".join(x for x in (icon, did, name) if x).lower()
    for rx, g in rules:
        if rx.search(hay): return g
    for c, g in cats:
        if c in categories: return g
    return "apps"

# every launcher's icon name -> glyph
apps = {}
dirs = ["/usr/share/applications", f"{HOME}/.local/share/applications",
        "/var/lib/flatpak/exports/share/applications", f"{HOME}/.local/share/flatpak/exports/share/applications"]
for d in dirs:
    for f in glob.glob(d + "/*.desktop"):
        cp = configparser.RawConfigParser(strict=False, interpolation=None)
        try: cp.read(f, encoding="utf-8")
        except Exception: continue
        if not cp.has_section("Desktop Entry"): continue
        e = cp["Desktop Entry"]
        icon = e.get("Icon", "").strip()
        if not icon or "/" in icon: continue
        did = os.path.basename(f)[:-8]
        g = glyph(icon, did, e.get("Name", ""), e.get("Categories", "").split(";"))
        for n in {icon, did, e.get("StartupWMClass", "").strip()}:
            if n and "/" not in n: apps.setdefault(n, g)

def render(g, size):
    S = size * 4
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pad = max(1, round(S * 0.04))
    d.rounded_rectangle([pad, pad, S - pad - 1, S - pad - 1], radius=round(S * 0.22),
                        fill=(20, 20, 20, 255), outline=(52, 52, 52, 255), width=max(4, S // 64))
    gs = round(S * 0.56)
    font = ImageFont.truetype(FONT, gs, layout_engine=ImageFont.Layout.RAQM)
    # FILL 0, GRAD 0, opsz, wght: thin line, a bit heavier when tiny so it survives
    font.set_variation_by_axes([0, 0, 24 if size >= 32 else 20, 250 if size >= 48 else 400])
    x0, y0, x1, y1 = d.textbbox((0, 0), g, font=font)
    d.text(((S - (x1 - x0)) / 2 - x0, (S - (y1 - y0)) / 2 - y0), g, font=font, fill=(236, 236, 236, 255))
    return im.resize((size, size), Image.LANCZOS)

cache = {}
for size in SIZES:
    os.makedirs(f"{OUT}/{size}x{size}/apps", exist_ok=True)
for n, g in sorted(apps.items()):
    for size in SIZES:
        key = (g, size)
        if key not in cache: cache[key] = render(g, size)
        cache[key].save(f"{OUT}/{size}x{size}/apps/{n}.png")

with open(f"{OUT}/index.theme", "w") as f:
    f.write("[Icon Theme]\nName=nex-line\nComment=Monochrome line app icons (nex-dots)\n"
            "Inherits=Papirus-Dark,breeze-dark,hicolor\n")
    f.write("Directories=" + ",".join(f"{s}x{s}/apps" for s in SIZES) + "\n\n")
    for s in SIZES:
        f.write(f"[{s}x{s}/apps]\nSize={s}\nContext=Applications\nType=Fixed\n\n")
os.system(f"gtk-update-icon-cache -q -f -t '{OUT}' 2>/dev/null")
print(f"{len(apps)} icon names, {len(set(apps.values()))} glyphs -> {OUT}")
