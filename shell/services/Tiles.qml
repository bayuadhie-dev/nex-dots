pragma Singleton

import QtQuick
import Quickshell

// The switches of the Control Center: which exist, and which are shown in what order
Singleton {
    id: root

    readonly property var all: [
        { key: "wifi", title: "Wi-Fi", icon: "wifi" },
        { key: "bluetooth", title: "Bluetooth", icon: "bluetooth" },
        { key: "dnd", title: "Do not disturb", icon: "do_not_disturb_on" },
        { key: "keepAwake", title: "Keep awake", icon: "visibility" },
        { key: "darkMode", title: "Dark mode", icon: "dark_mode" },
        { key: "powerMode", title: "Power profile", icon: "balance" },
        { key: "screenshot", title: "Screenshot", icon: "screenshot_region" },
        { key: "record", title: "Record", icon: "screen_record" },
        { key: "mic", title: "Microphone", icon: "mic" },
        { key: "project", title: "Screen project", icon: "cast" },
        { key: "fanProfile", title: "Fan profile", icon: "mode_fan" },
        { key: "kbdBacklight", title: "Keyboard backlight", icon: "keyboard" },
        { key: "chargeFull", title: "Charge to 100%", icon: "battery_charging_full" },
        { key: "assistant", title: "Assistant", icon: "smart_toy" }
    ]
    readonly property var keys: Settings.quickSettings.tiles.split(",").map(k => k.trim()).filter(k => info(k))

    function info(key) { return all.find(t => t.key === key) ?? null; }
    function save(list) { Settings.quickSettings.tiles = list.join(","); }
    function available(key) {
        switch (key) {
        case "wifi": return Wifi.available;
        case "bluetooth": return BluetoothStatus.available;
        case "mic": return Audio.micReady;
        case "project": return Project.available;
        case "fanProfile": return AsusFan.available;
        case "kbdBacklight": return KbdBacklight.available;
        case "chargeFull": return Battery.available;
        }
        return info(key) !== null;
    }
}
