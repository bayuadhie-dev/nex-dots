pragma Singleton

import QtQuick
import Quickshell

// Pomodoro focus timer. endsAt is an epoch-seconds deadline persisted to
// Settings, so remaining recomputes correctly across a shell restart instead
// of resetting.
Singleton {
    id: root

    readonly property int workMinutes: Settings.pomodoro.workMinutes
    readonly property int breakMinutes: Settings.pomodoro.breakMinutes
    readonly property string phase: Settings.pomodoro.phase
    readonly property bool running: Settings.pomodoro.running

    property real nowSeconds: Date.now() / 1000
    readonly property real remaining: running ? Math.max(0, Settings.pomodoro.endsAt - nowSeconds) : Settings.pomodoro.endsAt

    function format(seconds) {
        const s = Math.max(0, Math.round(seconds));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    readonly property string remainingText: format(remaining)

    function durationFor(phase) {
        return (phase === "work" ? workMinutes : breakMinutes) * 60;
    }

    function start() {
        const base = running ? remaining : (Settings.pomodoro.endsAt > 0 ? Settings.pomodoro.endsAt : durationFor(phase));
        Settings.pomodoro.endsAt = nowSeconds + base;
        Settings.pomodoro.running = true;
    }

    function pause() {
        if (running) Settings.pomodoro.endsAt = remaining;
        Settings.pomodoro.running = false;
    }

    function toggle() {
        if (running) pause();
        else start();
    }

    function reset() {
        Settings.pomodoro.running = false;
        Settings.pomodoro.endsAt = durationFor(phase);
    }

    function advance() {
        const next = phase === "work" ? "break" : "work";
        Settings.pomodoro.phase = next;
        Settings.pomodoro.endsAt = durationFor(next);
        Settings.pomodoro.running = false;
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            root.nowSeconds = Date.now() / 1000;
            if (root.running && root.remaining <= 0) root.advance();
        }
    }

    // Never touch Settings before the file has loaded: an early write makes
    // the adapter flush its defaults over the real settings.json.
    function seed() {
        if (!Settings.ready) return;
        if (Settings.pomodoro.endsAt <= 0 && !Settings.pomodoro.running)
            Settings.pomodoro.endsAt = durationFor(phase);
    }

    Connections {
        target: Settings
        function onReadyChanged() { root.seed(); }
    }

    Component.onCompleted: seed()
}
