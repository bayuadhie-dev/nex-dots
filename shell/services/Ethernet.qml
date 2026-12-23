pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

// The cable. Quickshell knows whether it is in; the address comes from `ip`.
Singleton {
    id: root

    readonly property var wire: {
        const all = Networking.devices.values.filter(d => d.type === DeviceType.Wired);
        return all.find(d => d.connected) ?? all.find(d => d.hasLink) ?? all[0] ?? null;
    }
    readonly property string device: wire?.name ?? ""
    readonly property bool available: wire !== null
    readonly property bool connected: wire?.connected ?? false
    readonly property bool unplugged: available && !connected && !(wire?.hasLink ?? false)
    readonly property string address: wire?.address ?? ""
    readonly property string speed: (wire?.linkSpeed ?? 0) > 0 ? wire.linkSpeed + " Mb/s" : ""
    readonly property string connection: wire?.network?.name ?? ""
    readonly property string status: !available ? "No port" : connected ? "Connected" : unplugged ? "No cable" : "Not connected"
    readonly property string icon: connected ? "lan" : "settings_ethernet"
    property string ip: ""

    onConnectedChanged: refresh()
    onDeviceChanged: refresh()
    function refresh() { ip = ""; if (connected) ask.running = true; }
    function connect() { Quickshell.execDetached(["nmcli", "device", "connect", device]); }
    function disconnect() { wire?.disconnect(); }

    Process {
        id: ask
        command: ["ip", "-j", "-4", "addr", "show", "dev", root.device]
        stdout: StdioCollector { onStreamFinished: root.ip = Settings.parse(text, [])[0]?.addr_info?.[0]?.local ?? "" }
    }
}
