pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Thin Tailscale up/down toggle.
Singleton {
    id: root

    property bool connected: false
    property bool busy: false

    function refresh() {
        statusProc.running = true;
    }

    function toggle() {
        if (busy) return;
        busy = true;
        toggleProc.command = ["tailscale", connected ? "down" : "up"];
        toggleProc.running = true;
    }

    Process {
        id: toggleProc
        onExited: {
            root.busy = false;
            root.refresh();
        }
    }

    Process {
        id: statusProc
        command: ["tailscale", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.connected = data.BackendState === "Running";
                } catch (e) {
                    root.connected = false;
                }
            }
        }
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()
}
