pragma Singleton

import QtQuick
import Quickshell

// Where nex-dots keeps its things. Nothing else in the shell spells these out.
Singleton {
    readonly property string home: Quickshell.env("HOME")
    readonly property string config: (Quickshell.env("XDG_CONFIG_HOME") || home + "/.config") + "/nex-dots"
    readonly property string state: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/nex-dots"
    readonly property string cache: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/nex-dots"
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", config, state, cache])
}
