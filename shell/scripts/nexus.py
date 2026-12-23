#!/usr/bin/env python3
"""Everything that is running and how it hangs together, for Nexus (services/Nexus.qml).

A scene is one thing in the middle and what it is connected to: `kids` of the middle on the first
ring, their kids on the second, and `links` between any two of them. Ids say what a thing is:
  core  desk:3  win:0x55…  app:<key>  pid:123  dir:/…  file:/…  host:1.2.3.4  hub:net|out|mic|cam|min|back|recent
stdin, one JSON object a line: {"focus": id} {"find": text} {"end": app key} {"volume": [app key, 0-1]} {"mute": app key}
stdout: a scene after every request and once a second.
"""
import configparser, glob, json, os, re, select, signal, socket, stat, subprocess, sys, threading, time, urllib.parse, html
import metropolis as M

HOME = os.path.expanduser("~")
SECRET = re.compile(r"/\.|\(deleted\)")
SKIP_FD = ("socket:", "pipe:", "anon_inode:", "/dev/", "/proc/", "/memfd", "/sys/", "/run/user", "/usr/", "/tmp/", "/var/", "/etc/", "/opt/")
COMMANDS = [("Clipboard history", "content_paste", "clipboard toggle"), ("Notifications", "notifications", "missed toggle"), ("Overview", "grid_view", "overview toggle"),
            ("Screenshot region", "screenshot_region", "screenshot region"), ("Record screen", "videocam", "recorder toggle"), ("Now playing", "music_note", "media toggle"),
            ("Shortcuts", "keyboard", "cheatsheet toggle"), ("Settings", "settings", "settings toggle"), ("Session: sleep, log out, shut down", "power_settings_new", "session toggle")]
FEATURES = [("rewind", "Rewind", "the day so far, time, history"), ("xray", "X-Ray", "processes behind each window"), ("cutout", "Cutout", "pin a live piece"),
            ("faders", "Faders", "volume per window, sound"), ("beam", "Beam", "swap with a phone, share"), ("versus", "Versus", "compare two copies, difference"),
            ("strata", "Strata", "desktops as floors"), ("singularity", "Singularity", "black hole, minimise windows"), ("melt", "Melt", "liquid desktop"),
            ("atrium", "Atrium", "windows in a hall"), ("metropolis", "Metropolis", "apps as a city, memory"), ("cosmos", "Cosmos", "what fills the disk, space")]


def run(*a):
    try:
        return subprocess.run(a, capture_output=True, text=True, timeout=3).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def hypr(what):
    try:
        s = socket.socket(socket.AF_UNIX)
        s.settimeout(2)
        s.connect(f"{os.environ['XDG_RUNTIME_DIR']}/hypr/{os.environ['HYPRLAND_INSTANCE_SIGNATURE']}/.socket.sock")
        s.sendall(("j/" + what).encode())
        out = b""
        while b := s.recv(65536):
            out += b
        return json.loads(out)
    except (OSError, ValueError, KeyError):
        return []


def size(b):
    for u, n in (("TB", 1 << 40), ("GB", 1 << 30), ("MB", 1 << 20), ("KB", 1 << 10)):
        if b >= n:
            return f"{b / n:.1f} {u}" if b < 10 * n or u in ("GB", "TB") else f"{b / n:.0f} {u}"
    return f"{b} bytes"


def ago(t):
    d = time.time() - t
    for u, n in (("day", 86400), ("hour", 3600), ("minute", 60)):
        if d >= n:
            k = int(d // n)
            return f"{k} {u}{'s' if k > 1 else ''} ago"
    return "just now"


def tidy(p):
    return "~" + p[len(HOME):] if p.startswith(HOME) else p


def kind_of(path):
    e = path.rsplit(".", 1)[-1].lower() if "." in os.path.basename(path) else ""
    for g, l in (("image", "png jpg jpeg webp gif svg bmp avif heic"), ("play_circle", "mp4 mkv webm mov avi"), ("music_note", "mp3 flac ogg opus wav m4a"),
                 ("picture_as_pdf", "pdf"), ("table_chart", "xlsx xls csv ods"), ("docs", "docx doc odt rtf md txt"), ("slideshow", "pptx ppt odp"),
                 ("folder_zip", "zip tar gz zst xz 7z rar iso apk"), ("code", "py js ts tsx jsx qml lua c cpp h rs go php java kt sh json yaml yml toml html css sql frag"),
                 ("database", "db sqlite sqlite3")):
        if e in l.split():
            return g
    return "draft"


class World:
    """What the machine looks like now. Slow parts are read less often."""

    def __init__(self):
        self.old, self.before, self.apps, self.ps = {}, 0.0, {}, {}
        self.slow_at = 0.0
        self.fds, self.cwd, self.net, self.videos = {}, {}, {}, set()
        self.files, self.filed = [], None
        self.desktop = None
        self.boot = time.time() - float(M.read("/proc/uptime").split()[0])
        self.feed, self.seen, self.maybe, self.changed_at = [], None, set(), 0.0
        self.listen, self.usb, self.blue, self.rates, self.bytes, self.changed = {}, [], [], {}, None, []
        self.changed_all, self.then = [], None

    def look(self):
        ps, now = M.processes(), time.monotonic()
        mem = M.memory()
        for pid, p in ps.items():
            p["swap"] = M.swapped(pid) if mem["swap"] > mem["swapFree"] else 0
        self.mem, apps = mem, M.group(ps)
        span = max(0.05, now - self.before) * M.TICK
        for a in apps.values():
            for pid in a["pids"]:
                o = self.old.get(pid)
                ps[pid]["load"] = (ps[pid]["cpu"] - o["cpu"]) / span if o and o["start"] == ps[pid]["start"] else 0.0
                ps[pid]["app"] = a["key"]
                a["cpu"] += ps[pid]["load"]
            a["title"] = re.sub("^nex-", "", M.full_name(min(a["tops"]), a["name"]))
        self.old, self.before, self.ps, self.apps = ps, now, ps, apps
        self.wins = [w for w in hypr("clients") if w.get("mapped") and w.get("class")]
        for w in self.wins:         # special workspaces may come without a number
            w["workspace"] = {"id": w["workspace"].get("id", -1), "name": w["workspace"].get("name", "")}
        self.desks = {w["id"]: w for w in hypr("workspaces") if "id" in w}
        self.home = {}
        self.active = (hypr("activeworkspace") or {}).get("id", 1)
        self.traffic(now)
        if now - self.slow_at > 3.5:
            self.slow_at = now
            self.look_slow()
        self.sound()
        self.news()

    def traffic(self, now):
        """bytes a second of every network interface"""
        got = {}
        for line in M.read("/proc/net/dev").splitlines()[2:]:
            n, _, v = line.partition(":")
            v = v.split()
            got[n.strip()] = (int(v[0]), int(v[8]))
        if self.bytes:
            t, old = self.bytes
            self.rates = {n: tuple(max(0, a - b) / max(0.05, now - t) for a, b in zip(v, old.get(n, v))) for n, v in got.items()}
        self.bytes = (now, got)

    def started(self, key):
        return min(self.boot + self.ps[p]["start"] / M.TICK for p in self.apps[key]["tops"])

    def news(self):
        """what happened lately: apps, windows, changed files"""
        now = time.time()
        apps = {k for k, a in self.apps.items() if a["own"]}
        wins = {w["address"]: w["class"] for w in self.wins}
        if self.seen is None:
            for k in apps:
                t = self.started(k)
                if now - t < 12 * 3600:
                    self.feed.append([t, "play_arrow", self.apps[k]["title"] + " started", "app:" + k])
        else:
            old, owin, titles = self.seen
            for k in (apps & self.maybe) - old:         # seen twice: not one of the many that live for a moment
                self.feed.append([now, "play_arrow", self.apps[k]["title"] + " started", "app:" + k])
            for k in old - apps:
                self.feed.append([now, "stop", titles.get(k, k) + " ended", ""])
            for a in wins.keys() - owin.keys():
                self.feed.append([now, "add_box", wins[a] + " opened a window", "win:" + a])
            for a in owin.keys() - wins.keys():
                self.feed.append([now, "disabled_by_default", owin[a] + " closed a window", ""])
            self.maybe, apps = set(apps), apps & (self.maybe | old)
        self.seen = (apps, wins, {k: self.apps[k]["title"] for k in apps})
        self.feed = sorted(self.feed, key=lambda e: -e[0])[:40]
        if time.monotonic() - self.changed_at > 15:
            self.changed_at = time.monotonic()
            threading.Thread(target=self.look_changed, daemon=True).start()

    def look_changed(self):
        out = run("fd", "--color=never", "--changed-within", "13h", "-t", "f", "-E", "node_modules", "-E", "*.log", "-E", "*.sqlite*", "-E", "*.db*", "-E", "*.lock", "-E", "*.tmp", ".", HOME)
        l = []
        for p in out.splitlines():
            try:
                l.append((os.stat(p).st_mtime, p))
            except OSError:
                pass
        self.changed_all = sorted(l, reverse=True)
        self.changed = self.changed_all[:12]

    def lately(self):
        l = self.feed + [[t, "edit", os.path.basename(p) + " changed", "file:" + p] for t, p in self.changed]
        now = time.time()
        return [[max(0, int(now - t)), i, x, d] for t, i, x, d in sorted(l, key=lambda e: -e[0])[:9]]

    def swarm(self):
        """every process as [number, load, app key, name], those of one app next to each other"""
        return [[p, round(q.get("load", 0), 3), q["app"], q["name"]] for p, q in sorted(self.ps.items(), key=lambda x: (x[1]["app"], x[0]))][:300]

    def look_slow(self):
        fds, cwd, videos = {}, {}, set()
        for pid, p in self.ps.items():
            if p["uid"] != M.MINE:
                continue
            try:
                d = os.readlink(f"/proc/{pid}/cwd")
                if d != "/" and d != HOME and not SECRET.search(d) and d.startswith((HOME, "/run/media", "/mnt")):
                    cwd[pid] = d
                got = set()
                for n in os.scandir(f"/proc/{pid}/fd"):
                    try:
                        t = os.readlink(n.path)
                    except OSError:
                        continue
                    if t.startswith("/dev/video"):
                        videos.add(pid)
                    if t.startswith(SKIP_FD) or not t.startswith("/") or SECRET.search(t) or os.path.isdir(t):
                        continue
                    got.add(t)
                if got:
                    fds[pid] = got
            except OSError:
                pass
        net = {}
        for line in run("ss", "-tunpH", "state", "established").splitlines():
            f = line.split()
            who = re.findall(r"pid=(\d+)", line)
            if len(f) < 5 or not who:
                continue
            host = f[4].rsplit(":", 1)[0].strip("[]").removeprefix("::ffff:")
            if host.startswith(("127.", "::1", "fe80")) or host == "*":
                continue
            for pid in who:
                net.setdefault(int(pid), {}).setdefault(host, set()).add(f[4].rsplit(":", 1)[1])
        self.fds, self.cwd, self.net, self.videos = fds, cwd, net, videos
        listen = {}
        for line in run("ss", "-tlnpH").splitlines():
            f = line.split()
            port = f[3].rsplit(":", 1)[1]
            who = re.search(r"pid=(\d+)", line)
            wide = not f[3].startswith(("127.", "[::1]"))
            known = {"5432": "PostgreSQL", "3306": "MySQL", "6379": "Redis", "631": "Printing", "22": "SSH", "27017": "MongoDB"}
            pid = int(who[1]) if who else 0
            if pid not in self.ps and port not in known:
                continue
            o = listen.setdefault(port, {"pid": pid, "name": known.get(port), "wide": False})
            o["wide"] = o["wide"] or wide
        self.listen = listen
        usb = []
        for f in sorted(glob.glob("/sys/bus/usb/devices/*/product")):
            try:
                n = M.read(f).strip()
            except OSError:
                continue
            if n and not re.search(r"host controller|\bhub\b", n, re.I):
                usb.append(n)
        self.usb = usb
        self.blue = [l.split(" ", 2)[2] for l in run("bluetoothctl", "devices", "Connected").splitlines() if l.startswith("Device ") and l.count(" ") >= 2]

    def sound(self):
        def of(what):
            try:
                return json.loads(run("pactl", "-f", "json", "list", what) or "[]")
            except ValueError:
                return []
        self.out, self.mic = {}, {}
        for s in of("sink-inputs"):
            pid = int(s.get("properties", {}).get("application.process.id") or 0)
            key = self.ps.get(pid, {}).get("app")
            if key:
                v = [c["value"] / 65536 for c in s.get("volume", {}).values()] or [0]
                o = self.out.setdefault(key, {"ids": [], "volume": 0, "mute": True, "live": False})
                o["ids"].append(s["index"])
                o["volume"] = max(o["volume"], max(v))
                o["mute"] = o["mute"] and s.get("mute", False)
                o["live"] = o["live"] or not s.get("corked", True)
        recs = of("source-outputs")
        if recs:
            real = {s["index"] for s in of("sources") if not s["name"].endswith(".monitor")}
            for s in recs:
                key = self.ps.get(int(s.get("properties", {}).get("application.process.id") or 0), {}).get("app")
                if key and s.get("source") in real:
                    self.mic[key] = True

    # what belongs to an app or a process
    def pids(self, key):
        return self.apps[key]["pids"] if key in self.apps else []

    def hosts(self, pids):
        out = {}
        for p in pids:
            for h, ports in self.net.get(p, {}).items():
                out.setdefault(h, set()).update(ports)
        return out

    def app_of_win(self, w):
        return self.ps.get(w["pid"], {}).get("app")

    def inside(self, pid):
        """a process and all below it"""
        kids = {}
        for p, q in self.ps.items():
            kids.setdefault(q["up"], []).append(p)
        out, todo = [], [pid]
        while todo:
            p = todo.pop()
            if p in self.ps and p not in out:
                out.append(p)
                todo += kids.get(p, [])
        return out

    def index(self):
        """names of the files in home, hidden ones left out; read in the background by fd"""
        def read():
            out = subprocess.run(["fd", "--color=never", "-E", "node_modules", "-E", "vendor", "-E", "venv", "-E", "__pycache__", "-E", "build", ".", HOME],
                                 stdout=subprocess.PIPE, stderr=subprocess.DEVNULL).stdout
            self.files = [(os.path.basename(p.rstrip("/")).lower(), p.rstrip("/")) for p in out.decode("utf-8", "replace").splitlines()]
        self.filed = threading.Thread(target=read, daemon=True)
        self.filed.start()

    def launchers(self):
        if self.desktop is None:
            self.desktop = {}
            for d in (HOME + "/.local/share", "/usr/local/share", "/usr/share", "/var/lib/flatpak/exports/share", HOME + "/.local/share/flatpak/exports/share"):
                for f in glob.glob(d + "/applications/**/*.desktop", recursive=True):
                    i = os.path.relpath(f, d + "/applications").replace("/", "-")
                    if i in self.desktop:
                        continue
                    c = configparser.RawConfigParser(strict=False, interpolation=None)
                    try:
                        c.read(f, encoding="utf-8")
                        e = c["Desktop Entry"]
                    except (configparser.Error, KeyError, UnicodeDecodeError, OSError):
                        continue
                    self.desktop[i] = None if e.get("nodisplay", "").lower() == "true" or e.get("hidden", "").lower() == "true" or e.get("type") != "Application" else (e.get("name", i), e.get("icon", ""))
        return {k: v for k, v in self.desktop.items() if v}


class Scene:
    def __init__(self, w, focus):
        self.w, self.focus, self.nodes, self.links = w, focus, {}, {}

    def add(self, up, n):
        """a node, below `up`; one that is already there only gets a line to it"""
        if n is None:
            return None
        i = n["id"]
        if i in self.nodes:
            if up is not None and up != i:
                self.link(up, i, n.get("live", 0))
            return i
        n["up"] = up
        self.nodes[i] = n
        return i

    def link(self, a, b, live=0):
        if a == b or a not in self.nodes or b not in self.nodes or self.nodes[a]["up"] == b or self.nodes[b]["up"] == a:
            return
        self.links[tuple(sorted((a, b)))] = live

    # ── how each thing looks ──
    def desk(self, i):
        d = self.w.desks.get(i)
        ws = [w for w in self.w.wins if w["workspace"]["id"] == i]
        return {"id": f"desk:{i}", "kind": "desk", "name": d["name"] if d and d["name"] != str(i) else f"Desktop {i}", "num": i, "on": i == self.w.active,
                "panes": [{"a": w["address"], "c": w["class"], "g": w["at"] + w["size"], "f": w["floating"]} for w in ws], "screen": d["monitorID"] if d else 0,
                "facts": [["Windows", str(len(ws))], ["Screen", d["monitor"] if d else "none yet"]]}

    def win(self, w):
        key = self.w.app_of_win(w)
        a = self.w.apps.get(key)
        s = self.w.out.get(key)
        hid = w["workspace"]["name"] == "special:minimized"
        f = [["App", a["title"] if a else w["class"]], ["Desktop", "minimised" if hid else w["workspace"]["name"]], ["Size", f"{w['size'][0]} × {w['size'][1]}"]]
        if a:
            f += [["Memory of the app", size(a["mem"])], ["Processor", f"{a['cpu'] / M.CORES * 100:.0f}%"]]
        if s:
            f.append(["Volume", "muted" if s["mute"] else f"{s['volume'] * 100:.0f}%"])
        return {"id": "win:" + w["address"], "kind": "win", "name": w["title"] or w["class"], "cls": w["class"], "address": w["address"], "ws": w["workspace"]["id"], "app": key, "pid": w["pid"], "hid": hid,
                "size": w["size"], "live": min(1, a["cpu"]) if a else 0, "sound": s, "on": w.get("focusHistoryID") == 0, "facts": f}

    def app(self, key):
        a = self.w.apps.get(key)
        if not a:
            return None
        s = self.w.out.get(key)
        h = self.w.hosts(a["pids"])
        f = [["Memory", size(a["mem"])], ["Processor", f"{a['cpu'] / M.CORES * 100:.0f}%"], ["Processes", str(len(a["pids"]))]]
        if h:
            f.append(["Connected to", f"{len(h)} address{'es' if len(h) > 1 else ''}"])
        if s:
            f.append(["Volume", "muted" if s["mute"] else f"{s['volume'] * 100:.0f}%"])
        if not a["own"]:
            f.append(["Belongs to", "the system"])
        return {"id": "app:" + key, "kind": "app", "name": a["title"], "cls": a["title"], "app": key, "live": min(1, a["cpu"]), "sound": s,
                "canEnd": a["own"] and a["name"] not in M.KEEP, "weight": min(1, (a["mem"] / self.w.mem["total"] * 8) ** 0.5), "facts": f}

    def pid(self, p):
        q = self.w.ps.get(p)
        if not q:
            return None
        return {"id": f"pid:{p}", "kind": "pid", "name": M.full_name(p, q["name"]), "app": q.get("app"), "pid": p, "live": min(1, q.get("load", 0)),
                "facts": [["Number", str(p)], ["Memory", size(q["mem"] + q["swap"])], ["Processor", f"{q.get('load', 0) / M.CORES * 100:.0f}%"]]}

    def path(self, p):
        try:
            s = os.stat(p)
        except OSError:
            return None
        d = stat.S_ISDIR(s.st_mode)
        f = [["In", tidy(os.path.dirname(p))], ["Changed", ago(s.st_mtime)]]
        if not d:
            f.append(["Size", size(s.st_size)])
        return {"id": ("dir:" if d else "file:") + p, "kind": "dir" if d else "file", "name": os.path.basename(p) or "/", "path": p, "glyph": "folder" if d else kind_of(p),
                "hot": time.time() - s.st_mtime < 900, "facts": f}

    def host(self, h, ports=()):
        apps = {self.w.ps[p]["app"] for p, l in self.w.net.items() if h in l and p in self.w.ps}
        near = re.match(r"(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|f[cd])", h)
        return {"id": "host:" + h, "kind": "host", "name": h, "glyph": "lan" if near else "language",
                "facts": [["Where", "local network" if near else "internet"], ["Ports", ", ".join(sorted(ports, key=lambda x: int(x) if x.isdigit() else 0)[:6]) or "none open"], ["Used by", ", ".join(sorted(self.w.apps[a]["title"] for a in apps if a in self.w.apps)) or "nothing now"]]}

    def hub(self, h):
        w = self.w
        n = {"net": ("Internet", "public"), "out": ("Speakers", "volume_up"), "mic": ("Microphone", "mic"), "cam": ("Camera", "videocam"), "min": ("Minimised", "minimize"),
             "back": ("Background", "layers"), "recent": ("Recent files", "schedule"), "claude": ("Claude", "asterisk"), "serve": ("Servers", "dns"), "near": ("Devices", "cable")}[h]
        f = {"net": lambda: [["Apps connected", str(len({w.ps[p]["app"] for p in w.net if p in w.ps}))], ["Addresses", str(len(w.hosts(w.net)))]],
             "out": lambda: [["Apps with sound", str(len(w.out))]], "mic": lambda: [["In use by", ", ".join(w.apps[k]["title"] for k in w.mic)]],
             "claude": lambda: [["Sessions", str(len(self.sessions()))]], "serve": lambda: [["Listening on", f"{len(w.listen)} ports"], ["Open to the network", str(sum(o["wide"] for o in w.listen.values()))]],
             "near": lambda: [["USB", str(len(w.usb))], ["Bluetooth", str(len(w.blue))]],
             "back": lambda: [["Apps without a window", str(len(self.background()))]]}.get(h, lambda: [])()
        return {"id": "hub:" + h, "kind": "hub", "name": n[0], "glyph": n[1], "alarm": h in ("mic", "cam"), "live": 1 if h == "out" and any(o["live"] for o in w.out.values()) else 0, "facts": f}

    def sessions(self):
        return [p for p, q in sorted(self.w.ps.items()) if q["name"] == "claude" and p in self.w.cwd and self.window_of(p)]

    def window_of(self, p):
        by = {w["pid"]: w for w in self.w.wins}
        while p in self.w.ps:
            if p in by:
                return by[p]
            p = self.w.ps[p]["up"]

    def session(self, p):
        q, w = self.w.ps[p], self.window_of(p)
        return {"id": f"claude:{p}", "kind": "claude", "name": os.path.basename(self.w.cwd[p]), "glyph": "asterisk", "pid": p, "app": q["app"], "path": self.w.cwd[p], "address": w["address"], "live": min(1, q.get("load", 0)),
                "facts": [["In", tidy(self.w.cwd[p])], ["Started", ago(self.w.boot + q["start"] / M.TICK)], ["Memory", size(q["mem"] + q["swap"])], ["Processor", f"{q.get('load', 0) / M.CORES * 100:.0f}%"]]}

    def port(self, n):
        o = self.w.listen.get(n)
        if not o:
            return None
        a = self.w.apps.get(self.w.ps.get(o["pid"], {}).get("app"), {})
        return {"id": "port:" + n, "kind": "port", "name": f"{o['name'] or a.get('title', '')} :{n}", "glyph": "dns", "port": n, "app": a.get("key"),
                "facts": [["Port", n], ["App", o["name"] or a.get("title", "")], ["Reachable from", "the network" if o["wide"] else "this computer only"]]}

    def interfaces(self):
        try:
            l = json.loads(run("ip", "-j", "addr"))
        except ValueError:
            return []
        out = []
        for i in l:
            n, ip = i["ifname"], next((a["local"] for a in i.get("addr_info", []) if a["family"] == "inet"), "")
            if n == "lo" or i["operstate"] == "DOWN" or not ip:
                continue
            hot = n.startswith("wl") and ip.startswith("10.42.")
            name, g = ("Hotspot", "wifi_tethering") if hot else ("Wi-Fi", "wifi") if n.startswith("wl") else ("Cable", "settings_ethernet") if n.startswith("e") else ("Tailscale", "vpn_lock") if n.startswith("tailscale") else (n, "lan")
            d, u = self.w.rates.get(n, (0, 0))
            out.append({"id": "link:" + n, "kind": "link", "name": name, "glyph": g, "address": ip, "live": min(1, (d + u) / 2e6) ** 0.5,
                        "facts": [["Address", ip], ["Down", size(int(d)) + "/s"], ["Up", size(int(u)) + "/s"], ["Interface", n]]})
        return out

    def devices(self):
        out = []
        for m in hypr("monitors"):
            out.append({"id": "dev:" + m["name"], "kind": "dev", "name": m["model"] or m["name"], "glyph": "desktop_windows", "facts": [["Kind", "screen"], ["Size", f"{m['width']} × {m['height']}"], ["Rate", f"{m['refreshRate']:.0f} Hz"], ["Port", m["name"]]]})
        for how, l in (("USB", self.w.usb), ("Bluetooth", self.w.blue)):
            for k, n in enumerate(l):
                t = n.lower()
                g = "keyboard" if "keyboard" in t else "mouse" if "mouse" in t or "receiver" in t else "videocam" if "cam" in t else "settings_ethernet" if "lan" in t or "ethernet" in t else "headphones" if how == "Bluetooth" else "usb"
                out.append({"id": f"dev:{how}{k}:{n}", "kind": "dev", "name": n, "glyph": g, "facts": [["Kind", how + " device"]]})
        return out

    def background(self):
        shown = {self.w.app_of_win(w) for w in self.w.wins}
        return sorted((a for k, a in self.w.apps.items() if k not in shown and a["own"]), key=lambda a: -a["mem"])

    def recent(self, n):
        try:
            t = open(HOME + "/.local/share/recently-used.xbel", encoding="utf-8").read()
        except OSError:
            return []
        l = [(m[2], urllib.parse.unquote(html.unescape(m[1])[7:])) for m in re.finditer(r'<bookmark href="(file://[^"]+)"[^>]*?modified="([^"]+)"', t)]
        out = []
        for _, p in sorted(l, reverse=True):
            if p not in out and not SECRET.search(p) and os.path.exists(p):
                out.append(p)
                if len(out) == n:
                    break
        return out

    def users(self, path):
        """apps that have something open at or below a path"""
        out = {}
        for p in self.w.ps:
            for t in self.w.fds.get(p, ()):
                if t == path or t.startswith(path.rstrip("/") + "/"):
                    out[self.w.ps[p]["app"]] = 1
            c = self.w.cwd.get(p)
            if c and (c == path or c.startswith(path.rstrip("/") + "/")):
                out[self.w.ps[p]["app"]] = 1
        return list(out)

    # ── parts that several scenes share ──
    def around(self, me, pids, procs):
        """what a group of processes is connected to"""
        w, ps = self.w, self.w.ps
        for p in sorted((p for p in pids if p in ps), key=lambda p: -(ps[p]["mem"] + ps[p]["swap"]))[:procs]:
            self.add(me, self.pid(p))
        dirs, files = {}, {}
        for p in pids:
            if p in w.cwd:
                dirs[w.cwd[p]] = p
            for t in w.fds.get(p, ()):
                files[t] = p
        for d in sorted(dirs)[:4]:
            self.add(me, self.path(d))
        for t in sorted(files)[:8]:
            self.add(me, self.path(t))
        hosts = w.hosts(pids)
        if hosts:
            net = self.add(me, self.hub("net"))
            for h in sorted(hosts, key=lambda h: (-len(hosts[h]), h))[:9]:
                self.add(net, self.host(h, hosts[h]))
        for p in pids:
            if p in w.videos:
                self.add(me, self.hub("cam"))
        key = next((ps[p]["app"] for p in pids if p in ps), None)
        if key in w.out:
            self.add(me, self.hub("out"))
        if key in w.mic:
            self.add(me, self.hub("mic"))

    def wire(self):
        """lines from apps and windows to the hubs that are in the scene"""
        for i, n in list(self.nodes.items()):
            if n["kind"] not in ("win", "app") or n.get("app") not in self.w.apps:
                continue
            k = n["app"]
            if self.w.hosts(self.w.pids(k)):
                self.link(i, "hub:net", 0.5)
            if k in self.w.out:
                self.link(i, "hub:out", 1 if self.w.out[k]["live"] else 0)
            if k in self.w.mic:
                self.link(i, "hub:mic", 1)
            if any(p in self.w.videos for p in self.w.pids(k)):
                self.link(i, "hub:cam", 1)

    # ── scenes ──
    def build(self):
        kind, _, v = self.focus.partition(":")
        f = getattr(self, "at_" + kind, None)
        if not f or f(v) is False:
            self.nodes, self.links, self.focus = {}, {}, "core"
            self.at_core("")
        self.wire()
        return {"focus": self.focus, "swarm": self.w.swarm(), "feed": self.w.lately(), "nodes": list(self.nodes.values()), "links": [[a, b, l] for (a, b), l in self.links.items()]}

    def at_core(self, _):
        w = self.w
        m = w.mem
        self.add(None, {"id": "core", "kind": "core", "name": os.uname().nodename, "live": min(1, sum(a["cpu"] for a in w.apps.values()) / M.CORES),
                        "facts": [["On for", (lambda h: f"{int(h // 24)} days {int(h % 24)} h" if h >= 24 else f"{int(h)} h {int(h % 1 * 60)} min")((time.time() - w.boot) / 3600)], ["Linux", os.uname().release.split("-")[0]], ["Memory free", size(m["free"])],
                                  ["Apps", str(len(w.apps))], ["Processes", str(len(w.ps))], ["Windows", str(len(w.wins))]]})
        for i in sorted(i for i in w.desks if i > 0):
            d = self.add("core", self.desk(i))
            for x in w.wins:
                if x["workspace"]["id"] == i:
                    self.add(d, self.win(x))
        if any(x["workspace"]["name"] == "special:minimized" for x in w.wins):
            self.at_hub_min("core")
        for h, on in (("mic", w.mic), ("cam", w.videos), ("out", True), ("net", True)):
            if on:
                self.add("core", self.hub(h))
        for i in self.interfaces():
            self.add("hub:net", i)
        if self.sessions():
            self.parts("claude", self.add("core", self.hub("claude")))
        self.parts("serve", self.add("core", self.hub("serve")), 6)
        r = self.add("core", self.hub("recent"))
        for p in self.recent(6):
            self.add(r, self.path(p))
        for d in ["/"] + sorted(glob.glob(f"/run/media/{os.environ.get('USER', '')}/*")):
            self.add("core", self.disk(d))
        self.parts("near", self.add("core", self.hub("near")))
        b = self.add("core", self.hub("back"))
        for a in self.background()[:9]:
            self.add(b, self.app(a["key"]))

    def parts(self, h, up, most=30):
        if h == "claude":
            for p in self.sessions():
                i = self.add(up, self.session(p))
                self.link(i, "win:" + self.window_of(p)["address"], 0.3)
        elif h == "serve":
            for n in sorted(self.w.listen, key=lambda n: (not self.w.listen[n]["wide"], int(n)))[:most]:
                self.add(up, self.port(n))
        else:
            for d in self.devices():
                self.add(up, d)

    def at_claude(self, v):
        if not v.isdigit() or int(v) not in self.sessions():
            return False
        me = self.add(None, self.session(int(v)))
        self.add(me, self.win(self.window_of(int(v))))
        d = self.add(me, self.path(self.w.cwd[int(v)]))
        for t, p in [c for c in self.w.changed if c[1].startswith(self.w.cwd[int(v)] + "/")][:10]:
            self.add(d, self.path(p))
        self.around(me, self.w.inside(int(v)), 9)

    def at_port(self, v):
        me = self.add(None, self.port(v))
        if not me:
            return False
        o = self.w.listen[v]
        self.add(me, self.hub("serve"))
        if o["pid"] in self.w.ps:
            a = self.add(me, self.app(self.w.ps[o["pid"]]["app"]))
            self.add(a, self.pid(o["pid"]))
            for d in {self.w.cwd[p] for p in self.w.inside(o["pid"]) if p in self.w.cwd}:
                self.add(me, self.path(d))

    def at_link(self, v):
        n = next((i for i in self.interfaces() if i["id"] == "link:" + v), None)
        if not n:
            return False
        self.add(self.add(None, n), self.hub("net"))

    def at_dev(self, v):
        n = next((i for i in self.devices() if i["id"] == "dev:" + v), None)
        if not n:
            return False
        me = self.add(None, n)
        self.add(me, self.hub("near"))
        for i, d in self.w.desks.items():
            if i > 0 and d["monitor"] == v:
                self.add(me, self.desk(i))

    def disk(self, p):
        try:
            s = os.statvfs(p)
        except OSError:
            return None
        if p == "/":
            p, name = HOME, "Home"
        else:
            name = os.path.basename(p)
        return {"id": "dir:" + p, "kind": "dir", "name": name, "path": p, "glyph": "hard_drive" if name != "Home" else "home",
                "facts": [["Free", size(s.f_bavail * s.f_frsize)], ["Disk", size(s.f_blocks * s.f_frsize)]]}

    def at_then(self, _):
        """an earlier moment of the last twelve hours; the windows of then come from Rewind"""
        w, o = self.w, self.w.then
        if not o:
            return False
        at = o["at"]
        front = next((x["c"] for x in o["wins"] if x["a"] == o["f"]), "")
        gap = int((time.time() - at) / 60)
        me = self.add(None, {"id": "then", "kind": "then", "name": time.strftime("%H:%M", time.localtime(at)), "glyph": "history" if o["on"] else "bedtime",
                             "facts": [["That is", f"{gap // 60} h {gap % 60} min ago"]] + ([["In front", front or "the desktop"], ["Windows", str(len(o["wins"]))]] if o["on"] else [["Then", "off or asleep"]])})
        now = {x["address"]: x for x in w.wins} if o["same"] else {}
        if o["on"]:
            for i in sorted({x["ws"] for x in o["wins"]}):
                l = [x for x in o["wins"] if x["ws"] == i]
                name = self.desk(i)["name"]
                d = self.add(me, {"id": f"desk:{i}", "kind": "desk", "name": name, "num": i, "past": True, "on": i == o["ws"], "panes": [x for x in l if not x["m"]], "screen": l[0]["s"], "facts": [["Windows then", str(len(l))]]})
                for x in l:
                    if x["a"] in now and now[x["a"]]["class"] == x["c"]:
                        self.add(d, self.win(now[x["a"]]) | {"on": x["a"] == o["f"]})
                    else:
                        self.add(d, {"id": "gone:" + x["a"], "kind": "gone", "name": x["c"], "cls": x["c"], "on": x["a"] == o["f"], "facts": [["App", x["c"]], ["Now", "closed"]]})
        near = [p for t, p in sorted(w.changed_all, key=lambda c: abs(c[0] - at)) if abs(t - at) < 1200][:10]
        if near:
            h = self.add(me, {"id": "hub:then", "kind": "hub", "name": "Files of then", "glyph": "edit", "facts": [["Last changed", "within 20 minutes of then"], ["Found", str(len(near))]]})
            for p in sorted(near):
                self.add(h, self.path(p))
        born = [k for k, a in w.apps.items() if a["own"] and abs(w.started(k) - at) < 900][:10]
        if born:
            h = self.add(me, {"id": "hub:born", "kind": "hub", "name": "Started then", "glyph": "play_arrow", "facts": [["Still running", str(len(born))]]})
            for k in sorted(born):
                self.add(h, self.app(k))

    def at_hub_min(self, up):
        h = self.add(up, self.hub("min"))
        for x in self.w.wins:
            if x["workspace"]["name"] == "special:minimized":
                self.add(h, self.win(x))

    def at_desk(self, v):
        if not v.isdigit():
            return False
        me = self.add(None, self.desk(int(v)))
        for x in self.w.wins:
            if x["workspace"]["id"] == int(v):
                i = self.add(me, self.win(x))
                for p in self.w.inside(x["pid"]):
                    if p in self.w.cwd:
                        self.add(i, self.path(self.w.cwd[p]))
                        break
        for i in sorted(i for i in self.w.desks if i > 0 and i != int(v)):
            self.add(me, self.desk(i))
        self.add(me, self.hub("net"))
        self.add(me, self.hub("out"))

    def at_win(self, v):
        x = next((x for x in self.w.wins if x["address"] == v), None)
        if not x:
            return False
        me = self.add(None, self.win(x))
        if x["workspace"]["id"] > 0:
            self.add(me, self.desk(x["workspace"]["id"]))
        else:
            self.add(me, self.hub("min"))
        a = self.add(me, self.app(self.w.app_of_win(x)))
        if a:
            for y in self.w.wins:
                if y is not x and self.w.app_of_win(y) == self.w.app_of_win(x):
                    self.add(a, self.win(y))
        self.around(me, self.w.inside(x["pid"]), 8)

    def at_app(self, v):
        me = self.add(None, self.app(v))
        if not me:
            return False
        for x in self.w.wins:
            if self.w.app_of_win(x) == v:
                self.add(me, self.win(x))
        self.around(me, self.w.pids(v), 12)

    def at_pid(self, v):
        me = self.add(None, self.pid(int(v))) if v.isdigit() else None
        if not me:
            return False
        q = self.w.ps[int(v)]
        self.add(me, self.app(q["app"]))
        if q["up"] in self.w.ps:
            self.add(me, self.pid(q["up"]))
        for p in [p for p, x in self.w.ps.items() if x["up"] == int(v)][:12]:
            k = self.add(me, self.pid(p))
            for c in [c for c, x in self.w.ps.items() if x["up"] == p][:3]:
                self.add(k, self.pid(c))
        self.around(me, [int(v)], 0)

    def at_dir(self, v):
        n = self.path(v)
        if not n or n["kind"] != "dir":
            return False
        if v == HOME:
            n["name"], n["glyph"] = "Home", "home"
        me = self.add(None, n)
        try:
            l = [e for e in os.scandir(v) if not e.name.startswith(".")]
        except OSError:
            l = []

        def when(e):
            try:
                return e.stat(follow_symlinks=False).st_mtime
            except OSError:
                return 0
        l.sort(key=lambda e: -when(e))
        n["facts"].append(["Inside", f"{len(l)} things" + (", the 26 newest shown" if len(l) > 26 else "")])
        if v != "/":
            self.add(me, self.path(os.path.dirname(v)))
        for a in self.users(v)[:5]:
            self.add(me, self.app(a))
        for e in sorted(l[:26], key=lambda e: (not e.is_dir(), e.name.lower())):
            self.add(me, self.path(e.path))

    def at_file(self, v):
        n = self.path(v)
        if not n or n["kind"] != "file":
            return False
        me = self.add(None, n)
        up = self.add(me, self.path(os.path.dirname(v)))
        for a in self.users(v)[:6]:
            self.add(me, self.app(a))
        try:
            near = sorted((e for e in os.scandir(os.path.dirname(v)) if e.is_file() and not e.name.startswith(".") and e.path != v), key=lambda e: -e.stat().st_mtime)[:7]
        except OSError:
            near = []
        for e in near:
            self.add(up, self.path(e.path))
        same = [p for b, p in self.w.files if b == os.path.basename(v).lower() and p != v][:6]
        if same:
            h = self.add(me, {"id": "hub:same", "kind": "hub", "name": "Same name", "glyph": "content_copy", "facts": [["Elsewhere", str(len(same))]]})
            for p in same:
                self.add(h, self.path(p))

    def at_host(self, v):
        ports = self.w.hosts(self.w.net).get(v, set())
        me = self.add(None, self.host(v, ports))
        self.add(me, self.hub("net"))
        for p, l in self.w.net.items():
            if v in l and p in self.w.ps:
                a = self.add(me, self.app(self.w.ps[p]["app"]))
                if a:
                    self.add(a, self.pid(p))

    def at_hub(self, v):
        w = self.w
        if v == "min":
            self.at_hub_min(None)
        elif v in ("claude", "serve", "near"):
            self.parts(v, self.add(None, self.hub(v)))
        elif v == "back":
            me = self.add(None, self.hub(v))
            for a in self.background()[:30]:
                self.add(me, self.app(a["key"]))
        elif v == "recent":
            me = self.add(None, self.hub(v))
            for p in self.recent(24):
                self.add(me, self.path(p))
        elif v in ("net", "out", "mic", "cam"):
            me = self.add(None, self.hub(v))
            for i in self.interfaces() if v == "net" else []:
                self.add(me, i)
            keys = {"net": {w.ps[p]["app"] for p in w.net if p in w.ps}, "out": set(w.out), "mic": set(w.mic), "cam": {w.ps[p]["app"] for p in w.videos if p in w.ps}}[v]
            for k in sorted(keys):
                a = self.add(me, self.app(k))
                if v == "net" and a:
                    hs = w.hosts(w.pids(k))
                    for h in sorted(hs, key=lambda h: (-len(hs[h]), h))[:max(3, 24 // len(keys))]:
                        self.add(a, self.host(h, hs[h]))
                elif a:
                    for x in w.wins:
                        if w.app_of_win(x) == k:
                            self.add(a, self.win(x))
        else:
            return False

    def at_find(self, q):
        """what matches, best first; every word has to be in it"""
        words = q.lower().split()
        me = self.add(None, {"id": "find:" + q, "kind": "find", "name": q, "glyph": "search", "facts": []})
        if not words:
            return
        hits = []

        def try_(text, bonus, make, name=None):
            t = text.lower()
            if not all(x in t for x in words):
                return
            n = (name or text).lower()
            s = bonus + (40 if n == q.lower() else 25 if n.startswith(words[0]) else 12 if re.search(r"\b" + re.escape(words[0]), n) else 0) - min(12, len(n) / 8)
            hits.append((s, len(hits), make))
        for x in self.w.wins:
            try_(x["class"] + " " + x["title"], 60, lambda x=x: self.win(x), x["class"])
        for p in self.sessions():
            try_("claude " + os.path.basename(self.w.cwd[p]), 48, lambda p=p: self.session(p))
        for n, o in self.w.listen.items():
            x = self.port(n)
            try_("server port " + x["name"], 42, lambda x=x: x, x["name"])
        for d in self.devices():
            try_(d["name"], 38, lambda d=d: d)
        for i in self.w.desks:
            if i > 0:
                try_(f"desktop {i} {self.w.desks[i]['name']}", 45, lambda i=i: self.desk(i))
        for k, n, d in FEATURES:
            try_(n + " " + d, 50, lambda k=k, n=n: {"id": "feat:" + k, "kind": "feat", "name": n, "facts": []}, n)
        for n, g, c in COMMANDS:
            try_(n, 40, lambda n=n, g=g, c=c: {"id": "cmd:" + c, "kind": "cmd", "name": n, "glyph": g, "ipc": c.split(), "facts": [["Kind", "command"]]})
        for k, a in self.w.apps.items():
            try_(a["title"], 28, lambda k=k: self.app(k))
        for i, (n, icon) in self.w.launchers().items():
            try_(n, 35, lambda i=i, n=n, c=icon: {"id": "launch:" + i, "kind": "launch", "name": n, "cls": c + " " + i + " " + n, "desktop": i.removesuffix(".desktop"), "facts": [["Kind", "app, not opened yet"]]})
        few = []
        for b, p in self.w.files:
            if words[0] in b or len(words) > 1:
                t = b if len(words) == 1 else p.lower()
                if words[-1] in b and all(x in t for x in words):
                    few.append((0 if b.startswith(words[0]) else 1, p.count("/"), len(b), p))
        few.sort()
        for i, (a, _, _, p) in enumerate(few[:14]):
            hits.append((30 - a * 14 - i, len(hits), lambda p=p: self.path(p)))
        hits.sort(key=lambda h: (-h[0], h[1]))
        n = 0
        for _, _, make in hits:
            if self.add(me, make()):
                n += 1
            if n >= 16:
                break
        self.nodes[me]["facts"] = [["Found", str(len(hits) + max(0, len(few) - 14))], ["Files known", f"{len(self.w.files):,}".replace(",", ".") if self.w.files else "reading…"]]


def main():
    w = World()
    focus, rest, n = "core", b"", 0
    w.index()
    w.look()

    def say():
        try:
            line = json.dumps({"n": n, **Scene(w, focus).build()})
        except Exception as e:      # one odd process or window must not stop everything
            print("nexus:", focus.split(":")[0], repr(e), file=sys.stderr, flush=True)
            return
        print(line, flush=True)
    if len(sys.argv) > 1:
        time.sleep(0.4)
        w.look()
        w.filed.join()
        focus = sys.argv[1]
        return say()
    say()
    nap = 0.35
    while True:
        end = time.monotonic() + nap
        nap = 1.0
        asked = False
        while (left := end - time.monotonic()) > 0 and not asked:
            if not select.select([0], [], [], left)[0]:
                break
            got = os.read(0, 65536)
            if not got:
                return
            rest += got
            while b"\n" in rest:
                line, rest = rest.split(b"\n", 1)
                try:
                    o = json.loads(line)
                except ValueError:
                    continue
                if o.get("then"):
                    w.then = o["then"]
                if "focus" in o:
                    focus, n, asked = o["focus"], o.get("n", 0), True
                elif "volume" in o and o["volume"][0] in w.out:
                    for i in w.out[o["volume"][0]]["ids"]:
                        run("pactl", "set-sink-input-volume", str(i), f"{max(0, min(1, o['volume'][1])) * 100:.0f}%")
                    w.sound()
                    asked = True
                elif "mute" in o and o["mute"] in w.out:
                    for i in w.out[o["mute"]]["ids"]:
                        run("pactl", "set-sink-input-mute", str(i), "0" if w.out[o["mute"]]["mute"] else "1")
                    w.sound()
                    asked = True
                elif "end" in o:
                    a = w.apps.get(o["end"])
                    if a and a["own"] and a["name"] not in M.KEEP:
                        for pid in a["tops"]:
                            try:        # still the same process, not a new one with its number
                                s = M.read(f"/proc/{pid}/stat")
                                if int(s[s.rindex(")") + 2:].split()[19]) == w.ps[pid]["start"]:
                                    os.kill(pid, signal.SIGTERM)
                            except (OSError, ValueError, IndexError, KeyError):
                                pass
        if not asked:
            try:
                w.look()
            except (KeyError, ValueError, OSError) as e:
                print("nexus:", repr(e), file=sys.stderr, flush=True)
        say()


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
