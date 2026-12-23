pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Some views have shaders the graphics driver needs up to half a minute to build, once, and the
// shell stands still meanwhile. So the first visit says it before it starts.
Singleton {
    id: root

    property var seen: []
    property var next: null

    // true: go on. false: it was the first time; `go` is called in a moment.
    function pass(name, text, go) {
        if (seen.includes(name)) return true;
        if (soon.running) return false;
        Look.flashActivity(text + ". Up to half a minute, only the first time", "hourglass_top");
        next = () => { seen = seen.concat(name); file.setText(seen.join("\n") + "\n"); go(); };
        soon.start();
        return false;
    }
    Timer { id: soon; interval: 700; onTriggered: root.next() }
    FileView { id: file; path: Paths.state + "/visited"; blockLoading: true; printErrors: false; onLoaded: root.seen = text().split("\n").filter(l => l) }
}
