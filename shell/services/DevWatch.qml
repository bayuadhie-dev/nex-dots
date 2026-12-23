pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Working state of whatever project is in front of you. The repo isn't
// configured or guessed: it follows the directory the live Claude Code
// session is working in (see ClaudeWatch.cwd), which is the same project
// you're looking at.
//
// Three separate loops, because their costs differ by orders of magnitude:
// git is local and cheap, listening ports need a syscall sweep, and CI is a
// network round trip.
Singleton {
    id: root

    readonly property string dir: ClaudeWatch.cwd
    readonly property bool tracked: repo !== ""

    // git
    property string repo: ""
    property string branch: ""
    property int dirty: 0
    property int ahead: 0
    property int behind: 0

    // ci — "" when unknown or not a GitHub repo
    property string ciStatus: ""
    property string ciName: ""

    // listening dev ports: [{ port, process }]
    property var ports: []

    readonly property string ciIcon: {
        switch (ciStatus) {
        case "success": return "check_circle";
        case "failure": return "cancel";
        case "in_progress": case "queued": return "pending";
        default: return "remove_circle_outline";
        }
    }

    function refresh() {
        if (dir !== "") gitProc.running = true;
        portProc.running = true;
    }

    function refreshCi() {
        if (dir !== "") ciProc.running = true;
    }

    onDirChanged: {
        // New project: clear rather than show the old one's numbers.
        repo = ""; branch = ""; dirty = 0; ahead = 0; behind = 0;
        ciStatus = ""; ciName = "";
        refresh();
        refreshCi();
    }

    Process {
        id: gitProc
        command: ["sh", "-c", `
            d="$1"
            git -C "$d" rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0
            top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)
            echo "repo=$(basename "$top")"
            echo "branch=$(git -C "$d" branch --show-current 2>/dev/null)"
            echo "dirty=$(git -C "$d" status --porcelain 2>/dev/null | wc -l)"
            # Only meaningful when the branch actually tracks a remote.
            counts=$(git -C "$d" rev-list --left-right --count @{u}...HEAD 2>/dev/null)
            if [ -n "$counts" ]; then
                echo "behind=$(echo "$counts" | cut -f1)"
                echo "ahead=$(echo "$counts" | cut -f2)"
            fi
        `, "sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                let repo = "", branch = "", dirty = 0, ahead = 0, behind = 0;
                for (const line of text.split("\n")) {
                    const eq = line.indexOf("=");
                    if (eq < 0) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1).trim();
                    if (k === "repo") repo = v;
                    else if (k === "branch") branch = v;
                    else if (k === "dirty") dirty = Number(v) || 0;
                    else if (k === "ahead") ahead = Number(v) || 0;
                    else if (k === "behind") behind = Number(v) || 0;
                }
                root.repo = repo;
                root.branch = branch;
                root.dirty = dirty;
                root.ahead = ahead;
                root.behind = behind;
            }
        }
    }

    Process {
        id: ciProc
        command: ["sh", "-c", `
            d="$1"
            command -v gh >/dev/null 2>&1 || exit 0
            cd "$d" 2>/dev/null || exit 0
            gh run list -L 1 --json status,conclusion,workflowName 2>/dev/null \\
                | jq -r '.[0] | "status=" + (if .status == "completed" then (.conclusion // "") else .status end) + "\\nname=" + (.workflowName // "")' 2>/dev/null
        `, "sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                let status = "", name = "";
                for (const line of text.split("\n")) {
                    const eq = line.indexOf("=");
                    if (eq < 0) continue;
                    const k = line.slice(0, eq);
                    const v = line.slice(eq + 1).trim();
                    if (k === "status") status = v;
                    else if (k === "name") name = v;
                }
                root.ciStatus = status;
                root.ciName = name;
            }
        }
    }

    Process {
        id: portProc
        command: ["sh", "-c", `
            ss -tlnpH 2>/dev/null | awk '
            {
                split($4, a, ":"); p = a[length(a)]
                if (p < 1024 || p > 65535) next
                name = ""
                if (match($0, /users:\\(\\("[^"]+"/)) {
                    name = substr($0, RSTART + 9, RLENGTH - 10)
                }
                if (!(p in seen)) { seen[p] = 1; print p "\\t" name }
            }' | sort -n | head -8
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                root.ports = text.split("\n")
                    .filter(l => l.trim() !== "")
                    .map(l => {
                        const parts = l.split("\t");
                        return { port: parts[0], process: parts[1] ?? "" };
                    });
            }
        }
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    // CI hits the network, so it gets its own slow loop.
    Timer {
        interval: 120000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshCi()
    }
}
