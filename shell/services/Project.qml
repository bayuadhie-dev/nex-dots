pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services

// Windows-style "Project" (Win+P): PC screen only / Duplicate / Extend / Second screen only.
// Uses native `hyprctl keyword monitor` directly (not the hl.monitor Lua wrapper, which may
// not expose the mirror option) so it works regardless of the Lua config.
Singleton {
    id: root

    readonly property var modes: ["extend", "duplicate", "internalOnly", "externalOnly"]
    property string mode: "extend"

    readonly property var icons: ({
        extend: "present_to_all",
        duplicate: "content_copy",
        internalOnly: "laptop_mac",
        externalOnly: "cast"
    })
    readonly property var labels: ({
        extend: "Extend",
        duplicate: "Duplicate",
        internalOnly: "PC screen only",
        externalOnly: "Second screen only"
    })

    readonly property var internal: HyprConfig.monitors.find(m => m.name.startsWith("eDP")) ?? null
    readonly property var external: HyprConfig.monitors.find(m => !m.name.startsWith("eDP")) ?? null
    readonly property bool available: internal !== null && external !== null

    function run(code) {
        Quickshell.execDetached(["hyprctl", "eval", code]);
    }

    // This Hyprland build has no classic `keyword`/`monitor=` config — everything
    // goes through the Lua hl.monitor({...}) API via `hyprctl eval`.
    function monLua(m, opts) {
        if (opts.disabled) return `hl.monitor({ output = "${m.name}", disabled = true })`;
        const position = opts.position ?? "auto";
        const mirror = opts.mirror ?? "none";
        return `hl.monitor({ output = "${m.name}", disabled = false, mode = "${m.mode}", position = "${position}", scale = ${m.scale}, mirror = "${mirror}" })`;
    }

    // Moves every occupied workspace off `fromName` onto `toName`, in ascending
    // workspace-id order, so windows on the screen that's about to disappear
    // (disabled, or mirrored-over) land on the surviving screen instead of
    // becoming unreachable.
    function routeWorkspaces(fromName, toName) {
        const list = Hyprland.workspaces.values
            .filter(ws => ws.lastIpcObject?.monitor === fromName && ws.toplevels.values.length > 0)
            .sort((a, b) => a.id - b.id);
        for (const ws of list)
            Hyprland.dispatch(`hl.dsp.workspace.move({ workspace = ${ws.id}, monitor = "${toName}" })`);
    }

    function apply(next) {
        const i = root.internal, e = root.external;
        if (!i || !e) return;
        root.mode = next;

        if (next === "internalOnly") {
            routeWorkspaces(e.name, i.name);
            run(monLua(e, { disabled: true }));
            run(monLua(i, { position: "0x0" }));
        } else if (next === "externalOnly") {
            routeWorkspaces(i.name, e.name);
            run(monLua(i, { disabled: true }));
            run(monLua(e, { position: "0x0" }));
        } else if (next === "duplicate") {
            routeWorkspaces(e.name, i.name);
            run(monLua(i, { position: "0x0" }));
            run(monLua(e, { position: "0x0", mirror: i.name }));
        } else {
            run(monLua(i, { position: "0x0" }));
            run(monLua(e, { position: "auto" }));
        }

        refreshTimer.restart();
    }

    function cycle() {
        const idx = root.modes.indexOf(root.mode);
        apply(root.modes[(idx + 1) % root.modes.length]);
    }

    Timer {
        id: refreshTimer
        interval: 500
        onTriggered: HyprConfig.refresh()
    }
}
