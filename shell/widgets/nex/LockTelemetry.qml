import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.theme

// Laptop telemetry for the lock screen (dot-pixel). Not a list: each reading is its own
// little instrument, scattered around the screen, each drawn its own way in dots —
//   CPU       a ring of dots, load in the middle            (right, top)
//   heat      three dot thermometers: CPU, GPU, NVMe        (beside the ring)
//   memory    a dot matrix, one cell per 1/80 of the RAM    (right, middle)
//   network   a dot histogram of the last 40 seconds        (right, bottom)
//   battery   a battery outline built of dots, filling up   (left, under the clock)
//   disk      a half dial of dots                            (left, lower)
//   cpu load  a dot trace of the last 30 s, swap under it    (left, bottom)
//   gpu       big load figure and dash bars: VRAM, clock, heat (right, middle)
//   weather   a dot-matrix sky and the temperature           (top centre)
//   system    chips: OS/kernel, power, light, sound, signal, missed (under the weather)
// Fills its parent; the middle column (you, the password) is left free.
// Wakes the SystemStats poller only while shown.
Item {
    id: root

    Component.onCompleted: SystemStats.users++
    Component.onDestruction: SystemStats.users--

    readonly property color ink: "white"
    readonly property color dim: Qt.rgba(1, 1, 1, 0.13)
    readonly property color hot: "#ff5f57"

    // files read straight from the system
    FileView { id: osRel; path: "/etc/os-release" }
    FileView { id: kRel; path: "/proc/sys/kernel/osrelease" }
    FileView { id: cycles; path: "/sys/class/power_supply/BAT1/cycle_count"; blockLoading: true }
    readonly property string osName: (osRel.text().match(/^NAME="?([^"\n]+)/m) ?? [, "Linux"])[1]
    readonly property string kernel: kRel.text().trim()
    // battery health: full charge now vs. as designed (read once; FileView gave empty
    // text for these sysfs files, and UPower's display device has no health)
    property real health: 0
    Process {
        running: true
        command: ["sh", "-c", "cd /sys/class/power_supply/BAT* 2>/dev/null && cat energy_full energy_full_design 2>/dev/null || cat charge_full charge_full_design"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split(/\s+/).map(Number);
                if (v.length >= 2 && v[1] > 0) root.health = v[0] / v[1];
            }
        }
    }
    readonly property int cycleCount: parseInt(cycles.text()) || 0

    function gib(b) { return (b / 1073741824).toFixed(1); }
    function speed(b) { return b >= 1e6 ? (b / 1e6).toFixed(1) + " MB/S" : Math.round(b / 1e3) + " KB/S"; }
    function hm(s) {
        if (!(s > 0)) return "";
        const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60);
        return h > 0 ? h + "H " + m + "M" : m + "M";
    }

    // ── CPU: ring of dots ─────────────────────────────────────────────
    Item {
        id: cpu
        anchors.right: parent.right
        anchors.rightMargin: 72
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.12
        width: 230; height: 230
        readonly property int n: 40
        readonly property real load: SystemStats.cpu
        Repeater {
            model: cpu.n
            Rectangle {
                required property int index
                readonly property real a: -Math.PI / 2 + index / cpu.n * Math.PI * 2
                readonly property bool lit: index < Math.round(cpu.load * cpu.n)
                width: lit ? 10 : 7; height: width; radius: width / 2
                x: cpu.width / 2 + Math.cos(a) * 100 - width / 2
                y: cpu.height / 2 + Math.sin(a) * 100 - height / 2
                color: lit ? root.ink : root.dim
                Behavior on width { NumberAnimation { duration: 250 } }
            }
        }
        // the cores: a small inner ring, one dot per core, bright = busy
        Repeater {
            model: SystemStats.coreUsage.length
            Rectangle {
                required property int index
                readonly property real a: -Math.PI / 2 + index / Math.max(1, SystemStats.coreUsage.length) * Math.PI * 2
                width: 5; height: 5; radius: 2.5
                x: cpu.width / 2 + Math.cos(a) * 78 - 2.5
                y: cpu.height / 2 + Math.sin(a) * 78 - 2.5
                color: Qt.rgba(1, 1, 1, 0.15 + 0.85 * (SystemStats.coreUsage[index] ?? 0))
            }
        }
        Column {
            anchors.centerIn: parent
            spacing: 2
            LLabel { anchors.horizontalCenter: parent.horizontalCenter; text: "CPU"; font.pixelSize: 10 }
            DotText { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(cpu.load * 100) + "%"; font.pixelSize: 44 }
            LLabel {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: SystemStats.cpuFanRpm > 0
                text: "FAN " + SystemStats.cpuFanRpm
                font.pixelSize: 9
            }
        }
    }

    // ── Heat: three dot thermometers ──────────────────────────────────
    Row {
        anchors.right: cpu.left
        anchors.rightMargin: 36
        anchors.verticalCenter: cpu.verticalCenter
        spacing: 22
        Repeater {
            model: [
                { k: "CPU", v: SystemStats.cpuTemp },
                { k: "GPU", v: SystemStats.useNvidia ? SystemStats.nvidiaTemp : 0 },
                { k: "SSD", v: SystemStats.nvmeTemp },
            ].filter(t => t.v > 0)
            Column {
                required property var modelData
                readonly property real frac: Math.max(0, Math.min(1, (modelData.v - 30) / 70))   // 30–100 °C
                readonly property bool burning: modelData.v >= 90
                spacing: 6
                DotText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Math.round(parent.modelData.v) + "°"
                    font.pixelSize: 22
                    color: parent.burning ? root.hot : root.ink
                }
                Column {
                    id: tube
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6
                    readonly property var col: parent
                    Repeater {
                        model: 12
                        Rectangle {
                            required property int index
                            readonly property bool lit: (11 - index) < Math.round(tube.col.frac * 12)
                            width: 7; height: 7; radius: 3.5
                            color: lit ? (tube.col.burning ? root.hot : root.ink) : root.dim
                        }
                    }
                }
                // the bulb
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 16; height: 16; radius: 8
                    color: parent.burning ? root.hot : root.ink
                }
                LLabel { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData.k; font.pixelSize: 9 }
            }
        }
    }

    // ── Memory: dot matrix ────────────────────────────────────────────
    Column {
        id: mem
        anchors.right: parent.right
        anchors.rightMargin: 72
        anchors.top: cpu.bottom
        anchors.topMargin: 56
        spacing: 10
        readonly property int cols: 20
        readonly property int rows: 4
        readonly property int used: Math.round(SystemStats.mem * cols * rows)
        Row {
            width: memGrid.width
            LLabel { text: "Memory"; anchors.bottom: parent.bottom; anchors.bottomMargin: 4 }
            Item { width: memGrid.width - memVal.width - 64; height: 1 }
            Row {
                id: memVal
                spacing: 4
                DotText { text: root.gib(SystemStats.memUsed); font.pixelSize: 28 }
                LLabel { text: "/ " + root.gib(SystemStats.memTotal) + " GB"; anchors.bottom: parent.bottom; anchors.bottomMargin: 5 }
            }
        }
        Grid {
            id: memGrid
            columns: mem.cols
            spacing: 6
            Repeater {
                model: mem.cols * mem.rows
                // filled column by column, like a bar that wraps
                Rectangle {
                    required property int index
                    readonly property int order: (index % mem.cols) * mem.rows + Math.floor(index / mem.cols)
                    width: 9; height: 9; radius: 1.5      // square dots: memory cells
                    color: order < mem.used ? root.ink : root.dim
                }
            }
        }
    }

    // ── Network: dot histogram ────────────────────────────────────────
    Item {
        id: net
        anchors.right: parent.right
        anchors.rightMargin: 72
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 120
        width: 300; height: 150
        property var hist: []
        readonly property int bars: 30
        readonly property int levels: 8
        readonly property real peak: Math.max(64e3, ...hist)
        Timer {
            interval: 1000; running: true; repeat: true; triggeredOnStart: true
            onTriggered: {
                const h = net.hist.slice(-(net.bars - 1));
                h.push(SystemStats.netDown);
                net.hist = h;
            }
        }
        Row {
            id: netHead
            width: parent.width
            LLabel {
                text: (Wifi.connected ? Wifi.ssid : Ethernet.connected ? "Ethernet" : "Offline")
                width: parent.width - netNow.width; elide: Text.ElideRight
                anchors.bottom: parent.bottom; anchors.bottomMargin: 4
            }
            Row {
                id: netNow
                spacing: 4
                DotText { text: "↓"; font.pixelSize: 24 }
                LLabel { text: root.speed(SystemStats.netDown); anchors.bottom: parent.bottom; anchors.bottomMargin: 4; color: root.ink }
            }
        }
        Row {
            anchors.bottom: netFoot.top
            anchors.bottomMargin: 8
            spacing: (net.width - net.bars * 6) / (net.bars - 1)
            Repeater {
                model: net.bars
                Column {
                    required property int index
                    readonly property real v: net.hist[index - (net.bars - net.hist.length)] ?? 0
                    readonly property int lit: v > 0 ? Math.max(1, Math.round(Math.sqrt(v / net.peak) * net.levels)) : 0
                    spacing: 3
                    Repeater {
                        model: net.levels
                        Rectangle {
                            required property int index
                            width: 6; height: 6; radius: 3
                            color: (net.levels - 1 - index) < parent.lit ? root.ink : root.dim
                        }
                    }
                }
            }
        }
        LLabel {
            id: netFoot
            anchors.bottom: parent.bottom
            text: "↑ " + root.speed(SystemStats.netUp) + "   ·   last 30 s"
            font.pixelSize: 9
        }
    }

    // ── Battery: an outline of dots, filling up ───────────────────────
    Item {
        id: bat
        visible: Battery.available
        anchors.left: parent.left
        anchors.leftMargin: 64
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.30
        width: 300; height: 170
        readonly property int cols: 16
        readonly property int rows: 5
        readonly property real watts: Math.abs(Battery.device?.changeRate ?? 0)
        Row {
            id: batHead
            spacing: 10
            DotText { text: Battery.percent + "%"; font.pixelSize: 40; color: Battery.low ? root.hot : root.ink }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                LLabel { text: "Battery"; color: root.ink }
                LLabel {
                    font.pixelSize: 9
                    text: (Battery.charging ? "Charging" + (Battery.timeToFull > 0 ? " · full in " + root.hm(Battery.timeToFull) : "")
                        : Battery.pluggedIn ? "Plugged in"
                        : Battery.timeToEmpty > 0 ? root.hm(Battery.timeToEmpty) + " left" : "On battery")
                        + (bat.watts > 0.1 ? " · " + bat.watts.toFixed(1) + " W" : "")
                }
            }
        }
        Row {
            anchors.top: batHead.bottom
            anchors.topMargin: 14
            spacing: 6
            Grid {
                columns: bat.cols
                spacing: 6
                Repeater {
                    model: bat.cols * bat.rows
                    Rectangle {
                        required property int index
                        readonly property int c: index % bat.cols
                        readonly property int r: Math.floor(index / bat.cols)
                        readonly property bool edge: r === 0 || r === bat.rows - 1 || c === 0 || c === bat.cols - 1
                        readonly property bool fill: !edge && (c - 1) < Math.round(Battery.level * (bat.cols - 2))
                        width: 8; height: 8; radius: 4
                        color: edge ? Qt.rgba(1, 1, 1, 0.55) : fill ? (Battery.low ? root.hot : root.ink) : root.dim
                        // charging: the front of the fill breathes
                        opacity: Battery.charging && fill && (c - 1) === Math.round(Battery.level * (bat.cols - 2)) - 1 ? breathe.v : 1
                    }
                }
            }
            // (the terminal nub)
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Repeater { model: 2; Rectangle { width: 8; height: 8; radius: 4; color: Qt.rgba(1, 1, 1, 0.55) } }
            }
        }
        // health: what the cells still hold against what they were built for
        Row {
            y: 150
            spacing: 10
            LLabel { text: "Health"; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
            Row {
                spacing: 4
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: 20
                    Rectangle {
                        required property int index
                        width: 4; height: 10; radius: 1
                        color: index < Math.round(root.health * 20) ? Qt.rgba(1, 1, 1, 0.8) : root.dim
                    }
                }
            }
            LLabel {
                text: Math.round(root.health * 100) + "%" + (root.cycleCount > 0 ? "  ·  " + root.cycleCount + " cycles" : "")
                font.pixelSize: 9; color: root.ink
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        QtObject {
            id: breathe
            property real v: 1
            property var anim: SequentialAnimation {
                running: Battery.charging; loops: Animation.Infinite
                NumberAnimation { target: breathe; property: "v"; to: 0.2; duration: 700 }
                NumberAnimation { target: breathe; property: "v"; to: 1; duration: 700 }
            }
        }
    }

    // ── Disk: a half dial of dots ─────────────────────────────────────
    Item {
        id: disk
        anchors.left: parent.left
        anchors.leftMargin: 64
        anchors.top: bat.bottom
        anchors.topMargin: 36
        width: 240; height: 150
        readonly property int n: 21
        Repeater {
            model: disk.n
            Rectangle {
                required property int index
                readonly property real a: Math.PI + index / (disk.n - 1) * Math.PI
                readonly property bool lit: index < Math.round(SystemStats.disk * disk.n)
                width: 9; height: 9; radius: 4.5
                x: disk.width / 2 + Math.cos(a) * 104 - 4.5
                y: 116 + Math.sin(a) * 104 - 4.5
                color: lit ? root.ink : root.dim
            }
        }
        // the needle: a short line of dots
        Repeater {
            model: 6
            Rectangle {
                required property int index
                readonly property real a: Math.PI + SystemStats.disk * Math.PI
                width: 5; height: 5; radius: 2.5
                x: disk.width / 2 + Math.cos(a) * (18 + index * 11) - 2.5
                y: 116 + Math.sin(a) * (18 + index * 11) - 2.5
                color: Qt.rgba(1, 1, 1, 0.35 + index * 0.1)
            }
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 96
            spacing: 2
            DotText { anchors.horizontalCenter: parent.horizontalCenter; text: root.gib(SystemStats.diskTotal - SystemStats.diskUsed); font.pixelSize: 26 }
            LLabel { anchors.horizontalCenter: parent.horizontalCenter; text: "Disk · GB free"; font.pixelSize: 9 }
        }
    }

    // ── CPU load trace + swap ─────────────────────────────────────────
    Item {
        id: trace
        anchors.left: parent.left
        anchors.leftMargin: 64
        anchors.top: disk.bottom
        anchors.topMargin: 30
        width: 300; height: 150
        readonly property var h: SystemStats.cpuHistory
        readonly property int n: 30
        readonly property real plotH: 80
        LLabel { id: traceHead; text: "CPU · last 30 s"; font.pixelSize: 9 }
        // faint grid of dots behind the trace
        Grid {
            y: 22
            columns: trace.n
            rows: 5
            columnSpacing: (trace.width - trace.n * 2) / (trace.n - 1)
            rowSpacing: (trace.plotH - 5 * 2) / 4
            Repeater { model: trace.n * 5; Rectangle { width: 2; height: 2; radius: 1; color: Qt.rgba(1, 1, 1, 0.12) } }
        }
        Repeater {
            model: trace.n
            Rectangle {
                required property int index
                readonly property real v: trace.h[index - (trace.n - trace.h.length)] ?? -1
                visible: v >= 0
                readonly property bool last: index === trace.n - 1
                width: last ? 10 : 6; height: width; radius: width / 2
                x: index * (trace.width - 6) / (trace.n - 1) + 3 - width / 2
                y: 22 + (1 - Math.max(0, Math.min(1, v))) * trace.plotH - height / 2
                color: root.ink
                opacity: 0.35 + 0.65 * index / trace.n
            }
        }
        // swap
        Row {
            y: 22 + trace.plotH + 22
            spacing: 10
            LLabel { text: "Swap"; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
            Row {
                spacing: 3
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: 30
                    Rectangle {
                        required property int index
                        width: 4; height: 4; radius: 2
                        color: SystemStats.swapTotal > 0 && index < Math.round(SystemStats.swapUsed / SystemStats.swapTotal * 30) ? root.ink : root.dim
                    }
                }
            }
            LLabel {
                text: SystemStats.swapTotal > 0 ? root.gib(SystemStats.swapUsed) + " / " + root.gib(SystemStats.swapTotal) + " GB" : "none"
                font.pixelSize: 9; color: root.ink
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // ── GPU: big figure and dash bars ─────────────────────────────────
    Item {
        id: gpu
        visible: SystemStats.activeGpuName !== ""
        anchors.right: parent.right
        anchors.rightMargin: 72
        anchors.top: mem.bottom
        anchors.topMargin: 50
        width: 300; height: 170
        readonly property bool nv: SystemStats.useNvidia
        readonly property var bars: [
            { k: "VRAM", f: nv && SystemStats.nvidiaMemTotal > 0 ? SystemStats.nvidiaMemUsed / SystemStats.nvidiaMemTotal : -1,
              v: nv && SystemStats.nvidiaMemTotal > 0 ? root.gib(SystemStats.nvidiaMemUsed) + "/" + root.gib(SystemStats.nvidiaMemTotal) + "G" : "" },
            { k: "CLOCK", f: (nv ? SystemStats.nvidiaMhz : SystemStats.gpuMhz) / 2100, v: (nv ? SystemStats.nvidiaMhz : SystemStats.gpuMhz) + " MHZ" },
            { k: "HEAT", f: nv ? Math.max(0, (SystemStats.nvidiaTemp - 30) / 70) : -1, v: nv ? Math.round(SystemStats.nvidiaTemp) + "°C" : "" },
        ].filter(b => b.f >= 0)
        LLabel {
            id: gpuName
            width: parent.width
            elide: Text.ElideRight
            text: "GPU · " + SystemStats.activeGpuName.replace(/^NVIDIA GeForce /, "")
            font.pixelSize: 9
        }
        Row {
            anchors.top: gpuName.bottom
            anchors.topMargin: 10
            spacing: 18
            DotText {
                width: 112
                text: Math.round(SystemStats.gpuLoad * 100) + "%"
                font.pixelSize: 52
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Repeater {
                    model: gpu.bars
                    Column {
                        required property var modelData
                        spacing: 4
                        Row {
                            width: 170
                            LLabel { text: parent.parent.modelData.k; font.pixelSize: 8; width: parent.width - gv.width }
                            LLabel { id: gv; text: parent.parent.modelData.v; font.pixelSize: 8; color: root.ink }
                        }
                        Row {
                            spacing: 3
                            Repeater {
                                model: 17
                                Rectangle {
                                    required property int index
                                    width: 7; height: 3; radius: 1           // dashes
                                    color: index < Math.round(Math.min(1, parent.parent.modelData.f) * 17) ? root.ink : root.dim
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── Weather: dot-matrix sky, top centre ───────────────────────────
    Row {
        id: sky
        visible: Weather.current !== null
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: 40
        anchors.top: parent.top
        anchors.topMargin: 64
        spacing: 18
        readonly property var w: Weather.current
        readonly property var d: w ? Weather.describe(w.code, w.day) : null
        LIcon {
            anchors.verticalCenter: parent.verticalCenter
            name: sky.d?.icon ?? "cloud"
            size: 72
            dots: true
            width: 76; height: 76
        }
        DotText {
            anchors.verticalCenter: parent.verticalCenter
            text: (sky.w?.temp ?? "") + "°"
            font.pixelSize: 64
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            LLabel { text: (sky.d?.text ?? "") + (Weather.place ? "  ·  " + Weather.place : ""); color: root.ink }
            LLabel {
                text: (Weather.today ? "H " + Weather.today.max + "°  L " + Weather.today.min + "°   " : "")
                    + "feels " + (sky.w?.feels ?? "") + "°"
                font.pixelSize: 9
            }
            LLabel { text: "humidity " + (sky.w?.humidity ?? "") + "%   wind " + (sky.w?.wind ?? "") + " km/h"; font.pixelSize: 9 }
        }
    }

    // ── System & session: chips under the weather ─────────────────────
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: 40
        anchors.top: sky.visible ? sky.bottom : parent.top
        anchors.topMargin: sky.visible ? 26 : 70
        spacing: 26
        LockChip { icon: "terminal"; label: root.osName + " " + root.kernel }
        LockChip { icon: Power.profileIcon; label: Power.profileName }
        LockChip { visible: Brightness.available; icon: "light_mode"; label: Brightness.percent + "%"; level: Brightness.level }
        LockChip { icon: Audio.icon; label: Audio.percent + "%"; level: Audio.volume }
        LockChip { visible: Wifi.connected; icon: Wifi.icon; label: "Signal"; level: Wifi.network ? Wifi.strength(Wifi.network) : 0 }
        LockChip { icon: "notifications"; label: Notifications.missedCount + " missed" }
        LockChip { icon: "schedule"; label: SystemInfo.uptime }
    }
}
