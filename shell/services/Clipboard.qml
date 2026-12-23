pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Visual front-end for cliphist (binary clipboard history manager).
Singleton {
    id: root

    property var entries: []

    signal copied()

    function refresh() {
        listProc.running = true;
    }

    function copy(id) {
        if (!/^\d+$/.test(String(id))) return;
        Quickshell.execDetached(["sh", "-c", `cliphist decode ${id} | wl-copy`]);
        root.copied();
    }

    function remove(id) {
        if (!/^\d+$/.test(String(id))) return;
        // cliphist delete expects the exact "id\tpreview" line on stdin, not
        // just the id. Re-grep it fresh by id (safe to interpolate — always
        // numeric, checked above) instead of passing arbitrary preview text
        // through a shell.
        Quickshell.execDetached(["sh", "-c", `cliphist list | grep -m1 "^${id}	" | cliphist delete`]);
        removeTimer.restart();
    }

    function wipeAll() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        removeTimer.restart();
    }

    Timer {
        id: removeTimer
        interval: 150
        onTriggered: root.refresh()
    }

    Process {
        id: listProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.entries = text.split("\n").filter(l => l.trim() !== "").map(line => {
                    const tab = line.indexOf("\t");
                    const id = tab >= 0 ? line.slice(0, tab) : line;
                    const preview = tab >= 0 ? line.slice(tab + 1) : "";
                    return {
                        id: id,
                        preview: preview,
                        isImage: /^\[\[ binary data/.test(preview)
                    };
                });
            }
        }
    }

    Component.onCompleted: refresh()
}
