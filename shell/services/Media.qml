pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Mpris

Singleton {
    id: root

    // Whoever plays; otherwise whoever played last; otherwise anyone with a title
    property MprisPlayer last: null
    readonly property MprisPlayer player: {
        const all = Mpris.players.values;
        return all.find(p => p.isPlaying) ?? (all.includes(last) ? last : null) ?? all.find(p => p.trackTitle) ?? null;
    }
    onPlayerChanged: if (player) last = player

    readonly property bool playing: player?.isPlaying ?? false
    readonly property bool active: player !== null && title !== ""

    // Browsers empty the title for a moment between two songs: hold the old one over the gap
    property var song: ({ title: "", artist: "", art: "" })
    readonly property string title: song.title
    readonly property string artist: song.artist
    readonly property string artUrl: song.art
    readonly property string raw: player ? [player.trackTitle, player.trackArtist, player.trackArtUrl].join("\n") : ""
    onRawChanged: if (player?.trackTitle) { gap.stop(); take(); } else gap.restart()
    function take() { song = { title: player?.trackTitle ?? "", artist: player?.trackArtist ?? "", art: player?.trackArtUrl ?? "" }; }
    Timer { id: gap; interval: 900; onTriggered: root.take() }

    readonly property real length: player?.lengthSupported ? player.length : 0
    readonly property real position: player?.positionSupported ? player.position : 0
    readonly property real progress: length > 0 ? Math.min(1, position / length) : 0
    Timer { interval: 1000; repeat: true; running: root.playing; onTriggered: root.player?.positionChanged() }

    function togglePlaying() { if (player?.canTogglePlaying) player.togglePlaying(); }
    function next() { if (player?.canGoNext) player.next(); }
    function previous() { if (player?.canGoPrevious) player.previous(); }
    function seekTo(part) { if (player?.canSeek && length > 0) player.position = Math.max(0, Math.min(1, part)) * length; }

    // Bring its window forward. A browser's own raise() may open the wrong window, so look for the title first.
    function raise() {
        const id = (player?.desktopEntry || player?.identity || "").toLowerCase();
        const all = Hyprland.toplevels.values;
        const w = all.find(t => title !== "" && t.title.includes(title)) ?? all.find(t => id !== "" && (t.wayland?.appId ?? "").toLowerCase().includes(id));
        if (w) Dock.focusWindow(w);
        else if (player?.canRaise) player.raise();
    }

    function formatTime(s) {
        const n = Math.max(0, Math.floor(s || 0)), two = x => String(x).padStart(2, "0");
        return n >= 3600 ? `${Math.floor(n / 3600)}:${two(Math.floor(n / 60) % 60)}:${two(n % 60)}` : `${Math.floor(n / 60)}:${two(n % 60)}`;
    }
}
