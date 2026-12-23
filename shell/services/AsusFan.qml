pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// ASUS fan/thermal profile (Quiet/Balanced/Performance), via asusctl.
// This hardware (Vivobook, not ROG) doesn't support custom fan curves —
// only switching between the three firmware-defined profiles.
Singleton {
    id: root

    readonly property bool available: Quickshell.env("PATH") !== "" && checkProc.found
    readonly property var profiles: ["Quiet", "Balanced", "Performance"]
    property string profile: "Balanced"

    readonly property string icon: profile === "Quiet" ? "spa"
                                  : profile === "Performance" ? "mode_heat"
                                  : "balance"

    function refresh() {
        getProc.running = true;
    }

    function cycle() {
        const i = profiles.indexOf(profile);
        setProfile(profiles[(i + 1) % profiles.length]);
    }

    function setProfile(name) {
        setProc.command = ["asusctl", "profile", "set", name];
        setProc.running = true;
    }

    Process {
        id: checkProc
        property bool found: false
        running: true
        command: ["sh", "-c", "command -v asusctl >/dev/null && echo yes"]
        stdout: StdioCollector {
            onStreamFinished: {
                checkProc.found = text.trim() === "yes";
                if (checkProc.found) root.refresh();
            }
        }
    }

    Process {
        id: getProc
        command: ["asusctl", "profile", "get"]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = text.match(/Active profile:\s*(\w+)/);
                if (match) root.profile = match[1];
            }
        }
    }

    Process {
        id: setProc
        onExited: root.refresh()
    }
}
