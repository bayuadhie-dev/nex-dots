pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Files parked on the notch by dragging them onto it. Deliberately holds
// paths only — nothing is copied or moved, so clearing the shelf can never
// lose anyone's data.
Singleton {
    id: root

    readonly property int limit: 12

    // [{ path, name }]
    property var files: []

    function decode(url) {
        const raw = String(url);
        if (!raw.startsWith("file://")) return "";
        return decodeURIComponent(raw.slice(7));
    }

    function add(urls) {
        const incoming = [];
        for (const url of urls) {
            const path = decode(url);
            if (path === "") continue;
            incoming.push({ path: path, name: path.split("/").pop() });
        }
        if (incoming.length === 0) return;
        // Newest first, no duplicates, oldest fall off the end.
        const have = incoming.map(f => f.path);
        files = incoming
            .concat(files.filter(f => !have.includes(f.path)))
            .slice(0, limit);
    }

    function remove(path) {
        files = files.filter(f => f.path !== path);
    }

    function clear() {
        files = [];
    }

    function open(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }

    function uri(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    // Put the file itself on the clipboard (paste with Ctrl+V into Files, a chat, an upload box)
    function copyFile(path) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy --type text/uri-list', "sh", uri(path)]);
    }

    // Open the folder it lives in, with the file selected when the file manager supports it
    function reveal(path) {
        Quickshell.execDetached(["sh", "-c",
            'gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 '
            + '--method org.freedesktop.FileManager1.ShowItems "[\'$1\']" "" >/dev/null 2>&1 || xdg-open "$(dirname "$2")"',
            "sh", uri(path), path]);
    }

    function iconFor(name) {
        const ext = name.split(".").pop().toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg"].includes(ext)) return "image";
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(ext)) return "movie";
        if (["mp3", "flac", "wav", "ogg", "m4a"].includes(ext)) return "music_note";
        if (["pdf"].includes(ext)) return "picture_as_pdf";
        if (["zip", "tar", "gz", "xz", "7z", "rar"].includes(ext)) return "folder_zip";
        if (["md", "txt", "log"].includes(ext)) return "description";
        if (["qml", "js", "ts", "py", "sh", "json", "c", "cpp", "rs", "go", "lua"].includes(ext)) return "code";
        return "draft";
    }

    // qs -c nex ipc call shelf add /path/to/file | list | copy <path> | reveal <path> | clear
    IpcHandler {
        target: "shelf"
        function add(path: string): void { root.add(["file://" + path]); }
        function list(): string { return root.files.map(f => f.path).join("\n"); }
        function copy(path: string): void { root.copyFile(path); }
        function reveal(path: string): void { root.reveal(path); }
        function clear(): void { root.clear(); }
    }
}
