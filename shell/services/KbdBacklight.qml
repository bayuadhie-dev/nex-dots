pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Keyboard backlight (ASUS kbd_backlight LED class, 0-3 levels — no RGB/aura
// on this hardware, so plain brightnessctl instead of asusctl).
Singleton {
    id: root

    readonly property string device: "asus::kbd_backlight"
    property int level: 0
    property int max: 3
    property bool found: false
    readonly property bool available: found && max > 0

    readonly property string icon: level === 0 ? "keyboard"
                                  : level === max ? "keyboard_alt"
                                  : "keyboard"
    readonly property string label: level === 0 ? "Off"
                                   : level === max ? "High"
                                   : level === 1 ? "Low"
                                   : "Medium"

    function refresh() {
        getProc.running = true;
    }

    function cycle() {
        setLevel((level + 1) % (max + 1));
    }

    function setLevel(n) {
        setProc.command = ["brightnessctl", "-d", device, "set", String(n)];
        setProc.running = true;
    }

    Process {
        id: getProc
        command: ["brightnessctl", "-d", root.device, "-m", "info"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(",");
                if (parts.length >= 5) {
                    root.found = true;
                    root.level = parseInt(parts[2]) || 0;
                    root.max = parseInt(parts[4]) || 3;
                } else {
                    root.found = false;
                }
            }
        }
    }

    Process {
        id: setProc
        onExited: root.refresh()
    }

    Component.onCompleted: refresh()
}
