#!/usr/bin/env python3
"""Versus (services/Versus.qml): what differs between two copies.

  versus.py show N          newest copy against the Nth one of the same kind before it
  versus.py files A B       two files instead
  versus.py copy N | copyfiles A B    put the text difference on the clipboard as a patch
Prints one JSON object. Pictures are unpacked into $XDG_RUNTIME_DIR/nex-versus (memory only)."""
import difflib, io, json, os, re, subprocess, sys, time
from collections import deque

DIR = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "nex-versus")
BYTES, LINES, WIDE = 400_000, 4000, 1500
KEEP = 3                                  # unchanged lines shown around a change
CELL = 16                                 # picture: size of the blocks changes are gathered in


def out(**o):
    print(json.dumps(o))
    sys.exit()


def words(s):
    return re.findall(r"\w+|\s+|[^\w\s]", s)


def within(a, b):
    """two versions of one line -> their pieces, [changed, text]"""
    x, y = words(a), words(b)
    sm = difflib.SequenceMatcher(None, x, y, autojunk=False)
    if len(x) * len(y) > 400_000 or sm.ratio() < 0.35:
        return [[1, a]], [[1, b]]
    p, q = [], []
    for op, i, j, k, l in sm.get_opcodes():
        if j > i:
            p.append([int(op != "equal"), "".join(x[i:j])])
        if l > k:
            q.append([int(op != "equal"), "".join(y[k:l])])
    return p, q


def match(xs, ys):
    """pair up the lines of a changed block, keeping their order: (i | None, j | None)"""
    if len(xs) == len(ys) or len(xs) * len(ys) > 2500:
        n = max(len(xs), len(ys))
        return [(i if i < len(xs) else None, i if i < len(ys) else None) for i in range(n)]
    res, start = [], 0
    for i, x in enumerate(xs):
        best, at = 0.5, None
        for j in range(start, len(ys)):
            r = difflib.SequenceMatcher(None, x, ys[j]).ratio()
            if r > best:
                best, at = r, j
        if at is None:
            res.append((i, None))
        else:
            res += [(None, j) for j in range(start, at)] + [(i, at)]
            start = at + 1
    return res + [(None, j) for j in range(start, len(ys))]


def text(a, b):
    cut = len(a) > BYTES or len(b) > BYTES
    a, b = (t[:BYTES].decode("utf-8", "replace").replace("\r\n", "\n").expandtabs(4).split("\n") for t in (a, b))
    cut = cut or len(a) > LINES or len(b) > LINES or any(len(l) > WIDE for l in a + b)
    a, b = ([l[:WIDE] for l in t[:LINES]] for t in (a, b))
    rows, changed, added, removed = [], 0, 0, 0
    ops = difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes()
    for n, (op, i, j, k, l) in enumerate(ops):
        if op == "equal":
            size = j - i
            head = 0 if n == 0 else KEEP
            tail = 0 if n == len(ops) - 1 else KEEP
            for d in range(size):
                if size > head + tail + 2 and head <= d < size - tail:
                    if d == head:
                        rows.append({"k": "gap", "n": size - head - tail})
                    continue
                rows.append({"k": "same", "la": i + d + 1, "lb": k + d + 1, "a": [[0, a[i + d]]], "b": [[0, b[k + d]]]})
            continue
        for x, y in match(a[i:j], b[k:l]):
            row = {"k": "diff", "la": 0, "lb": 0, "a": [], "b": []}
            if x is not None and y is not None:
                row["a"], row["b"] = within(a[i + x], b[k + y])
                changed += 1
            elif x is not None:
                row["a"] = [[1, a[i + x]]]
                removed += 1
            else:
                row["b"] = [[1, b[k + y]]]
                added += 1
            row["la"] = i + x + 1 if x is not None else 0
            row["lb"] = k + y + 1 if y is not None else 0
            rows.append(row)
    return {"rows": rows, "changed": changed, "added": added, "removed": removed, "cut": cut}


def picture(a, b):
    from PIL import Image, ImageChops
    Image.MAX_IMAGE_PIXELS = 80_000_000
    ims = []
    for d in (a, b):
        im = Image.open(io.BytesIO(d)).convert("RGBA")
        flat = Image.new("RGB", im.size, (128, 128, 128))
        flat.paste(im, mask=im.getchannel("A"))
        ims.append(flat)
    w, h = max(i.width for i in ims), max(i.height for i in ims)
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    for f in os.listdir(DIR):
        os.unlink(os.path.join(DIR, f))
    stamp, paths, full = time.time_ns(), [], []
    for n, i in zip("ab", ims):
        p = os.path.join(DIR, f"{stamp}-{n}.png")
        i.save(p, compress_level=1)
        paths.append(p)
        c = Image.new("RGB", (w, h), (128, 0, 128))
        c.paste(i, (0, 0))
        full.append(c)
    r, g, bl = ImageChops.difference(*full).split()
    mask = ImageChops.lighter(ImageChops.lighter(r, g), bl).point(lambda v: 255 if v > 20 else 0)
    share = mask.histogram()[255] / (w * h)
    gw, gh = -(-w // CELL), -(-h // CELL)
    grid = Image.new("L", (gw * CELL, gh * CELL))
    grid.paste(mask, (0, 0))
    px = grid.reduce(CELL).tobytes()
    todo, boxes = {i for i, v in enumerate(px) if v}, []
    while todo:                            # gather touching blocks (one block of air allowed)
        s = todo.pop()
        q, x0, y0, x1, y1 = deque([s]), s % gw, s // gw, s % gw, s // gw
        while q:
            c = q.popleft()
            cx, cy = c % gw, c // gw
            x0, y0, x1, y1 = min(x0, cx), min(y0, cy), max(x1, cx), max(y1, cy)
            for ny in range(max(0, cy - 2), min(gh, cy + 3)):
                for nx in range(max(0, cx - 2), min(gw, cx + 3)):
                    k = ny * gw + nx
                    if k in todo:
                        todo.discard(k)
                        q.append(k)
        boxes.append([x0 * CELL, y0 * CELL, min(w, (x1 + 1) * CELL) - x0 * CELL, min(h, (y1 + 1) * CELL) - y0 * CELL])
    boxes.sort(key=lambda b: -b[2] * b[3])
    return {"w": w, "h": h, "pa": paths[0], "pb": paths[1], "sa": ims[0].size, "sb": ims[1].size,
            "share": share, "areas": len(boxes), "boxes": sorted(boxes[:40], key=lambda b: (b[1], b[0]))}


def is_picture(d):
    return d[:8] == b"\x89PNG\r\n\x1a\n" or d[:3] == b"\xff\xd8\xff" or (d[:4] == b"RIFF" and d[8:12] == b"WEBP")


def history(n):
    lines = subprocess.run(["cliphist", "list"], capture_output=True).stdout.split(b"\n")
    ids = [(l.split(b"\t", 1)[0].decode(), b"\t[[ binary data" in l[:40]) for l in lines if b"\t" in l]
    if not ids:
        out(kind="none", why="Nothing has been copied yet")
    same = [i for i, k in ids if k == ids[0][1]]
    if len(same) < 2:
        out(kind="none", why="Copy one more to compare with")
    n = max(1, min(n, len(same) - 1))
    a, b = (subprocess.run(["cliphist", "decode", i], capture_output=True).stdout for i in (same[n], same[0]))
    return a, b, n, len(same) - 1


mode = sys.argv[1]
try:
    if mode in ("files", "copyfiles"):
        a, b = (open(os.path.expanduser(p), "rb").read(60_000_000) for p in sys.argv[2:4])
        n, most = 0, 0
    else:
        a, b, n, most = history(int(sys.argv[2]))
    if mode.startswith("copy"):
        x, y = (t.decode("utf-8", "replace").splitlines() for t in (a, b))
        patch = "\n".join(difflib.unified_diff(x, y, "before", "after", lineterm="")) + "\n"
        subprocess.run(["wl-copy", "--type", "text/plain;charset=utf-8"], input=patch.encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        out(kind="copied")
    if is_picture(a) != is_picture(b):
        out(kind="none", why="One is a picture, the other is not")
    if is_picture(a):
        out(kind="picture", back=n, most=most, **picture(a, b))
    if b"\0" in a[:4000] or b"\0" in b[:4000]:
        out(kind="none", why="Only text and pictures can be compared")
    out(kind="text", back=n, most=most, **text(a, b))
except (OSError, ValueError) as e:
    out(kind="none", why="Could not read it: " + (getattr(e, "strerror", None) or type(e).__name__))
