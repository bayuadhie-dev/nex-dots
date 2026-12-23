pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

// Per-app focused-time tracking (today + a rolling window), persisted to
// Settings.screenTime.daily as {"YYYY-MM-DD": {"appClass": seconds}}.
Singleton {
    id: root

    readonly property int keepDays: 14

    property var daily: ({})
    property string currentClass: ""

    function today() {
        return new Date().toISOString().slice(0, 10);
    }

    function load() {
        try {
            const data = JSON.parse(Settings.screenTime.daily);
            root.daily = (data && typeof data === "object") ? data : {};
        } catch (e) {
            root.daily = {};
        }
        prune();
    }

    function prune() {
        const cutoff = Date.now() - keepDays * 86400000;
        const next = {};
        for (const date in root.daily) {
            if (Date.parse(date) >= cutoff || date === today()) next[date] = root.daily[date];
        }
        root.daily = next;
    }

    function persist() {
        // Writing before the settings file has loaded would make the adapter
        // flush its defaults over the real settings.json.
        if (!Settings.ready) return;
        Settings.screenTime.daily = JSON.stringify(root.daily);
    }

    function tick() {
        if (currentClass === "") return;
        const date = today();
        const day = Object.assign({}, root.daily[date] ?? {});
        day[currentClass] = (day[currentClass] ?? 0) + 1;
        root.daily = Object.assign({}, root.daily, { [date]: day });
    }

    function topToday(limit) {
        const day = root.daily[today()] ?? {};
        return Object.keys(day)
            .map(k => ({ cls: k, seconds: day[k] }))
            .sort((a, b) => b.seconds - a.seconds)
            .slice(0, limit ?? 5);
    }

    function setClass(cls) {
        root.currentClass = cls ?? "";
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: root.tick()
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        onTriggered: root.persist()
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activewindow") {
                const cls = event.data.split(",")[0];
                root.setClass(cls);
            }
        }
    }

    Connections {
        target: Settings
        function onReadyChanged() { root.load(); }
    }

    Component.onCompleted: if (Settings.ready) load()
}
