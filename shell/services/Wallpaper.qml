pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Which picture or film is on the desktop, and which there are to choose from
Singleton {
    id: root

    readonly property string directory: Settings.wallpaper.directory || Paths.home + "/Pictures/Wallpapers"
    readonly property string fallback: Quickshell.shellDir + "/assets/default.png"
    readonly property string current: Settings.wallpaper.path || fallback
    readonly property string still: isVideo(current) ? poster(current) : current      // for everything that can't show a film
    property var files: []

    readonly property var transitions: [
        { key: "wipe", name: "Wipe" },
        { key: "fade", name: "Fade" },
        { key: "circle", name: "Circle" },
        { key: "blinds", name: "Blinds" },
        { key: "none", name: "None" }
    ]
    signal replayRequested()

    function isVideo(p) { return /\.(mp4|webm|mkv|mov)$/i.test(p); }
    function url(p) { return p === "" ? "" : "file://" + p.split("/").map(encodeURIComponent).join("/"); }
    function name(p) { return p.split("/").pop().replace(/\.[^.]+$/, "").replace(/[-_]+/g, " "); }
    function poster(p) { return Paths.cache + "/posters/" + Qt.md5(p) + ".jpg"; }
    function thumb(p) { return url(isVideo(p) ? poster(p) : p); }
    function set(p) { Settings.wallpaper.path = p; Settings.wallpaper.paused = false; }

    onDirectoryChanged: if (Settings.ready) find.running = true
    readonly property bool ready: Settings.ready
    onReadyChanged: if (ready) find.running = true
    Process {
        id: find
        command: ["find", "-L", root.directory, "-maxdepth", "3", "-type", "f", "-regextype", "posix-extended", "-iregex", ".*\\.(png|jpe?g|webp|mp4|webm|mkv|mov)"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.files = text.trim().split("\n").filter(l => l !== "").sort((a, b) => a.localeCompare(b));
                const films = root.files.filter(f => root.isVideo(f));
                if (films.length === 0) return;
                posters.command = ["sh", "-c", 'mkdir -p "$1"; shift; while [ $# -gt 1 ]; do [ -s "$2" ] || ffmpeg -v error -y -i "$1" -frames:v 1 -vf scale=1920:-2 "$2"; shift 2; done', "posters", Paths.cache + "/posters"]
                    .concat(...films.map(f => [f, root.poster(f)]));
                posters.running = true;
            }
        }
    }
    Process { id: posters }
    FolderWatch { folder: root.directory; onMoved: find.running = true }

    // a FileView on a folder tells when something in it comes or goes
    component FolderWatch: FileView {
        property string folder
        signal moved()
        path: folder
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: moved()
    }

    IpcHandler {
        target: "wallpaper"
        function set(path: string): void { root.set(path); }
        function replay(): void { root.replayRequested(); }
        function togglePause(): void { Settings.wallpaper.paused = !Settings.wallpaper.paused; }
    }
}
