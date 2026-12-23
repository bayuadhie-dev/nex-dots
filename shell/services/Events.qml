pragma Singleton

import QtQuick
import Quickshell

// The small nudges: volume, brightness, charger, low battery. `current` is what to show now.
Singleton {
    id: root

    property string current: ""
    property bool held: false                   // the pointer is on it: keep it

    property bool settled: false                // what changes while everything starts up is not news
    Timer { interval: 2500; running: true; onTriggered: root.settled = true }
    Timer { id: fade; onTriggered: if (root.held) restart(); else root.current = "" }

    function pop(name, ms) {
        const wanted = { volume: "eventVolume", brightness: "eventBrightness", charger: "eventCharger", lowBattery: "eventLowBattery" }[name];
        if (!settled || (wanted && !Settings.bar[wanted])) return;
        current = name;
        fade.interval = ms || Settings.bar.osdDuration;
        fade.restart();
    }

    readonly property string loudness: Audio.ready ? (Audio.sink?.name ?? "") + "|" + Audio.percent + Audio.muted : ""
    property string sinkWas: ""
    onLoudnessChanged: {
        const at = loudness.split("|")[0];
        if (at !== "" && at === sinkWas) pop("volume");       // another output having another volume is not a change
        sinkWas = at;
    }
    readonly property int glow: Brightness.percent
    onGlowChanged: if (Brightness.available) pop("brightness")

    readonly property bool plugged: Battery.pluggedIn
    onPluggedChanged: if (Battery.available) pop("charger", 2600)
    readonly property bool low: Battery.low
    onLowChanged: {
        if (!low) return;
        pop("lowBattery", 5000);
        if (settled && Settings.bar.eventLowBattery)
            Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Battery", "-i", "battery-caution", "Battery low", `${Battery.percent}% left. Plug in the charger.`]);
    }
}
