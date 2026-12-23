pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The laptop panel's backlight. The kernel tells about every change through sysfs,
// whoever made it, so the file is the truth and brightnessctl only writes.
Singleton {
    id: root

    property string panel: ""
    property real most: 0
    property real raw: 0
    readonly property bool available: panel !== "" && most > 0
    readonly property real level: available ? raw / most : 0
    readonly property int percent: Math.round(level * 100)

    function setBrightness(to) {
        if (!available) return;
        raw = Math.round(Math.max(0.01, Math.min(1, to)) * most);     // never fully dark
        if (!send.running) send.write();
        else send.again = true;
    }

    // one brightnessctl at a time while a slider is dragged, the last value always lands
    Process {
        id: send
        property bool again: false
        function write() { again = false; command = ["brightnessctl", "-q", "-d", root.panel, "set", String(root.raw)]; running = true; }
        onExited: if (again) write()
    }

    Process {
        running: true
        command: ["brightnessctl", "-l", "-m", "-c", "backlight"]     // name,class,current,percent,max
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split("\n")[0].split(",");
                if (f.length < 5) return;
                root.raw = Number(f[2]);
                root.most = Number(f[4]);
                root.panel = f[0];
            }
        }
    }

    FileView {
        path: root.panel === "" ? "" : `/sys/class/backlight/${root.panel}/brightness`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: if (!send.running) root.raw = Number(text()) || root.raw
    }
}
