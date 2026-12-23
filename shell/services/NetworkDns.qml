pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// DNS preset switcher. Tailscale normally owns /etc/resolv.conf (MagicDNS at
// 100.100.100.100) whenever it's running, so switching to a custom preset
// has to disable its DNS override first — otherwise the preset gets
// silently ignored. Going back to "auto" re-enables it.
Singleton {
    id: root

    readonly property var presets: [
        { key: "auto", name: "Automatic", dns: [] },
        { key: "adguard", name: "AdGuard", dns: ["94.140.14.14", "94.140.15.15"] },
        { key: "cloudflare", name: "1.1.1.1", dns: ["1.1.1.1", "1.0.0.1"] }
    ]

    property string connection: ""
    property string device: ""
    property string currentPreset: "auto"
    property bool busy: false

    function refresh() {
        connProc.running = true;
    }

    function presetFor(dnsLine) {
        const ips = dnsLine.trim().split(/\s+/).filter(s => s !== "");
        if (ips.length === 0) return "auto";
        for (const p of presets) {
            if (p.dns.length === ips.length && p.dns.every(ip => ips.includes(ip))) return p.key;
        }
        return "auto";
    }

    function apply(key) {
        if (connection === "" || busy) return;
        const preset = presets.find(p => p.key === key);
        if (!preset) return;
        busy = true;

        const steps = [];
        if (preset.key === "auto") {
            steps.push(["nmcli", "connection", "modify", connection, "ipv4.dns", "", "ipv4.ignore-auto-dns", "no"]);
            steps.push(["tailscale", "set", "--accept-dns=true"]);
        } else {
            steps.push(["tailscale", "set", "--accept-dns=false"]);
            steps.push(["nmcli", "connection", "modify", connection, "ipv4.dns", preset.dns.join(" "), "ipv4.ignore-auto-dns", "yes"]);
        }
        if (device !== "") steps.push(["nmcli", "device", "reapply", device]);

        runSteps(steps, () => {
            busy = false;
            currentPreset = preset.key;
        });
    }

    function runSteps(steps, done) {
        if (steps.length === 0) {
            done();
            return;
        }
        stepProc.command = steps[0];
        stepProc.onDone = () => runSteps(steps.slice(1), done);
        stepProc.running = true;
    }

    Process {
        id: stepProc
        property var onDone: null
        onExited: if (onDone) onDone()
    }

    Process {
        id: connProc
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE,DEVICE connection show --active"]
        stdout: StdioCollector {
            onStreamFinished: {
                const rows = text.split("\n").filter(l => l !== "").map(l => l.split(":"));
                // Ethernet first; for WiFi, skip our own Hotspot AP (that's
                // the network we broadcast, not the upstream we're on).
                const line = rows.find(p => p[1] === "802-3-ethernet")
                    ?? rows.find(p => p[1] === "802-11-wireless" && p[0] !== "Hotspot");
                if (!line) return;
                const parts = line;
                root.connection = parts[0] ?? "";
                root.device = parts[2] ?? "";
                if (root.connection !== "") dnsProc.running = true;
            }
        }
    }

    Process {
        id: dnsProc
        command: ["sh", "-c", `nmcli -g ipv4.dns connection show "${root.connection}"`]
        stdout: StdioCollector {
            onStreamFinished: root.currentPreset = root.presetFor(text)
        }
    }

    Component.onCompleted: refresh()
}
