import QtQuick
import QtQuick.Layouts
import qs.services
import qs.theme
import qs.widgets.nex

// Quick controls right in the notch.
ColumnLayout {
    id: root
    property bool active: false
    spacing: 10

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: 10
        rowSpacing: 10

        LToggle { Layout.fillWidth: true; icon: Wifi.enabled ? (Wifi.connected ? Wifi.icon : "wifi_find") : "wifi_off"; title: "Wi-Fi"; subtitle: Wifi.connected ? Wifi.ssid : Wifi.enabled ? "On" : "Off"; on: Wifi.enabled; onClicked: Wifi.toggle() }
        LToggle { Layout.fillWidth: true; icon: BluetoothStatus.icon; title: "Bluetooth"; subtitle: BluetoothStatus.connected ? BluetoothStatus.deviceName : BluetoothStatus.enabled ? "On" : "Off"; on: BluetoothStatus.enabled; onClicked: BluetoothStatus.toggle() }
        LToggle { Layout.fillWidth: true; icon: Dnd.icon; title: "Do not disturb"; subtitle: Dnd.enabled ? "On" : "Off"; on: Dnd.enabled; onClicked: Dnd.toggle() }
        LToggle { Layout.fillWidth: true; icon: Look.windowsDark ? "dark_mode" : "light_mode"; title: "Dark mode"; subtitle: Look.windowsDark ? "On" : "Off"; on: Look.windowsDark; onClicked: Look.setWindowsDark(!Look.windowsDark) }
        LToggle { Layout.fillWidth: true; icon: Audio.micIcon; title: "Microphone"; subtitle: Audio.micMuted ? "Muted" : "On"; on: !Audio.micMuted; onClicked: Audio.toggleMic() }
        LToggle { Layout.fillWidth: true; icon: KeepAwake.icon; title: "Keep awake"; subtitle: KeepAwake.enabled ? "On" : "Off"; on: KeepAwake.enabled; onClicked: KeepAwake.toggle() }
    }

    LSlider {
        Layout.fillWidth: true
        icon: Audio.icon
        value: Audio.muted ? 0 : Audio.volume
        onMoved: v => { if (Audio.muted && v > 0) Audio.toggleMute(); Audio.setVolume(v); }
        onIconClicked: Audio.toggleMute()
    }
    LSlider {
        Layout.fillWidth: true
        visible: Brightness.available
        icon: "light_mode"
        value: Brightness.level
        onMoved: v => Brightness.setBrightness(Math.max(0.02, v))
    }
}
