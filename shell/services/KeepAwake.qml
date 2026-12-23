pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Holds the computer awake for as long as systemd-inhibit runs; it ends with the shell
Singleton {
    property alias enabled: hold.running
    readonly property string icon: enabled ? "visibility" : "visibility_off"
    function toggle() { hold.running = !hold.running; }

    Process {
        id: hold
        command: ["setpriv", "--pdeathsig", "TERM", "systemd-inhibit", "--what=idle:sleep", "--who=nex-dots", "--why=Asked to stay awake", "sleep", "infinity"]
    }
}
