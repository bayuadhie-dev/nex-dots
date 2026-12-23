pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The sound as 64 bars, 0..1. cava only runs while something plays and someone looks.
Singleton {
    id: root

    readonly property int bars: 64
    property var values: []
    readonly property bool wanted: Media.playing && (Settings.bar.visualizer || Lock.wanted || Atrium.open || Nexus.open)
    onWantedChanged: if (!wanted) values = []

    readonly property string setup: ["[general]", "framerate=60", "bars=" + bars, "[output]", "method=raw", "raw_target=/dev/stdout",
        "data_format=ascii", "ascii_max_range=255", "channels=mono"].join("\n")

    Process {
        running: root.wanted
        command: ["setpriv", "--pdeathsig", "TERM", "bash", "-c", 'exec cava -p <(printf "%s\\n" "$1")', "cava", root.setup]
        stdout: SplitParser { onRead: line => root.values = line.split(";").slice(0, root.bars).map(n => n / 255) }
    }
}
