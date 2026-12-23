pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// grim takes the picture, slurp asks for the area. With `freeze` the screen stands still
// while you choose: FreezeWindow shows a still of every monitor and says when it is up.
Singleton {
    id: root

    readonly property string directory: Paths.home + "/Pictures/Screenshots"
    readonly property bool busy: job.running || freezing
    property bool freezing: false
    property int up: 0                          // monitors that show their still

    function region() {
        if (busy) return;
        GlobalStates.capturing = true;
        up = 0;
        if (Settings.screenshot.freeze) { freezing = true; hurry.restart(); }
        else take(true);
    }
    function screen() { if (!busy) { GlobalStates.capturing = true; take(false); } }
    function markFrozen() { if (++up >= Quickshell.screens.length && freezing && !job.running) take(true); }
    Timer { id: hurry; interval: 500; onTriggered: if (root.freezing && !job.running) root.take(true) }
    function openFolder() { Quickshell.execDetached(["xdg-open", directory]); }

    function take(area) {
        hurry.stop();
        job.environment = { AREA: area ? "1" : "", OUTPUT: GlobalStates.focusedScreen(), DIR: directory,
                            COPY: Settings.screenshot.copy ? "1" : "", TELL: Settings.screenshot.notify ? "1" : "" };
        job.running = true;
    }

    Process {
        id: job
        command: ["bash", "-c", `
            mkdir -p "$DIR"; file="$DIR/$(date +%F_%H-%M-%S).png"
            if [ -n "$AREA" ]; then
                box=$(slurp -d -b 00000080 -c ffffffff -w 1) || exit 1
                grim -g "$box" "$file" || exit 1
            else
                grim -o "$OUTPUT" "$file" || exit 1
            fi
            [ -n "$COPY" ] && wl-copy -t image/png < "$file"
            [ -n "$TELL" ] && notify-send -a Screenshot -i "$file" "Screenshot saved" "\${file##*/}"
            exit 0`]
        onExited: { root.freezing = false; GlobalStates.capturing = false; }
    }

    IpcHandler {
        target: "screenshot"
        function region(): void { root.region(); }
        function screen(): void { root.screen(); }
    }
}
