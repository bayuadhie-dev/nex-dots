#!/usr/bin/env python3
"""What fills the disks, for Cosmos (services/Cosmos.qml). Reads only; the one thing it changes is
`trash`, which moves a file to the Trash with gio.

stdin, one JSON a line:  {"open": path}  {"trash": path}  {"scan": true}
stdout, one JSON a line: {"scan": {...}}  progress
                         {"node": path, "size": n, "kids": [...]}  the biggest things in a folder, packed in the unit circle
                         {"fresh": true}  a new scan is in: ask again
                         {"trashed": path, "ok": bool, "why": text}
Path "" is the computer: one entry for every disk.
"""
import heapq, json, math, os, pickle, queue, stat, subprocess, sys, threading, time

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", HOME + "/.cache"), "nex-cosmos.pickle")
TOP = 22                # things shown per folder, the others are one cloud
KEEP = 1 << 20          # folders smaller than this are not remembered but read again when opened
FRESH = 600
KINDS = {}
for kind, ends in {
    "video": "mp4 mkv webm mov avi m4v", "image": "jpg jpeg png webp gif heic svg psd raw tiff kra xcf",
    "pack": "iso zip 7z rar gz xz zst tar tgz bz2 deb rpm apk jar img qcow2 squashfs appimage vhd vmdk",
    "sound": "mp3 flac ogg opus wav m4a aac", "text": "txt md pdf doc docx odt xls xlsx ppt pptx html css js ts py c cpp h qml lua rs go java json xml csv",
}.items():
    for e in ends.split():
        KINDS[e] = kind
JUNK = ("/.cache", "/var/cache", "/var/tmp", "/.local/share/Trash", "/var/lib/systemd/coredump", "/__pycache__")

lock = threading.Lock()
def say(o):
    with lock:
        print(json.dumps(o), flush=True)


def disks():
    out, seen = [], set()
    for line in open("/proc/self/mounts"):
        src, at = line.split()[:2]
        at = at.replace("\\040", " ")
        if not src.startswith("/dev/") or src in seen or not (at in ("/", "/home") or at.startswith(("/run/media/", "/mnt", "/media/"))):
            continue
        try:
            v = os.statvfs(at)
        except OSError:
            continue
        seen.add(src)
        out.append({"path": at, "name": "System disk" if at == "/" else os.path.basename(at), "total": v.f_blocks * v.f_frsize,
                    "free": v.f_bavail * v.f_frsize, "used": (v.f_blocks - v.f_bfree) * v.f_frsize})
    return out


def junk(path):
    return any(path.endswith(j) or j + "/" in path for j in JUNK) or "/.Trash-" in path


class Index:
    """folder -> [size, entries, [(size, name, is folder)]] with the biggest entries only"""

    def __init__(self):
        self.dirs, self.when = {}, 0.0

    def load(self):
        try:
            with open(CACHE, "rb") as f:
                self.dirs, self.when = pickle.load(f)
        except Exception:
            self.dirs, self.when = {}, 0.0
        return bool(self.dirs)

    def save(self):
        tmp = CACHE + ".new"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "wb") as f:
            pickle.dump((self.dirs, self.when), f)
        os.replace(tmp, CACHE)


def walk(roots, tell=None, others=()):
    """sizes on disk of everything below roots, each root staying on its own disk"""
    order, up, own, count, files, links = [], [], [], [], [], set()
    n = got = 0
    last = time.monotonic()
    for root in roots:
        try:
            dev = os.lstat(root).st_dev
        except OSError:
            continue
        todo = [(root, -1)]
        while todo:
            path, parent = todo.pop()
            me = len(order)
            order.append(path); up.append(parent)
            total, k, big = 0, 0, []
            try:
                with os.scandir(path) as it:
                    for e in it:
                        try:
                            s = e.stat(follow_symlinks=False)
                        except OSError:
                            continue
                        k += 1
                        size = s.st_blocks * 512
                        if stat.S_ISDIR(s.st_mode):
                            if s.st_dev == dev and e.path not in others:
                                todo.append((e.path, me))
                            continue
                        if s.st_nlink > 1:
                            if (dev, s.st_ino) in links:
                                continue
                            links.add((dev, s.st_ino))
                        total += size
                        if size:
                            if len(big) < TOP:
                                heapq.heappush(big, (size, e.name, False))
                            elif size > big[0][0]:
                                heapq.heapreplace(big, (size, e.name, False))
            except OSError:
                pass
            own.append(total); count.append(k); files.append(big)
            n += k; got += total
            if tell and time.monotonic() - last > 0.15:
                last = time.monotonic()
                tell(n, got)
    for i in range(len(order) - 1, -1, -1):         # children come after their parent
        p = up[i]
        if p < 0:
            continue
        own[p] += own[i]; count[p] += count[i]
        item = (own[i], os.path.basename(order[i]), True)
        if own[i]:
            if len(files[p]) < TOP:
                heapq.heappush(files[p], item)
            elif item > files[p][0]:
                heapq.heapreplace(files[p], item)
    if tell:
        tell(n, got)
    roots = set(roots)
    return {order[i]: [own[i], count[i], sorted(files[i], reverse=True)] for i in range(len(order)) if own[i] >= KEEP or order[i] in roots}


def pack(sizes):
    """circles with these areas, touching, in the unit circle; biggest first"""
    rs = [math.sqrt(max(s, 0)) for s in sizes]
    if not rs:
        return []
    floor = max(rs) * 0.035
    rs = [max(r, floor) for r in rs]
    if len(rs) == 1:
        return [(0.0, 0.0, 0.8)]
    c = [(-rs[0], 0.0, rs[0]), (rs[1], 0.0, rs[1])]
    for r in rs[2:]:
        spots = []
        for i in range(len(c)):
            xi, yi, ri = c[i]
            for j in range(i):
                xj, yj, rj = c[j]
                dx, dy = xj - xi, yj - yi
                d, a, b = math.hypot(dx, dy), ri + r, rj + r
                if d > a + b or d == 0:
                    continue
                k = (a * a - b * b + d * d) / (2 * d)
                h = math.sqrt(max(0.0, a * a - k * k))
                for sgn in (1, -1):
                    x, y = xi + (dx * k - sgn * dy * h) / d, yi + (dy * k + sgn * dx * h) / d
                    spots.append((x * x + y * y, x, y))
        spots.sort()
        for _, x, y in spots:
            if all((x - q[0]) ** 2 + (y - q[1]) ** 2 >= (r + q[2]) ** 2 * 0.9999 for q in c):
                c.append((x, y, r))
                break
    x = y = 0.0                                      # the smallest circle around them, by steps
    far, step = 0.0, 0.5
    for _ in range(300):
        q = max(c, key=lambda q: math.hypot(q[0] - x, q[1] - y) + q[2])
        x += (q[0] - x) * step * 0.2; y += (q[1] - y) * step * 0.2
        step *= 0.97
    far = max(math.hypot(q[0] - x, q[1] - y) + q[2] for q in c) / 0.95
    return [((q[0] - x) / far, (q[1] - y) / far, q[2] / far * 0.965) for q in c]


class Server:
    def __init__(self):
        self.ix, self.busy = Index(), False
        self.guard = threading.Lock()

    def scan(self):
        if self.busy:
            return
        self.busy = True
        def run():
            try:
                ds = disks()
                goal = max(1, sum(d["used"] for d in ds))
                roots = [d["path"] for d in ds]
                dirs = walk(roots, lambda n, b: say({"scan": {"files": n, "bytes": b, "part": min(1.0, b / goal), "done": False}}), set(roots))
                with self.guard:
                    self.ix.dirs, self.ix.when = dirs, time.time()
                try:
                    self.ix.save()
                except OSError:
                    pass
                say({"scan": {"done": True, "when": self.ix.when}})
                say({"fresh": True})
            finally:
                self.busy = False
        threading.Thread(target=run, daemon=True).start()

    def entry(self, path):
        with self.guard:
            e = self.ix.dirs.get(path)
        if e is None and os.path.isdir(path) and not os.path.islink(path):
            e = walk([path]).get(path)
        elif e:
            self.refresh(path, e)
        return e

    def refresh(self, path, e):
        """what changed in this folder since the scan: gone, new, grown"""
        known = {n: q for q in e[2] for n in (q[1],)}
        now = []
        try:
            dev = os.lstat(path).st_dev
            with os.scandir(path) as it:
                for i, f in enumerate(it):
                    if i > 4000:
                        return
                    try:
                        s = f.stat(follow_symlinks=False)
                    except OSError:
                        continue
                    if not stat.S_ISDIR(s.st_mode):
                        now.append((s.st_blocks * 512, f.name, False))
                    elif s.st_dev == dev:
                        q = self.ix.dirs.get(f.path)
                        if q:
                            now.append((q[0], f.name, True))
                        elif f.name in known:
                            now.append(known[f.name])
                        elif s.st_mtime > self.ix.when - 60:        # new, or too small to be remembered
                            now.append((walk([f.path])[f.path][0], f.name, True))
        except OSError:
            return
        here = {n for _, n, _ in now}
        big = sorted((q for q in now if q[0]), reverse=True)[:TOP]
        old = {n: s for s, n, _ in e[2]}
        change = sum(s - old[n] for s, n, _ in now if n in old) - sum(s for n, s in old.items() if n not in here)
        change += sum(s for s, n, _ in big if n not in old and len(e[2]) < TOP)
        with self.guard:
            e[0], e[1], e[2] = max(sum(q[0] for q in big), e[0] + change), max(e[1], len(now)), big

    def open(self, path):
        if path == "":
            ds = disks()
            kids = [{"name": d["name"], "path": d["path"], "size": d["total"], "dir": True, "kind": "disk", "count": 0} for d in ds]
            size = sum(d["total"] for d in ds)
        else:
            e = self.entry(path)
            if e is None:
                say({"node": path, "size": 0, "kids": [], "count": 0})
                return
            size, count, big = e
            kids = []
            for s, name, folder in big:
                p = os.path.join(path, name)
                ext = name.rsplit(".", 1)[-1].lower() if "." in name[1:] else ""
                kids.append({"name": name, "path": p, "size": s, "dir": folder, "kind": "folder" if folder else KINDS.get(ext, "file"), "junk": junk(p)})
            left = size - sum(k["size"] for k in kids)
            disk = next((d for d in disks() if d["path"] == path), None)
            if disk:
                size = disk["total"]
                hidden = disk["used"] - e[0]
                if hidden > disk["total"] * 0.002:
                    kids.append({"name": "Not readable", "path": path + "//hidden", "size": hidden, "dir": False, "kind": "rest"})
                kids.append({"name": "Free", "path": path + "//free", "size": disk["free"], "dir": False, "kind": "free"})
            if left > size * 0.0005 and count > len(big):
                kids.append({"name": "Smaller things", "path": path + "//rest", "size": left, "dir": False, "kind": "rest"})
            kids.sort(key=lambda k: -k["size"])
        for k, (x, y, r) in zip(kids, pack([k["size"] for k in kids])):
            k["x"], k["y"], k["r"] = round(x, 6), round(y, 6), round(r, 6)
        say({"node": path, "size": size, "count": 0 if path == "" else e[1], "kids": kids})

    def may_trash(self, path):
        p = os.path.normpath(path)
        if p != path or not os.path.lexists(p):
            return "It is not there any more"
        if p.startswith(HOME + "/"):
            rel = p[len(HOME) + 1:].split("/")
            if rel[0].startswith(".") and (len(rel) == 1 or rel[:2] in ([".local", "share"], [".local", "bin"], [".local", "state"]) and len(rel) == 2) or rel[0] in (".ssh", ".gnupg"):
                return "Apps need this folder"
        elif not p.startswith(("/run/media/", "/mnt/", "/media/")) or os.path.ismount(p):
            return "Part of the system"
        if "/Trash/" in p + "/" or "/.Trash-" in p:
            return "Already in the Trash, empty it in the file manager"
        if os.lstat(p).st_uid != os.getuid() or not os.access(os.path.dirname(p), os.W_OK):
            return "Not yours to move"
        return ""

    def trash(self, path):
        why, size = self.may_trash(path), 0
        if not why:
            size = walk([path])[path][0] if os.path.isdir(path) and not os.path.islink(path) else os.lstat(path).st_blocks * 512
            got = subprocess.run(["gio", "trash", "--", path], capture_output=True, text=True)
            why = "" if got.returncode == 0 else (got.stderr.strip().splitlines() or ["It did not work"])[-1]
        if not why:
            with self.guard:
                d, name = os.path.split(path)
                e = self.ix.dirs.get(d)
                if e:
                    e[2] = [q for q in e[2] if q[1] != name]
                if size:
                    while d:                    # the space is in the Trash now, no longer here
                        q = self.ix.dirs.get(d)
                        if q:
                            q[0] = max(0, q[0] - size)
                        a, b = os.path.split(d)
                        u = self.ix.dirs.get(a)
                        if u and a != d:
                            u[2] = sorted(((max(0, s - size), n, f) if n == b and f else (s, n, f) for s, n, f in u[2]), reverse=True)
                        if d == "/" or os.path.ismount(d):
                            break
                        d = os.path.dirname(d)
        say({"trashed": path, "ok": not why, "why": why})
        if not why:
            say({"fresh": True})

    def main(self):
        have = self.ix.load()
        if have:
            say({"scan": {"done": True, "when": self.ix.when}})
        say({"ready": True, "disks": disks(), "have": have})
        if not have or time.time() - self.ix.when > FRESH:
            self.scan()
        for line in sys.stdin:
            try:
                o = json.loads(line)
                if "open" in o:
                    self.open(o["open"])
                elif "trash" in o:
                    self.trash(o["trash"])
                elif "scan" in o:
                    self.scan()
            except (ValueError, OSError) as e:
                print("cosmos:", e, file=sys.stderr)


try:
    os.nice(10)
    Server().main()
except (BrokenPipeError, KeyboardInterrupt):
    pass
os._exit(0)
