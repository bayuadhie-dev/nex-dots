pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Networking

Singleton {
    id: root

    readonly property var device: Networking.devices.values.find(d => d.type === DeviceType.Wifi && d.mode !== WifiDeviceMode.AccessPoint)
        ?? Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property bool available: device !== null
    readonly property bool enabled: Networking.wifiEnabled
    // one row for every name, the one in use first, then the known ones, then by strength
    readonly property var networks: (device?.networks.values ?? []).filter(n => n.name !== "")
        .sort((a, b) => b.connected - a.connected || b.known - a.known || b.signalStrength - a.signalStrength)
        .filter((n, i, all) => all.findIndex(o => o.name === n.name) === i)
    readonly property var network: networks.find(n => n.connected) ?? null
    readonly property bool connected: network !== null
    readonly property string ssid: network?.name ?? ""
    readonly property string icon: !enabled ? "wifi_off" : connected ? strengthIcon(network) : "wifi_find"

    property bool scanning: false               // set by whoever shows the list
    Binding { target: root.device; property: "scannerEnabled"; value: root.scanning; when: root.device !== null }

    function toggle() { Networking.wifiEnabled = !Networking.wifiEnabled; }
    function strength(n) { return n?.signalStrength ?? 0; }
    function strengthIcon(n) { return ["signal_wifi_0_bar", "network_wifi_1_bar", "network_wifi_2_bar", "network_wifi_3_bar", "signal_wifi_4_bar"][Math.min(4, Math.ceil(strength(n) * 4.4 - 0.2))] ?? "wifi"; }
    function secured(n) { return n?.security !== undefined && n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe; }
    function needsPassword(n) { return secured(n) && !n.known; }

    // One attempt at a time. A network that refuses a new password is forgotten again,
    // or the next try would silently use the wrong one.
    property string pending: ""
    property string error: ""
    property var trying: null
    property bool fresh: false

    function connect(n, password) {
        error = "";
        fresh = !n.known;
        trying = n;
        pending = n.name;
        patience.restart();
        if (password) n.connectWithPsk(password);
        else n.connect();
    }
    function disconnect() { network?.disconnect(); }
    function forget(n) { n?.forget?.(); }
    function giveUp(why) {
        const n = trying;
        pending = ""; trying = null; error = why;
        patience.stop();
        if (fresh) n?.forget?.();
    }

    Connections {
        target: root.trying
        function onConnectedChanged() { if (root.trying?.connected) { root.pending = ""; root.trying = null; patience.stop(); } }
        function onConnectionFailed(reason) { root.giveUp(root.secured(root.trying) ? "Could not connect. Check the password." : "Could not connect."); }
    }
    Timer { id: patience; interval: 30000; onTriggered: root.giveUp("No answer from the network.") }
}
