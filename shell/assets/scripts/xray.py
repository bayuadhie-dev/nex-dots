#!/usr/bin/env python3
"""X-Ray collector (services/Xray.qml): one JSON line per second about what runs behind
every window. Read-only: /proc, hyprctl and `git status`. Runs only while X-Ray is open."""
import glob, json, os, subprocess, sys, time

TICK = os.sysconf("SC_CLK_TCK")
CORES = os.cpu_count() or 1
PAGE = os.sysconf("SC_PAGE_SIZE")
HOME = os.path.expanduser("~")
SHELLS = {"fish", "zsh", "bash", "sh", "dash", "nu"}


def read(path):
    try:
        with open(path, "rb") as f:
            return f.read().decode("utf-8", "replace")
    except OSError:
        return ""


def hypr(what):
    try:
        return json.loads(subprocess.run(["hyprctl", what, "-j"], capture_output=True, text=True, timeout=2).stdout)
    except Exception:
        return []


def processes():
    procs = {}
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        s = read(f"/proc/{d}/stat")
        if not s:
            continue
        name = s[s.index("(") + 1:s.rindex(")")]
        f = s[s.rindex(")") + 2:].split()
        procs[int(d)] = {"name": name, "ppid": int(f[1]), "tty": int(f[4]), "tpgid": int(f[5]),
                         "cpu": int(f[11]) + int(f[12]), "start": int(f[19])}
    return procs


def tree(root, kids, stop):
    """root and its descendants, but not programs that have a window of their own"""
    out, todo = [], [root]
    while todo:
        p = todo.pop()
        out.append(p)
        todo += [k for k in kids.get(p, []) if k not in stop]
    return out


mem_cache = {}


def memory(pid, now):
    """proportional share in bytes; private memory where that is not readable"""
    old = mem_cache.get(pid)
    if old and now - old[0] < 4:
        return old[1]
    val = 0
    for line in read(f"/proc/{pid}/smaps_rollup").splitlines():
        if line.startswith("Pss:"):
            val = int(line.split()[1]) * 1024
            break
    if not val:
        s = read(f"/proc/{pid}/statm").split()
        val = max(0, int(s[1]) - int(s[2])) * PAGE if len(s) > 2 else 0
    mem_cache[pid] = (now, val)
    return val


def sockets():
    listen, live = {}, set()
    for path in ("/proc/net/tcp", "/proc/net/tcp6"):
        for line in read(path).splitlines()[1:]:
            f = line.split()
            if f[3] == "0A":
                listen[f[9]] = int(f[1].rsplit(":", 1)[1], 16)
            elif f[3] == "01":
                live.add(f[9])
    return listen, live


def net(pids, listen, live):
    ports, conns = set(), set()
    for p in pids:
        try:
            fds = os.listdir(f"/proc/{p}/fd")
        except OSError:
            continue
        for fd in fds:
            try:
                t = os.readlink(f"/proc/{p}/fd/{fd}")
            except OSError:
                continue
            if t.startswith("socket:["):
                i = t[8:-1]
                if i in listen:
                    ports.add(listen[i])
                elif i in live:
                    conns.add(i)
    return sorted(ports), len(conns)


git_cache = {}


def git(cwd, now):
    old = git_cache.get(cwd)
    if old and now - old[0] < 6:
        return old[1]
    d, res = cwd, None
    while d and d != "/":
        if os.path.exists(d + "/.git"):
            try:
                r = subprocess.run(["git", "--no-optional-locks", "-c", "core.fsmonitor=false", "-C", d, "status",
                                    "--porcelain", "--branch"], capture_output=True, text=True, timeout=1.5)
                lines = r.stdout.splitlines()
                if r.returncode == 0 and lines:
                    b = lines[0][3:].replace("No commits yet on ", "").split("...")[0]
                    res = {"branch": b, "dirty": len(lines) - 1, "repo": os.path.basename(d)}
            except Exception:
                pass
            break
        d = os.path.dirname(d)
    git_cache[cwd] = (now, res)
    return res


def command(pid, name):
    """program and subcommand only: other arguments may hold private things"""
    a = [x for x in read(f"/proc/{pid}/cmdline").split("\0") if x]
    if not a:
        return name
    # Chromium's children hold their whole command line in one string
    prog = os.path.basename(a[0].split(" -")[0]).lstrip("-")
    if len(prog) < 2:
        try:
            prog = os.path.basename(os.readlink(f"/proc/{pid}/exe"))
        except OSError:
            prog = name
    rest = a[1:]
    if prog.split(".")[0].rstrip("0123456789") in ("node", "python", "bun", "deno", *SHELLS) and rest and not rest[0].startswith("-"):
        prog, rest = os.path.basename(rest[0]), rest[1:]
    sub = rest[0] if rest and rest[0].isalpha() and len(rest[0]) < 16 else ""
    return (prog + " " + sub).strip()[:32]


def terminal(root, procs, kids):
    """what the shell inside a terminal window is running right now, and where"""
    for k in sorted(kids.get(root, []), key=lambda p: procs[p]["start"]):
        fg = procs[k]["tpgid"]
        # pseudo-terminals only: everything else inherits the login console
        if fg <= 0 or not 136 <= (procs[k]["tty"] >> 8 & 0xfff) <= 143:
            continue
        pid = fg if fg in procs else k
        try:
            cwd = os.readlink(f"/proc/{pid}/cwd")
        except OSError:
            cwd = ""
        return pid, command(pid, procs[pid]["name"]), cwd
    return None


last, last_t = {}, 0
while True:
    began = time.time()
    clients = [c for c in hypr("clients") if c.get("mapped") and c.get("class")]
    monitors = hypr("monitors")
    procs = processes()
    now = time.monotonic()
    kids = {}
    for p, v in procs.items():
        kids.setdefault(v["ppid"], []).append(p)
    roots = {c["pid"] for c in clients if c["pid"] in procs}
    shown = {m["activeWorkspace"].get("id") for m in monitors}
    listen, live = sockets()
    up = float(read("/proc/uptime").split()[0])
    apps = {}
    for r in roots:
        t = tree(r, kids, roots - {r})
        used = sum(procs[p]["cpu"] - last[p] for p in t if p in last)
        ports, conns = net(t, listen, live)
        a = {"procs": len(t), "mem": sum(memory(p, now) for p in t),
             "cpu": max(0, used / TICK / (now - last_t) / CORES * 100) if last_t else 0,
             "age": up - procs[r]["start"] / TICK, "ports": ports[:4], "conns": conns}
        groups = {}
        for p in t:
            g = groups.setdefault(command(p, procs[p]["name"]).split(" ")[0], [0, 0])
            g[0] += 1
            g[1] += memory(p, now)
        a["top"] = sorted(([k, *v] for k, v in groups.items()), key=lambda g: -g[2])[:6]
        term = terminal(r, procs, kids)
        if term:
            pid, cmd, cwd = term
            a["cmd"], a["idle"] = cmd, cmd in SHELLS and len([x for x in read(f"/proc/{pid}/cmdline").split("\0") if x]) < 3
            a["cwd"] = cwd.replace(HOME, "~", 1) if cwd.startswith(HOME) else cwd
            a["cmdAge"] = up - procs[pid]["start"] / TICK
            a["git"] = git(cwd, now) if cwd else None
        apps[r] = a
    last, last_t = {p: v["cpu"] for p, v in procs.items()}, now
    for p in [p for p in mem_cache if p not in procs]:
        del mem_cache[p]
    mi = {k: int(v.split()[0]) * 1024 for k, v in (l.split(":", 1) for l in read("/proc/meminfo").splitlines())}
    count = {}
    for c in clients:
        count[c["pid"]] = count.get(c["pid"], 0) + 1
    out = [{"a": c["address"], "c": c["class"], "pid": c["pid"], "mon": c["monitor"], "ws": c["workspace"].get("id", 0),
            "wn": c["workspace"]["name"], "on": c["workspace"].get("id") in shown, "g": c["at"] + c["size"],
            "fl": c["floating"], "z": c["focusHistoryID"], "shared": count[c["pid"]], **apps.get(c["pid"], {})} for c in clients]
    print(json.dumps({"w": out, "total": mi["MemTotal"], "used": mi["MemTotal"] - mi["MemAvailable"], "primed": len(last) > 0}), flush=True)
    # the second round comes fast: the first has no CPU figures yet
    time.sleep(max(0.2, (0.35 if len(sys.argv) < 2 and not globals().get("warm") else 1) - (time.time() - began)))
    warm = True
