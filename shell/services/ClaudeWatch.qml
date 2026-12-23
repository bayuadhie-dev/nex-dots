pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Live Claude Code session monitor — the heartbeat behind the notch, the
// same job Coucou used to do. Reads nothing private: just how many `claude`
// processes are running, and the mtime/last-event-type of the most recently
// touched session transcript.
Singleton {
    id: root

    property int procs: 0
    property string project: ""
    property int age: 0
    property string last: ""
    property string cwd: ""
    property string tool: ""
    property string task: ""

    // Real quota, not an estimate: Claude Code hands these out to the
    // statusline command, which caches them for us (claude/statusline.sh).
    // Same numbers the in-session /usage view shows.
    property int fiveHour: 0
    property int sevenDay: 0
    property real fiveHourResets: 0
    property real sevenDayResets: 0
    property int contextPercent: 0
    property real windowCost: 0
    property bool usageKnown: false
    // Which source the figures above came from, and the plan name — the
    // statusline never reported one.
    property string usageFrom: ""
    property string plan: ""

    // The agent reports the tier and the subscription together, as
    // "Max \u00b7 Max 5x". The second half already carries the tier and adds
    // which one of it you are on, so the first half is pure repetition.
    readonly property string planShort: {
        if (plan === "") return "";
        const parts = plan.split("\u00b7").map(x => x.trim()).filter(x => x !== "");
        return parts.length > 1 ? parts[parts.length - 1] : parts[0];
    }

    // ---- where the quota comes from ------------------------------------
    //
    // Two sources, and the better one is not the one this started with.
    //
    // The statusline cache is only written while a Claude Code session is
    // drawing its status line, so it is silent whenever none is open, and
    // every session writes the same file. The PhoneBox agent reads the
    // quota directly and keeps doing it with no session running — so it is
    // live, it cannot race itself, and it knows the plan and the real reset
    // times as well.
    //
    // It is preferred when it answers and ignored when it does not, so
    // nothing here depends on PhoneBox being installed.
    property var pbQuota: null
    property var cacheQuota: null

    function applyUsage() {
        const q = pbQuota ?? cacheQuota;
        if (!q) {
            usageKnown = false;
            usageFrom = "";
            return;
        }
        // Set first: consumers react to the figures below changing, and
        // they need to know the figures are real by then.
        usageKnown = q.fiveHour !== null && q.fiveHour !== undefined;
        usageFrom = q.from;
        plan = q.plan ?? "";
        fiveHour = Math.round(q.fiveHour ?? 0);
        sevenDay = Math.round(q.sevenDay ?? 0);
        fiveHourResets = q.fiveHourResets ?? 0;
        sevenDayResets = q.sevenDayResets ?? 0;
        if (q.context !== undefined) contextPercent = Math.round(q.context);
        if (q.cost !== undefined) windowCost = q.cost;
    }

    function readPhoneBox() {
        const req = new XMLHttpRequest();
        req.onreadystatechange = () => {
            if (req.readyState !== XMLHttpRequest.DONE) return;
            if (req.status !== 200) {
                // Not running, or not reachable. Fall back silently.
                if (root.pbQuota !== null) {
                    root.pbQuota = null;
                    root.applyUsage();
                }
                return;
            }
            try {
                const d = JSON.parse(req.responseText);
                const p = (d.providers ?? []).find(x => x.id === "claude");
                if (!p) throw new Error("no claude provider");

                // Matched on the window length rather than the label, so a
                // wording change upstream does not silently blank the ring.
                const limits = p.limits ?? [];
                const five = limits.find(l => l.windowSec === 18000);
                // Several weekly limits are reported (the plan's own, and
                // one per model). The plan's is the one the ring means.
                const week = limits.find(l => l.windowSec === 604800
                    && !(l.label ?? "").includes("\u00b7"));

                root.pbQuota = {
                    from: "phonebox",
                    plan: p.plan ?? "",
                    fiveHour: five ? five.percent : null,
                    sevenDay: week ? week.percent : 0,
                    // The agent answers in milliseconds; everything here
                    // counts in seconds.
                    fiveHourResets: five?.resetsAt ? five.resetsAt / 1000 : 0,
                    sevenDayResets: week?.resetsAt ? week.resetsAt / 1000 : 0
                };
            } catch (e) {
                root.pbQuota = null;
            }
            root.applyUsage();
        };
        req.open("GET", "http://127.0.0.1:8765/api/quotas");
        req.send();
    }

    Timer {
        // Quotas move slowly; this only has to beat the five-hour window.
        interval: 20000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.readPhoneBox()
    }

    readonly property real usage: Math.max(0, Math.min(1, fiveHour / 100))
    readonly property int usagePercent: fiveHour

    function resetsIn(epoch) {
        if (!epoch) return "";
        const mins = Math.round((epoch - Date.now() / 1000) / 60);
        if (mins <= 0) return "now";
        if (mins < 60) return mins + "m";
        const h = Math.floor(mins / 60);
        return h + "h " + (mins % 60) + "m";
    }

    // Reset clocks, formatted like the rest of the shell (follows the
    // 12h/24h clock setting). Same instants /usage prints.
    readonly property bool use24h: Settings.clock.use24h

    // /usage prints the window's last minute (12:59) rather than the reset
    // instant (13:00) — match it so the two readouts agree.
    readonly property string fiveHourResetText: fiveHourResets
        ? Qt.formatDateTime(new Date((fiveHourResets - 60) * 1000), use24h ? "HH:mm" : "h:mm AP")
        : ""

    readonly property string sevenDayResetText: sevenDayResets
        ? Qt.formatDateTime(new Date((sevenDayResets - 60) * 1000), use24h ? "MMM d, HH:mm" : "MMM d, h:mm AP")
        : ""

    // "off" | "working" | "waiting" | "idle"
    // ---- what the hooks say ---------------------------------------------
    //
    // The transcript poll is a guess, and with several sessions open it is
    // a bad one: it reads whichever file was touched last, so a session
    // that just finished speaks for every session that is still working.
    // Claude Code's own hooks are pushed and unambiguous, so they win.
    // See ~/.claude/settings.json and claude/event.sh.

    property string hookEvent: ""
    property real hookAt: 0
    property string hookTool: ""
    property real nowSec: 0

    readonly property string hookState: {
        if (hookEvent === "" || hookEvent === "end") return "";
        const old = nowSec - hookAt;
        switch (hookEvent) {
        // A prompt is answered, not aged out — but it still gets a cap.
        // Nothing follows it if you close that session instead, and a
        // notch permanently crying for permission is worse than one that
        // forgets. Ten minutes is long past having noticed.
        case "attention": return old < 600 ? "attention" : "";
        // Notification covers more than permission: the idle "waiting for
        // your input" one fires here too. That is your turn, not a block.
        case "notify": return old < 180 ? "waiting" : "";
        // A turn ends with Stop, which is reliable — so working does not
        // need a short fuse. Three minutes was far too short: a single
        // tool call can run ten, and when it expired mid-turn the state
        // fell back to the transcript, which then called a busy session
        // idle. The long cap is only a backstop for a session that dies
        // without ever firing Stop.
        case "working": case "thinking": return old < 1800 ? "working" : "";
        case "compact": return old < 12 ? "working" : "";
        case "done": return old < 8 ? "waiting" : "";
        default: return "";
        }
    }

    FileView {
        path: Paths.cache + "/claude-event.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let e;
            try {
                e = JSON.parse(text());
            } catch (err) {
                return;
            }
            if (!e || !e.event) return;
            root.hookEvent = e.event;
            root.hookAt = e.at ?? 0;
            root.hookTool = e.tool ?? "";
            root.nowSec = Date.now() / 1000;
        }
        onLoadFailed: error => {}
    }

    readonly property string state: {
        if (procs <= 0) return "off";
        if (hookState !== "") return hookState;
        if (age < 6) return "working";
        if (last === "assistant" && age < 600) return "waiting";
        return "idle";
    }

    readonly property bool live: state === "working" || state === "waiting"
        || state === "attention"

    readonly property string label: {
        switch (state) {
        case "attention": return "Needs you";
        case "working": return project !== "" ? project : "Working";
        case "waiting": return "Your turn";
        case "idle": return project !== "" ? project : "Idle";
        default: return "Claude";
        }
    }

    readonly property string icon: {
        switch (state) {
        case "attention": return "pan_tool";
        case "working": return "autorenew";
        case "waiting": return "chat_bubble";
        case "idle": return "bedtime";
        default: return "smart_toy";
        }
    }

    // Icon for the tool Claude last reached for, so the notch can show the
    // kind of work rather than just "busy".
    readonly property string toolIcon: {
        switch (tool) {
        case "Bash": return "terminal";
        case "Read": return "description";
        case "Edit": case "Write": case "NotebookEdit": return "edit_document";
        case "Grep": case "Glob": return "search";
        case "WebFetch": case "WebSearch": return "travel_explore";
        case "Task": case "Agent": return "account_tree";
        case "TodoWrite": return "checklist";
        case "": return "";
        default: return "build";
        }
    }

    readonly property string activityText: {
        if (state === "off") return "No session running";
        if (state === "attention") return "Waiting on your permission";
        if (state === "waiting") return "Waiting for you";
        if (state === "idle") return "Idle";
        if (tool === "") return "Thinking…";
        return task !== "" ? tool + " · " + task : tool;
    }

    function refresh() {
        poll.running = true;
    }

    Process {
        id: poll
        command: ["sh", "-c", `
            procs=$(pgrep -af 'claude' 2>/dev/null | grep -v 'chrome-native-host' | grep -cv 'pgrep' || true)
            echo "procs=\${procs:-0}"
            f=$(ls -t "$HOME"/.claude/projects/*/*.jsonl 2>/dev/null | head -1)
            [ -n "$f" ] || exit 0
            dir=$(basename "$(dirname "$f")")
            name=\${dir##*-}
            # A session opened in $HOME itself slugs to the username — show
            # "home" rather than something that looks like a project name.
            [ "$name" = "$(id -un)" ] && name=home
            echo "project=$name"
            echo "age=$(( $(date +%s) - $(stat -c %Y "$f") ))"
            echo "last=$(tail -1 "$f" 2>/dev/null | jq -r '.type // ""' 2>/dev/null)"
            # Where that session is working — the Dev tab follows this rather
            # than guessing which repo you mean.
            echo "cwd=$(tail -1 "$f" 2>/dev/null | jq -r '.cwd // ""' 2>/dev/null)"
            # Most recent tool call, for "what is it doing right now".
            tac "$f" 2>/dev/null | head -40 | jq -rc '
                select(.type=="assistant")
                | .message.content[]?
                | select(.type=="tool_use")
                | [ .name,
                    ( .input.description
                      // (.input.file_path | if . then split("/")|last else null end)
                      // .input.pattern
                      // (.input.command | if . then split("\n")[0] else null end)
                      // "" )
                  ] | @tsv' 2>/dev/null | head -1 | {
                IFS=$(printf '\t') read -r name arg
                echo "tool=\${name:-}"
                echo "task=$(printf '%s' "\${arg:-}" | cut -c1-44)"
            }
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                let procs = 0, project = "", age = 0, last = "", tool = "", task = "", cwd = "";
                for (const line of text.split("\n")) {
                    const eq = line.indexOf("=");
                    if (eq < 0) continue;
                    const key = line.slice(0, eq);
                    const value = line.slice(eq + 1).trim();
                    if (key === "procs") procs = Number(value) || 0;
                    else if (key === "project") project = value;
                    else if (key === "age") age = Number(value) || 0;
                    else if (key === "last") last = value;
                    else if (key === "cwd") cwd = value;
                    else if (key === "tool") tool = value;
                    else if (key === "task") task = value;
                }
                root.procs = procs;
                root.project = project;
                root.age = age;
                root.last = last;
                root.cwd = cwd;
                root.tool = tool;
                root.task = task;
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            root.nowSec = Date.now() / 1000;
            root.refresh();
        }
    }

    // Written by the statusline command on every Claude Code render — the
    // only place the real quota numbers are exposed.
    FileView {
        path: Paths.cache + "/claude-usage.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.cacheQuota = {
                    from: "statusline",
                    fiveHour: d.five_hour ?? null,
                    sevenDay: d.seven_day ?? 0,
                    fiveHourResets: d.five_hour_resets ?? 0,
                    sevenDayResets: d.seven_day_resets ?? 0,
                    context: d.context ?? 0,
                    cost: d.cost ?? 0
                };
            } catch (e) {
                // A half-written cache is a missing reading, not a zero one.
                root.cacheQuota = null;
            }
            root.applyUsage();
        }
    }
}
