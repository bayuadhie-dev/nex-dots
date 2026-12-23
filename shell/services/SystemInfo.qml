pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string user: Quickshell.env("USER") ?? ""
    readonly property string host: names.text().trim()
    readonly property string uptime: {
        Time.now;                               // once a minute is often enough
        up.reload();
        const m = Math.floor((parseFloat(up.text()) || 0) / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
        return d > 0 ? `${d}d ${h % 24}h` : h > 0 ? `${h}h ${m % 60}m` : `${m}m`;
    }
    FileView { id: names; path: "/proc/sys/kernel/hostname"; blockLoading: true }
    FileView { id: up; path: "/proc/uptime"; blockLoading: true }

    // Your picture: a copy, so the original can move
    readonly property string file: Paths.config + "/avatar"
    property int turn: 0                        // the name stays the same, so the address has to change
    property bool has: false
    readonly property string avatar: has ? "file://" + file + "?" + turn : ""
    function pickAvatar() { choose.running = true; }

    Process { running: true; command: ["test", "-s", root.file]; onExited: code => root.has = code === 0 }
    Process {
        id: choose
        command: ["sh", "-c", 'f=$(zenity --file-selection --title="Your picture" --file-filter="Pictures | *.png *.jpg *.jpeg *.webp") && cp -- "$f" "$1"', "pick", root.file]
        onExited: code => { if (code === 0) { root.has = true; root.turn++; } }
    }
}
