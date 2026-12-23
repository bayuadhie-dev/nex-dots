#!/usr/bin/env python3
"""Apps and what they use, one JSON line a second, for Metropolis (services/Metropolis.qml).

A process belongs to the highest ancestor that is not a shell, a terminal or the session itself, so
all of a browser is one app, and a program started in a terminal is its own.
Memory is what would come free if the app ended: resident minus shared pages, plus swap.
stdin: `end <key>` asks an app to end (SIGTERM to its first processes). `once` as argument: one line.
"""
import json, os, select, signal, sys, time

STOP = {"systemd", "init", "Hyprland", "start-hyprland", ".Hyprland-wrapp", "hyprland", "sddm", "sddm-helper", "greetd", "login", "sudo", "su",
        "sh", "bash", "zsh", "fish", "dash", "kitty", "kitten", "foot", "alacritty", "tmux: server", "tmux", "qs", "quickshell", "sshd", "sshd-session"}
# ending one of these takes the desktop down or cuts sound, network or logins
KEEP = {"systemd", "Hyprland", "start-hyprland", "hyprland", "qs", "quickshell", "(sd-pam)", "dbus-daemon", "dbus-broker", "dbus-broker-lau",
        "pipewire", "pipewire-pulse", "wireplumber", "Xwayland", "sddm", "greetd", "login", "gnome-keyring-d", "ssh-agent", "gpg-agent"}
PAGE = os.sysconf("SC_PAGE_SIZE")
TICK = os.sysconf("SC_CLK_TCK")
CORES = os.cpu_count() or 1
ME, MINE = os.getpid(), os.getuid()


def read(path):
    with open(path, "rb") as f:
        return f.read().decode("utf-8", "replace")


def processes():
    out = {}
    for d in os.listdir("/proc"):
        if not d.isdigit() or int(d) == ME:
            continue
        try:
            s = read(f"/proc/{d}/stat")
            a, b = s.index("("), s.rindex(")")
            f = s[b + 2:].split()
            if f[0] == "Z":
                continue
            m = read(f"/proc/{d}/statm").split()
            if m[1] == "0":
                continue            # a kernel thread
            out[int(d)] = {"name": s[a + 1:b], "up": int(f[1]), "cpu": int(f[11]) + int(f[12]), "start": int(f[19]),
                           "mem": max(0, int(m[1]) - int(m[2])) * PAGE, "uid": os.stat(f"/proc/{d}").st_uid,
                           "bad": int(read(f"/proc/{d}/oom_score")), "adj": int(read(f"/proc/{d}/oom_score_adj"))}
        except (OSError, ValueError, IndexError):
            pass
    return out


def full_name(pid, short):
    # the kernel cuts names at 15 letters
    if len(short) < 15:
        return short
    try:
        long = os.path.basename(read(f"/proc/{pid}/cmdline").split("\0")[0].split(" ")[0])
        return long if long.startswith(short) else short
    except OSError:
        return short


def swapped(pid):
    try:
        for line in read(f"/proc/{pid}/status").splitlines():
            if line.startswith("VmSwap:"):
                return int(line.split()[1]) * 1024
    except (OSError, ValueError):
        pass
    return 0


def group(ps):
    apps = {}
    for pid, p in ps.items():
        top, q = pid, pid
        while ps[q]["name"] not in STOP and ps[q]["up"] in ps and ps[ps[q]["up"]]["name"] not in STOP:
            q = top = ps[q]["up"]
        name = ps[top]["name"]
        own = ps[top]["uid"] == MINE
        key = name if own else name + "@system"
        a = apps.setdefault(key, {"key": key, "name": name, "own": own, "mem": 0, "cpu": 0.0, "pids": [], "tops": set(), "above": set()})
        a["pids"].append(pid)
        a["mem"] += p["mem"] + p["swap"]
        a["tops"].add(top)
        q = ps[top]["up"]
        while q in ps and ps[q]["name"] not in ("systemd", "Hyprland"):
            a["above"].add(q)
            q = ps[q]["up"]
    return apps


def memory():
    m = {l.split(":")[0]: int(l.split()[1]) * 1024 for l in read("/proc/meminfo").splitlines()}
    return {"total": m["MemTotal"], "free": m["MemAvailable"], "swap": m["SwapTotal"], "swapFree": m["SwapFree"]}


def main():
    old, before, apps, ps, rest = {}, 0.0, {}, {}, b""
    wait = 0.25
    while True:
        ps, now = processes(), time.monotonic()
        some_swap = memory()
        some_swap = some_swap["swap"] > some_swap["swapFree"]
        for pid, p in ps.items():
            p["swap"] = swapped(pid) if some_swap else 0
        apps = group(ps)
        span = max(0.05, now - before) * TICK
        for a in apps.values():
            for pid in a["pids"]:
                o = old.get(pid)
                if o and o["start"] == ps[pid]["start"]:
                    a["cpu"] += (ps[pid]["cpu"] - o["cpu"]) / span      # 1 = one core
        # what the kernel picks when memory runs out: the highest oom_score (-1000 is never picked)
        first = max((p for p in ps if ps[p]["adj"] > -1000), key=lambda p: ps[p]["bad"], default=None)
        if old or "once" in sys.argv:
            print(json.dumps({"mem": memory(), "cores": CORES, "apps": [
                {"key": a["key"], "name": full_name(min(a["tops"]), a["name"]), "mem": a["mem"], "cpu": round(a["cpu"], 4), "count": len(a["pids"]), "first": first in a["pids"],
                 "firstMem": ps[first]["mem"] if first in a["pids"] else 0, "pids": a["pids"], "above": sorted(a["above"]),
                 "canEnd": a["own"] and a["name"] not in KEEP}
                for a in sorted(apps.values(), key=lambda a: -a["mem"])]}), flush=True)
            if "once" in sys.argv:
                return
        old, before = ps, now
        end = now + wait
        wait = 1.0
        while (left := end - time.monotonic()) > 0:
            if not select.select([0], [], [], left)[0]:
                break
            got = os.read(0, 4096)
            if not got:
                return
            rest += got
            while b"\n" in rest:
                line, rest = rest.split(b"\n", 1)
                word, _, key = line.decode("utf-8", "replace").partition(" ")
                a = apps.get(key)
                if word != "end" or not a or not a["own"] or a["name"] in KEEP:
                    continue
                for pid in a["tops"]:
                    try:            # still the same process, not a new one with its number
                        s = read(f"/proc/{pid}/stat")
                        if int(s[s.rindex(")") + 2:].split()[19]) == ps[pid]["start"]:
                            os.kill(pid, signal.SIGTERM)
                    except (OSError, ValueError, IndexError):
                        pass


if __name__ == "__main__":          # nexus.py uses the functions above
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        pass
