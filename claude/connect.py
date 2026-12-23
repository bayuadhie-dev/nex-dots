#!/usr/bin/env python3
"""Let the notch follow Claude Code: adds our hooks (and status line, if you have none) to ~/.claude/settings.json.

Hooks and a status line you already have stay as they are. The old file is kept as settings.json.before-nex.
"""
import json, os, shutil

here = os.path.dirname(os.path.abspath(__file__))
path = os.path.expanduser("~/.claude/settings.json")
settings = json.load(open(path)) if os.path.exists(path) else {}
hooks = settings.setdefault("hooks", {})
for event, word in {"PermissionRequest": "attention", "Notification": "notify", "UserPromptSubmit": "thinking", "PreToolUse": "working",
                    "Stop": "done", "PreCompact": "compact", "SessionStart": "start", "SessionEnd": "end"}.items():
    command = f"'{here}/event.sh' {word}"
    if not any(h.get("command") == command for group in hooks.get(event, []) for h in group.get("hooks", [])):
        hooks.setdefault(event, []).append({"hooks": [{"type": "command", "command": command, "timeout": 5, "async": True}]})
if "statusLine" not in settings:
    settings["statusLine"] = {"type": "command", "command": f"'{here}/statusline.sh'", "padding": 2}
elif "nex-dots" not in settings["statusLine"].get("command", ""):
    print("You have a status line already; the notch won't know your usage limits unless it runs claude/statusline.sh too.")
os.makedirs(os.path.dirname(path), exist_ok=True)
if os.path.exists(path) and not os.path.exists(path + ".before-nex"):
    shutil.copy2(path, path + ".before-nex")
with open(path + ".new", "w") as f:
    json.dump(settings, f, indent=2)
os.replace(path + ".new", path)
print("Claude Code is connected; sessions started from now on show up in the notch.")
