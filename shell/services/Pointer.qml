pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Where the pointer is, in compositor coordinates.
//
// Hyprland answers one request per connection and then hangs up, so the
// socket is reopened every tick. That still costs nothing next to spawning
// hyprctl, and dropping the connection inside onRead rather than waiting
// for the peer to close keeps the log clean.
//
// Polling is only as fast as something is actually watching: `watchers`
// counts the live consumers, so nothing is asked of the compositor while
// the live wallpaper is off and the creature is idle.
Singleton {
    id: root

    property real x: 0
    property real y: 0
    property real lastMoveAt: 0

    // How many things want fresh readings right now.
    property int watchers: 0

    // Every tick opens a fresh connection to the compositor, so 60 Hz meant
    // sixty connects a second on the same thread that draws the frame. An
    // eye following a cursor does not need that: 30 Hz is past the point
    // where the gaze looks instant, and it halves the interruptions.
    readonly property int period: watchers > 0 ? 33 : 1000

    function watch() { watchers++; }
    function unwatch() { watchers = Math.max(0, watchers - 1); }

    Timer {
        interval: root.period
        running: true
        repeat: true
        onTriggered: if (!sock.connected) sock.connected = true
    }

    Socket {
        id: sock

        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/"
            + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock"

        onConnectionStateChanged: if (connected) {
            write("cursorpos");
            flush();
        }

        parser: SplitParser {
            splitMarker: ""
            onRead: reply => {
                sock.connected = false;
                const parts = reply.split(",");
                if (parts.length < 2) return;
                const nx = Number(parts[0]);
                const ny = Number(parts[1]);
                if (!isFinite(nx) || !isFinite(ny)) return;
                if (Math.abs(nx - root.x) > 0.5 || Math.abs(ny - root.y) > 0.5)
                    root.lastMoveAt = Date.now();
                root.x = nx;
                root.y = ny;
            }
        }
    }
}
