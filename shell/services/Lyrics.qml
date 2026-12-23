pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// Synced lyrics for the currently playing track, via LRCLIB (free, no key).
Singleton {
    id: root

    property var lines: []
    // "none" | "loading" | "synced" | "instrumental"
    property string status: "none"
    readonly property bool synced: status === "synced"

    readonly property string key: Media.title + "|" + Media.artist

    function get(url, done, fail) {
        const request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE) return;
            if (request.status !== 200) {
                fail();
                return;
            }
            try {
                done(JSON.parse(request.responseText));
            } catch (e) {
                fail();
            }
        };
        request.open("GET", url);
        request.send();
    }

    function parseLrc(text) {
        const out = [];
        for (const raw of text.split("\n")) {
            const m = raw.match(/^\[(\d+):(\d+(?:\.\d+)?)\](.*)$/);
            if (!m) continue;
            const time = Number(m[1]) * 60 + Number(m[2]);
            const line = m[3].trim();
            out.push({ time: time, text: line });
        }
        return out.sort((a, b) => a.time - b.time);
    }

    function fetch() {
        const title = Media.title.trim();
        const artist = Media.artist.trim();
        if (title === "" || artist === "") {
            root.lines = [];
            root.status = "none";
            return;
        }
        const thisKey = root.key;
        root.status = "loading";
        const duration = Math.round(Media.length);
        const url = "https://lrclib.net/api/get?track_name=" + encodeURIComponent(title)
            + "&artist_name=" + encodeURIComponent(artist)
            + (duration > 0 ? "&duration=" + duration : "");

        root.get(url, data => {
            if (root.key !== thisKey) return;
            if (data.instrumental) {
                root.lines = [];
                root.status = "instrumental";
            } else if (data.syncedLyrics) {
                root.lines = root.parseLrc(data.syncedLyrics);
                root.status = root.lines.length > 0 ? "synced" : "none";
            } else {
                root.lines = [];
                root.status = "none";
            }
        }, () => {
            if (root.key !== thisKey) return;
            root.lines = [];
            root.status = "none";
        });
    }

    function indexAt(position) {
        if (lines.length === 0) return -1;
        let lo = 0, hi = lines.length - 1, best = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (lines[mid].time <= position) {
                best = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        return best;
    }

    function seekToLine(index) {
        if (index < 0 || index >= lines.length) return;
        Media.seekTo(Media.length > 0 ? lines[index].time / Media.length : 0);
    }

    readonly property int currentIndex: indexAt(Media.position)

    Timer {
        id: debounce
        interval: 400
        onTriggered: root.fetch()
    }

    onKeyChanged: debounce.restart()
}
