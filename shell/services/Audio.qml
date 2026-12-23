pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode mic: Pipewire.defaultAudioSource

    readonly property bool ready: sink?.ready ?? false
    readonly property real volume: ready ? sink.audio?.volume ?? 0 : 0
    readonly property bool muted: ready && (sink.audio?.muted ?? false)
    readonly property int percent: Math.round(volume * 100)
    readonly property string icon: muted || percent === 0 ? "volume_off" : percent < 34 ? "volume_mute" : percent < 67 ? "volume_down" : "volume_up"

    readonly property bool micReady: mic?.ready ?? false
    readonly property bool micMuted: !micReady || (mic.audio?.muted ?? true)
    readonly property string micIcon: micMuted ? "mic_off" : "mic"

    readonly property var outputs: Pipewire.nodes.values.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property string outputName: sink ? label(sink) : "No output"
    readonly property string outputIcon: iconFor(sink)

    PwObjectTracker { objects: [root.sink, root.mic].concat(root.outputs).filter(n => n) }

    function label(n) { return n?.nickname || n?.description || n?.name || "Unknown"; }
    function isBluetooth(n) { return (n?.name ?? "").startsWith("bluez"); }
    function iconFor(n) {
        const s = ((n?.name ?? "") + " " + label(n)).toLowerCase();
        if (isBluetooth(n) || /head(set|phone)|earbud/.test(s)) return "headphones";
        if (/hdmi|displayport/.test(s)) return "tv";
        return /usb/.test(s) ? "usb" : "speaker";
    }

    function setVolume(v) {
        if (!ready) return;
        sink.audio.muted = false;
        sink.audio.volume = Math.max(0, Math.min(1, v));
    }
    function toggleMute() { if (ready) sink.audio.muted = !sink.audio.muted; }
    function toggleMic() { if (micReady) mic.audio.muted = !mic.audio.muted; }
    function setOutput(n) { Pipewire.preferredDefaultAudioSink = n; }

    // A headset that connects takes over the sound, once; after that the choice is the user's
    property string ears: ""
    readonly property PwNode wireless: outputs.find(n => isBluetooth(n)) ?? null
    onWirelessChanged: {
        const now = wireless?.name ?? "";
        if (now !== "" && now !== ears && Settings.sound.bluetoothFirst) setOutput(wireless);
        ears = now;
    }
}
