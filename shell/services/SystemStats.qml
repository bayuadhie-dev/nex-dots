pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Load, heat and traffic of the machine. Runs only while someone looks: whoever shows
// numbers does `SystemStats.users++` and takes it back when done.
Singleton {
    id: root

    property int users: 0
    property int interval: 1000
    readonly property bool on: users > 0
    readonly property int historyLength: 60

    property real cpu: 0                        // all shares 0..1
    property var coreUsage: []
    property var cpuHistory: []
    property real cpuTemp: 0
    property real nvmeTemp: 0
    property int cpuFanRpm: 0
    property int gpuFanRpm: 0
    property real memUsed: 0                    // bytes
    property real memTotal: 1
    readonly property real mem: memUsed / memTotal
    property real swapUsed: 0
    property real swapTotal: 0
    property real diskUsed: 0
    property real diskTotal: 1
    readonly property real disk: diskUsed / diskTotal
    property real netDown: 0                    // bytes a second
    property real netUp: 0

    readonly property string cpuName: (/model name\s*:\s*(.+)/.exec(info.text())?.[1] ?? "Processor").replace(/\((R|TM)\)|CPU|\d+(st|nd|rd|th) Gen|@.*$/g, "").replace(/\s+/g, " ").trim()
    FileView { id: info; path: "/proc/cpuinfo"; blockLoading: true }

    // ── graphics: the big card when it is awake, the built-in one otherwise ──
    property string intelName: ""
    property string intelDir: ""
    property string nvidiaName: ""
    property string nvidiaDir: ""
    property bool nvidiaAwake: false
    property real intelLoad: 0
    property real nvidiaLoad: 0
    property int gpuMhz: 0
    property int nvidiaMhz: 0
    property real nvidiaTemp: 0
    property real nvidiaMemUsed: 0              // MiB
    property real nvidiaMemTotal: 0
    readonly property bool useNvidia: nvidiaDir !== "" && nvidiaAwake
    readonly property real gpuLoad: useNvidia ? nvidiaLoad : intelLoad
    readonly property string activeGpuName: useNvidia ? nvidiaName : intelName || nvidiaName

    onOnChanged: if (on) { was = {}; look(); second.restart(); space.running = true; }
    Timer { interval: root.interval; repeat: true; running: root.on; onTriggered: root.look() }
    Timer { id: second; interval: 250; onTriggered: if (root.on) root.look() }       // loads are differences: don't show zero for a whole second
    Timer { interval: 60000; repeat: true; running: root.on; onTriggered: space.running = true }

    property var was: ({})
    function look() {
        const now = Date.now(), next = { at: now }, dt = was.at ? (now - was.at) / 1000 : 0;

        // processor: "cpu user nice system idle iowait …"
        next.cores = read(stat).split("\n").filter(l => l.startsWith("cpu")).map(l => {
            const n = l.trim().split(/\s+/).slice(1, 9).map(Number);
            return [n.reduce((a, b) => a + b, 0), n[3] + n[4]];
        });
        if (was.cores?.length === next.cores.length) {
            const busy = next.cores.map((c, i) => { const all = c[0] - was.cores[i][0]; return all > 0 ? 1 - (c[1] - was.cores[i][1]) / all : 0; });
            cpu = busy[0];
            coreUsage = busy.slice(1);
            cpuHistory = cpuHistory.concat(cpu).slice(-historyLength);
        }

        const m = {};
        for (const l of read(meminfo).split("\n")) { const p = l.split(/:\s*/); if (p.length === 2) m[p[0]] = parseInt(p[1]) * 1024; }
        memTotal = m.MemTotal || 1; memUsed = memTotal - (m.MemAvailable || 0);
        swapTotal = m.SwapTotal || 0; swapUsed = swapTotal - (m.SwapFree || 0);

        // traffic over real hardware only: a tunnel or bridge would count it twice
        next.rx = 0; next.tx = 0;
        for (const l of read(net).split("\n")) {
            const p = l.trim().split(/[:\s]+/);
            if (/^(en|eth|wl|ww|us)/.test(p[0])) { next.rx += Number(p[1]); next.tx += Number(p[9]); }
        }
        if (dt > 0) { netDown = Math.max(0, next.rx - was.rx) / dt; netUp = Math.max(0, next.tx - was.tx) / dt; }

        cpuTemp = number(heat) / 1000; nvmeTemp = number(nvme) / 1000;
        cpuFanRpm = number(fan1); gpuFanRpm = number(fan2);
        if (intelDir !== "") {
            gpuMhz = number(clock);
            next.rc6 = number(rest);            // ms asleep: whatever is not sleep is work
            if (dt > 0 && next.rc6 > 0) intelLoad = Math.max(0, Math.min(1, 1 - (next.rc6 - was.rc6) / (now - was.at)));
        }
        if (nvidiaDir !== "") nvidiaAwake = read(awake).trim() === "active";
        was = next;
    }
    function read(f) { if (f.path == "") return ""; f.reload(); return f.text(); }
    function number(f) { return parseInt(read(f)) || 0; }

    component Now: FileView { blockAllReads: true; printErrors: false }
    Now { id: stat; path: "/proc/stat" }
    Now { id: meminfo; path: "/proc/meminfo" }
    Now { id: net; path: "/proc/net/dev" }
    Now { id: heat }
    Now { id: nvme }
    Now { id: fan1 }
    Now { id: fan2 }
    Now { id: clock; path: root.intelDir && root.intelDir + "/gt_cur_freq_mhz" }
    Now { id: rest; path: root.intelDir && root.intelDir + "/power/rc6_residency_ms" }
    Now { id: awake; path: root.nvidiaDir && root.nvidiaDir + "/device/power/runtime_status" }

    // Asking nvidia-smi wakes the card, so it is only asked while something else keeps it awake
    Process {
        running: root.on && root.useNvidia
        command: ["setpriv", "--pdeathsig", "TERM", "nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu,clocks.gr,memory.used,memory.total", "--format=csv,noheader,nounits", "-lms", String(root.interval)]
        stdout: SplitParser {
            onRead: line => {
                const n = line.split(",").map(Number);
                if (n.length < 5 || isNaN(n[1])) return;
                root.nvidiaLoad = n[0] / 100; root.nvidiaTemp = n[1]; root.nvidiaMhz = n[2]; root.nvidiaMemUsed = n[3]; root.nvidiaMemTotal = n[4];
            }
        }
    }
    Process {
        id: space
        command: ["stat", "-f", "-c", "%S %b %a", "/"]
        stdout: StdioCollector { onStreamFinished: { const n = text.trim().split(" ").map(Number); if (n[1] > 0) { root.diskTotal = n[0] * n[1]; root.diskUsed = n[0] * (n[1] - n[2]); } } }
    }

    // Where this machine keeps its sensors and cards
    Process {
        running: true
        command: ["python3", "-c", `
import glob, json, os, re, subprocess
def rd(p):
    try: return open(p).read().strip()
    except OSError: return ""
o = {}
for h in glob.glob("/sys/class/hwmon/hwmon*"):
    n = rd(h + "/name")
    if n in ("coretemp", "k10temp", "zenpower"): o["heat"] = h + "/temp1_input"
    if n == "nvme": o.setdefault("nvme", h + "/temp1_input")
    for i in "12":
        if n != "acpi_fan" and os.path.exists(h + "/fan%s_input" % i): o.setdefault("fan" + i, h + "/fan%s_input" % i)
for c in sorted(glob.glob("/sys/class/drm/card[0-9]")):
    d = os.path.basename(os.path.realpath(c + "/device/driver"))
    try: t = subprocess.run(["lspci", "-s", os.path.basename(os.path.realpath(c + "/device"))], capture_output=True, text=True).stdout
    except OSError: t = ""
    t = t.split(": ", 1)[-1].strip()
    b = re.findall(r"\\[([^\\]]+)\\]", t)
    t = re.sub(r"\\(rev.*|Corporation|Integrated Graphics Controller", "", b[-1] if b else t).strip()
    if d in ("i915", "xe"): o["intel"] = [c, t]
    if d == "nvidia": o["nvidia"] = [c, t]
print(json.dumps(o))`]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = Settings.parse(text, {});
                heat.path = o.heat ?? ""; nvme.path = o.nvme ?? ""; fan1.path = o.fan1 ?? ""; fan2.path = o.fan2 ?? "";
                if (o.intel) { root.intelDir = o.intel[0]; root.intelName = o.intel[1]; }
                if (o.nvidia) { root.nvidiaDir = o.nvidia[0]; root.nvidiaName = o.nvidia[1]; }
            }
        }
    }
}
