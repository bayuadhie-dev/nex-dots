pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Some views have shaders the graphics driver needs up to half a minute to build, once (and again
// after a driver update), and whoever asks for them stands still meanwhile. So at every start
// warm.qml asks for them first, in processes of its own; when they are there already those are gone
// in a second or two. A view opened before that waits here, and the shell goes on.
Singleton {
    id: root

    property bool started: false
    property string waiting: ""    // the view somebody asked for too early
    property var next: null
    property string say: ""

    // true: go on. false: not ready yet; `go` is called when it is.
    function pass(name, text, go) {
        if ((name === "cosmos" ? cosmos : atrium).done) return true;
        waiting = name;
        next = go;
        say = text + ". Opens by itself, up to half a minute the first time";
        Look.flashActivity(say, "hourglass_top");
        started = true;
        return false;
    }
    function ready(name) {
        if (waiting !== name) return;
        const go = next;
        waiting = "";
        next = null;
        if (!Lock.wanted) go();
    }

    component Warm: Process {
        id: one
        required property string name
        property bool done: false
        readonly property Timer limit: Timer { running: one.running; interval: 120000; onTriggered: one.running = false }
        running: root.started && !done
        environment: ({ NEX_WARM: name })
        command: ["nice", "-n", "10", "qs", "-p", Quickshell.shellDir + "/warm.qml"]
        onExited: code => { if (code !== 0) console.warn("warm-up of " + name + " ended with " + code); done = true; root.ready(name); }
    }
    Warm { id: cosmos; name: "cosmos" }
    Warm { id: atrium; name: "atrium" }

    Timer { running: true; interval: 4000; onTriggered: root.started = true }
    // the notice goes after a few seconds; keep it up for as long as somebody waits
    Timer { running: root.waiting !== ""; interval: 3000; repeat: true; onTriggered: Look.flashActivity(root.say, "hourglass_top") }
}
