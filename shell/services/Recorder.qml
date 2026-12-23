pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Films the screen with gpu-screen-recorder: SIGINT ends and saves, SIGUSR2 pauses
Singleton {
    id: root

    readonly property string directory: Paths.home + "/Videos/Recordings"
    readonly property bool recording: film.running
    readonly property bool capturing: choose.running
    property bool paused: false
    property int seconds: 0
    property string file: ""
    readonly property string elapsedText: Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0")
    property var recent: []

    Timer { interval: 1000; repeat: true; running: root.recording && !root.paused; onTriggered: root.seconds++ }

    function toggle() { if (recording) stop(); else record(Settings.recorder.useRegion); }
    function stop() { if (recording) film.signal(2); }
    function togglePause() { if (recording) { film.signal(12); paused = !paused; } }
    function openFolder() { Quickshell.execDetached(["xdg-open", directory]); }
    function refreshRecent() { list.running = true; }

    function record(area) {
        if (recording || capturing) return;
        if (area) { GlobalStates.capturing = true; choose.running = true; }
        else start(["-w", GlobalStates.focusedScreen()]);
    }
    function start(what) {
        file = `${directory}/${Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss")}.mp4`;
        paused = false; seconds = 0;
        film.command = ["sh", "-c", 'mkdir -p "$1"; shift; exec setpriv --pdeathsig INT gpu-screen-recorder "$@"', "film", directory]
            .concat(what, ["-f", String(Settings.recorder.framerate), "-o", file], Settings.recorder.sound ? ["-a", "default_output"] : []);
        film.running = true;
    }

    Process {
        id: choose
        command: ["slurp", "-d", "-f", "%wx%h+%x+%y"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") root.start(["-w", "region", "-region", text.trim()]) }
        onExited: GlobalStates.capturing = false
    }
    Process {
        id: film
        onExited: code => {
            root.paused = false;
            Quickshell.execDetached(code === 0
                ? ["notify-send", "-a", "Recorder", "-i", "video-x-generic", "Recording saved", root.file.split("/").pop()]
                : ["notify-send", "-a", "Recorder", "-i", "dialog-error", "Recording failed", "gpu-screen-recorder ended with code " + code]);
            root.refreshRecent();
        }
    }
    Process {
        id: list
        command: ["find", root.directory, "-maxdepth", "1", "-name", "*.mp4", "-printf", "%T@\t%p\n"]
        stdout: StdioCollector { onStreamFinished: root.recent = text.trim().split("\n").filter(l => l).sort().reverse().slice(0, 5).map(l => l.split("\t")[1]) }
    }

    IpcHandler {
        target: "recorder"
        function toggle(): void { root.toggle(); }
        function region(): void { root.record(true); }
        function pause(): void { root.togglePause(); }
    }
}
