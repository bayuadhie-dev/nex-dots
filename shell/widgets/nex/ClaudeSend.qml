pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// "Send to Claude": get a screenshot, the highlighted text or some files into a
// Claude Code session without hunting for windows or saving files by hand.
//
//   SUPER+SHIFT+A  screenshot an area      SUPER+SHIFT+X  highlighted text
//   SUPER+SHIFT+F  pick recent files       Shelf (notch)  "To Claude" button
//   IPC: qs -c nex ipc call claude screenshot|text|files|file <path>
//
// Sessions are the kitty windows with a `claude` process inside. Delivery:
// focus that window and paste through kitty (one bracketed paste, so multi-line
// text stays one block). Screenshots and files go in as paths, which Claude
// Code turns into attachments ([Image #1] for pictures).
Singleton {
    id: root

    property bool open: false
    property string screenName: ""
    property string kind: ""            // "image" | "text" | "files" | "pick"
    property string text: ""
    property var files: []
    property var sessions: []           // { address, title, cwd, project, workspace }
    property var recent: []             // for "pick": { path, when }
    property string lastTarget: ""      // address of the last session used
    property bool submit: false         // also press Enter after pasting

    readonly property string shotDir: Quickshell.env("HOME") + "/Pictures/Screenshots/Claude"

    function show(k) {
        kind = k;
        screenName = Hyprland.focusedMonitor?.name ?? "";
        scan.running = true;
        open = true;
    }
    function close() { open = false; }
    function tell(title, body) {
        Quickshell.execDetached(["notify-send", "-a", "nex", "-i", "dialog-information", "-t", "2500", title, body ?? ""]);
    }

    // ── payloads ──────────────────────────────────────────────────────────
    function screenshot() {
        if (open) close();
        shot.running = true;
    }
    function selection() {
        sel.running = true;
    }
    function sendFiles(paths) {
        files = paths.filter(p => p && p !== "");
        if (files.length === 0) return;
        text = "";
        show("files");
    }
    function pickFiles() {
        files = [];
        recentProc.running = true;
        show("pick");
    }

    Process {
        id: shot
        // Snipping-tool style: freeze the screen first (so nothing that pops up
        // while you choose, like a notification, ends up in the picture), dim
        // everything outside the selection, blue frame with its size, crop.
        // slurp gets </dev/null: with a pipe on stdin it waits to read boxes from it
        // forever (that was the "nothing happens").
        command: ["sh", "-c",
            'mkdir -p "$1" || exit 1; f="$1/$(date +%Y-%m-%d_%H-%M-%S).png"; full=$(mktemp --suffix=.png); '
            + 'grim "$full" || { rm -f "$full"; exit 1; }; '
            + 'g=$(slurp -d -b "#00000088" -c "#ffffffff" -s "#ffffff14" -w 2 -B "#00000000" -F "DM Sans" </dev/null) || { rm -f "$full"; exit 0; }; '
            + 'xy=${g%% *}; wh=${g#* }; '
            + 'magick "$full" -crop "${wh}+${xy%,*}+${xy#*,}" +repage "$f" && echo "$f"; rm -f "$full"',
            "sh", root.shotDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = this.text.trim();
                if (f === "") { root.tell("Screenshot dibatalkan", "Tidak ada area yang dipilih"); return; }
                root.files = [f];
                root.text = "";
                root.show("image");
            }
        }
    }

    Process {
        id: sel
        // what is highlighted right now (primary selection), else the clipboard
        command: ["sh", "-c", "t=$(wl-paste --primary --no-newline --type text 2>/dev/null); [ -n \"$t\" ] || t=$(wl-paste --no-newline --type text 2>/dev/null); printf %s \"$t\""]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = this.text;
                if (t.trim() === "") { root.tell("Tidak ada teks", "Highlight teks dulu (atau salin), lalu Super+Shift+X"); return; }
                root.text = t;
                root.files = [];
                root.show("text");
            }
        }
    }

    Process {
        id: recentProc
        command: ["python3", "-c", "import sys,os,re,urllib.parse,json,html\np=os.path.expanduser('~/.local/share/recently-used.xbel')\ntry: t=open(p,encoding='utf-8').read()\nexcept Exception: print('[]'); sys.exit()\nout=[]\nfor m in re.finditer(r'<bookmark href=\"([^\"]+)\"[^>]*?modified=\"([^\"]+)\"',t):\n  u=html.unescape(m.group(1))\n  if not u.startswith('file://'): continue\n  f=urllib.parse.unquote(u[7:])\n  if os.path.isfile(f): out.append((m.group(2),f))\nd=os.path.expanduser('~/Pictures/Screenshots')\nfor root_,_,fs in os.walk(d):\n  for n in fs:\n    f=os.path.join(root_,n)\n    import datetime\n    out.append((datetime.datetime.utcfromtimestamp(os.path.getmtime(f)).strftime('%Y-%m-%dT%H:%M:%SZ'),f))\nout.sort(reverse=True)\nseen=[];paths=set()\nfor d_,f in out:\n  if f in paths: continue\n  paths.add(f); seen.append({'path':f,'when':d_})\n  if len(seen)>=12: break\nprint(json.dumps(seen))"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.recent = JSON.parse(this.text); } catch (e) { root.recent = []; } }
        }
    }

    // ── Claude Code sessions ──────────────────────────────────────────────
    Process {
        id: scan
        command: ["python3", "-c", "import json,os,subprocess\ncl=json.loads(subprocess.run(['hyprctl','clients','-j'],capture_output=True,text=True).stdout or '[]')\nkids={}\nfor p in os.listdir('/proc'):\n  if not p.isdigit(): continue\n  try:\n    st=open('/proc/%s/stat'%p).read(); pp=int(st[st.rfind(')')+2:].split()[1]); kids.setdefault(pp,[]).append(int(p))\n  except Exception: pass\ndef comm(p):\n  try: return open('/proc/%d/comm'%p).read().strip()\n  except Exception: return ''\ndef find(p,depth=0):\n  if depth>6: return None\n  for c in kids.get(p,[]):\n    if comm(c)=='claude': return c\n    r=find(c,depth+1)\n    if r: return r\n  return None\nout=[]\nfor c in cl:\n  if c.get('class','').lower() not in ('kitty','com.mitchellh.ghostty','alacritty','foot'): continue\n  cp=find(c['pid'])\n  if not cp: continue\n  try: cwd=os.readlink('/proc/%d/cwd'%cp)\n  except Exception: cwd=''\n  out.append({'address':c['address'],'title':c['title'],'cwd':cwd,'project':os.path.basename(cwd) or cwd,'workspace':c['workspace']['name'],'focus':c['focusHistoryID']})\nout.sort(key=lambda s:s['focus'])\nprint(json.dumps(out))"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try { list = JSON.parse(this.text); } catch (e) { list = []; }
                root.sessions = list;
            }
        }
    }

    function quote(p) {
        return /[\s'"()&;]/.test(p) ? "'" + p.replace(/'/g, "'\\''") + "'" : p;
    }
    function payload() {
        if (kind === "text") return text;
        return files.map(quote).join(" ") + " ";
    }

    // Focus the session, paste, optionally add a note and press Enter
    function send(address, note) {
        const body = payload();
        if (!address || body.trim() === "") return;
        lastTarget = address;
        close();
        // ydotool, not wtype: wtype's fresh virtual keyboard drops its first keys
        Quickshell.execDetached(["sh", "-c",
            'export YDOTOOL_SOCKET="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/.ydotool_socket"; '
            + 'hyprctl dispatch "hl.dsp.focus({ window = \\"address:$1\\" })" >/dev/null; '
            + 'printf %s "$2" | wl-copy; sleep 0.3; '
            + 'ydotool key 29:1 42:1 47:1 47:0 42:0 29:0 >/dev/null; sleep 0.2; '        // Ctrl+Shift+V (kitty paste)
            + 'if [ -n "$3" ]; then ydotool type -- " $3" >/dev/null; sleep 0.05; fi; '
            + 'if [ "$4" = 1 ]; then ydotool key 28:1 28:0 >/dev/null; fi',
            "sh", address, body, note ?? "", submit ? "1" : "0"]);
    }

    IpcHandler {
        target: "claude"
        function screenshot(): void { root.screenshot(); }
        function text(): void { root.selection(); }
        function files(): void { root.pickFiles(); }
        function file(path: string): void { root.sendFiles([path]); }
        function close(): void { root.close(); }
        // send what the open picker holds to a window address (scripting/testing)
        function sendTo(address: string, note: string): void { root.send(address, note); }
    }
}
