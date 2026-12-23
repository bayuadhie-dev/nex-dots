pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Sends a notification whenever a wired/Wi-Fi/hotspot connection comes up or
// goes down, saying where it connected, its IP, and which link carries the internet.
Singleton {
    id: root

    property var known: ({})      // connection name -> snapshot
    property string route: ""     // device holding the default route
    property bool primed: false   // first snapshot is silent (no spam at login)

    readonly property bool ready: primed

    // One line per active ethernet/wifi connection:
    // name|type|device|ip|gateway|ssid|mode|speed ; last line "ROUTE|<device>"
    readonly property string script: `
nmcli -t -f NAME,TYPE,DEVICE,STATE connection show --active | while IFS=: read -r name type dev state; do
  case "$type" in 802-3-ethernet|802-11-wireless) ;; *) continue ;; esac
  [ "$state" = activated ] || continue
  ip=$(nmcli -t -g IP4.ADDRESS device show "$dev" | head -1 | cut -d' ' -f1)
  gw=$(nmcli -t -g IP4.GATEWAY device show "$dev")
  ssid=""; mode=""
  if [ "$type" = 802-11-wireless ]; then
    ssid=$(nmcli -t -g 802-11-wireless.ssid connection show "$name")
    mode=$(nmcli -t -g 802-11-wireless.mode connection show "$name")
  fi
  speed=$(cat /sys/class/net/"$dev"/speed 2>/dev/null)
  echo "$name|$type|$dev|$ip|$gw|$ssid|$mode|$speed"
done
echo "ROUTE|$(ip route show default | head -1 | sed -n 's/.* dev \\([^ ]*\\).*/\\1/p')"
`

    function kind(c) {
        if (c.type === "802-3-ethernet") return "lan";
        return c.mode === "ap" ? "hotspot" : "wifi";
    }

    function label(c) {
        const k = kind(c);
        if (k === "lan") return "LAN";
        if (k === "hotspot") return "Hotspot";
        return "Wi-Fi";
    }

    function icon(c) {
        const k = kind(c);
        return k === "lan" ? "network-wired" : k === "hotspot" ? "network-wireless-hotspot" : "network-wireless";
    }

    function send(summary, body, iconName) {
        Quickshell.execDetached(["notify-send", "-a", "Network", "-t", "5000", summary, body]);
    }

    function describe(c, internet) {
        const k = kind(c);
        const parts = [];
        if (k === "hotspot") {
            parts.push("Sharing as \"" + (c.ssid || c.name) + "\"");
            if (c.ip) parts.push(c.ip);
        } else {
            if (c.ip) parts.push("IP " + c.ip);
            if (c.gw) parts.push("via " + c.gw);
            if (k === "lan" && c.speed && Number(c.speed) > 0) parts.push(c.speed + " Mbps");
        }
        let body = parts.join(" · ");
        if (internet) body += (body ? "\n" : "") + "Internet goes through this " + label(c);
        return body;
    }

    function title(c) {
        const k = kind(c);
        if (k === "hotspot") return "Hotspot on";
        if (k === "wifi") return "Connected to Wi-Fi \"" + (c.ssid || c.name) + "\"";
        return "Connected to LAN \"" + c.name + "\"";
    }

    function apply(text) {
        const now = {};
        let newRoute = "";
        for (const line of text.split("\n")) {
            if (!line) continue;
            const f = line.split("|");
            if (f[0] === "ROUTE") { newRoute = f[1] ?? ""; continue; }
            now[f[0]] = { name: f[0], type: f[1], dev: f[2], ip: f[3], gw: f[4], ssid: f[5], mode: f[6], speed: f[7] };
        }

        if (primed) {
            const announced = {};
            // New connections
            for (const n in now) {
                const c = now[n];
                const before = known[n];
                if (!before || before.dev !== c.dev) {
                    send(title(c), describe(c, c.dev === newRoute), icon(c));
                    announced[c.dev] = true;
                } else if (before.ip !== c.ip && c.ip) {
                    send(label(c) + " address changed", describe(c, c.dev === newRoute), icon(c));
                    announced[c.dev] = true;
                }
            }
            // Dropped connections
            for (const n in known) {
                if (now[n]) continue;
                const c = known[n];
                const k = kind(c);
                const where = k === "hotspot" ? "Hotspot off"
                    : k === "wifi" ? "Disconnected from Wi-Fi \"" + (c.ssid || c.name) + "\""
                    : "Disconnected from LAN \"" + c.name + "\"";
                let body = "";
                const next = Object.values(now).find(x => x.dev === newRoute);
                if (c.dev === route && next) body = "Internet now goes through " + label(next) + (kind(next) === "wifi" ? " \"" + (next.ssid || next.name) + "\"" : "");
                else if (c.dev === route && !next) body = "No internet connection";
                send(where, body, icon(c));
                announced[newRoute] = true;
            }
            // Internet moved to another link without anything else changing
            if (newRoute !== route && newRoute && !announced[newRoute]) {
                const next = Object.values(now).find(x => x.dev === newRoute);
                if (next) send("Internet now via " + label(next), describe(next, false), icon(next));
            }
        }

        known = now;
        route = newRoute;
        primed = true;
    }

    Process {
        id: snapshot
        command: ["sh", "-c", root.script]
        stdout: StdioCollector {
            onStreamFinished: root.apply(text)
        }
    }

    // NetworkManager reports many intermediate states; wait for them to settle.
    Timer {
        id: settle
        interval: 1500
        onTriggered: snapshot.running = true
    }

    Process {
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "nmcli", "monitor"]   // ends with the shell: it was left behind at every restart
        stdout: SplitParser {
            onRead: settle.restart()
        }
    }

    Component.onCompleted: snapshot.running = true

    // `qs -c nex ipc call netnotify announce` re-announces the current connections.
    IpcHandler {
        target: "netnotify"
        function announce(): void {
            root.known = {};
            root.route = "";
            snapshot.running = true;
        }
    }
}
