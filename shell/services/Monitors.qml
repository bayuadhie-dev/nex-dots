pragma Singleton

import QtQuick
import Quickshell

// Monitors for panels that draw with the GPU all the time (Atrium, Melt, Singularity, Strata).
// `Variants { model: Quickshell.screens }` tears a panel down the moment its monitor is unplugged,
// in the middle of drawing, and that crashes the shell. Here a panel is first told that its
// monitor is `gone` (it stops drawing) and removed a little later.
// Every plugged monitor gets its own key, also when the same one comes back.
Singleton {
    id: root

    property var keys: []
    property var gone: []
    // key -> { screen, name, width, height }; changed in place on purpose, so that no binding
    // hears of it: a panel keeps what it was made with
    readonly property var table: ({})
    property int count: 0

    function sync() {
        const now = Quickshell.screens;
        const dead = keys.filter(k => !now.some(s => s === table[k].screen));
        const fresh = now.filter(s => !keys.some(k => !dead.includes(k) && table[k].screen === s)).map(s => {
            const k = s.name + "#" + count++;
            table[k] = { screen: s, name: s.name, width: s.width, height: s.height };
            return k;
        });
        gone = dead;
        if (fresh.length) keys = keys.concat(fresh);
        if (dead.length) sweep.restart();
    }
    Timer {
        id: sweep
        interval: 300
        onTriggered: {
            const dead = root.gone;
            root.keys = root.keys.filter(k => !dead.includes(k));
            root.gone = [];
            for (const k of dead) delete root.table[k];
        }
    }
    Connections { target: Quickshell; function onScreensChanged() { root.sync(); } }
    Component.onCompleted: sync()
}
