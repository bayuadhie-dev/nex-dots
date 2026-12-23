pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth

Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property bool scanning: adapter?.discovering ?? false

    readonly property var known: adapter ? adapter.devices.values.filter(d => d.name !== "") : []
    readonly property var paired: known.filter(d => d.paired || d.bonded).sort((a, b) => b.connected - a.connected || a.name.localeCompare(b.name))
    readonly property var nearby: known.filter(d => !d.paired && !d.bonded && d.name !== d.address.replace(/:/g, "-")).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var device: paired.find(d => d.connected) ?? null
    readonly property bool connected: device !== null
    readonly property string deviceName: device?.name ?? ""
    readonly property string icon: !enabled ? "bluetooth_disabled" : connected ? "bluetooth_connected" : "bluetooth"

    function toggle() { if (adapter) adapter.enabled = !adapter.enabled; }
    function scan(on) { if (enabled) adapter.discovering = on; }
    function activate(d) { if (d.connected) d.disconnect(); else d.connect(); }

    // Pairing alone does not connect: trust it and go on as soon as it is paired
    property var courting: null
    function pair(d) { courting = d; d.trusted = true; d.pair(); }
    Connections {
        target: root.courting
        function onPairedChanged() { if (root.courting?.paired) { root.courting.connect(); root.courting = null; } }
    }

    // BlueZ names its icons after freedesktop; these are the ones worth telling apart
    function iconFor(d) {
        const k = d?.icon ?? "";
        const m = { headset: "headset_mic", headphones: "headphones", phone: "smartphone", keyboard: "keyboard", mouse: "mouse", gaming: "sports_esports",
                    computer: "computer", audio: "speaker", camera: "photo_camera", printer: "print", video: "tv" };
        return m[Object.keys(m).find(x => k.includes(x))] ?? "bluetooth";
    }
}
