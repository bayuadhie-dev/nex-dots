#!/usr/bin/env python3
"""Which window does each playing sound belong to? (services/Faders.qml)
Prints {"w": [windows], "n": {pipewire node id: window pid}} once. Read-only."""
import json, subprocess


def out(*cmd):
    try:
        return json.loads(subprocess.run(cmd, capture_output=True, text=True, timeout=3).stdout)
    except Exception:
        return []


def parent(pid):
    try:
        with open(f"/proc/{pid}/stat") as f:
            return int(f.read().rsplit(")", 1)[1].split()[1])
    except (OSError, ValueError, IndexError):
        return 0


clients = [c for c in out("hyprctl", "clients", "-j") if c.get("mapped") and c.get("class")]
shown = {m["activeWorkspace"].get("id") for m in out("hyprctl", "monitors", "-j")}
pids = {c["pid"] for c in clients}
dump = out("pw-dump")
props = {o["id"]: (o.get("info") or {}).get("props") or {} for o in dump}
nodes = {}
for i, p in props.items():
    if p.get("media.class") != "Stream/Output/Audio":
        continue
    # the stream itself does not always say whose it is; its client does
    pid = p.get("application.process.id") or props.get(p.get("client.id"), {}).get("application.process.id") or 0
    pid = int(pid)
    # sound often comes from a helper process: climb to the one that owns a window
    while pid > 1 and pid not in pids:
        pid = parent(pid)
    if pid in pids:
        nodes[i] = pid
print(json.dumps({"n": nodes, "w": [{
    "a": c["address"], "c": c["class"], "pid": c["pid"], "mon": c["monitor"], "g": c["at"] + c["size"],
    "on": c["workspace"].get("id") in shown, "fl": c["floating"], "z": c["focusHistoryID"]} for c in clients]}))
