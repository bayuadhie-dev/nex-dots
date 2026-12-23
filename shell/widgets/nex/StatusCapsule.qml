import QtQuick
import qs.services
import qs.theme

// Network, sound and battery as a plain row (dot-pixel: no outline, no pill).
// Click opens the Control Center.
Rectangle {
    id: root

    property string screenName: ""
    readonly property bool open: GlobalStates.quickSettingsOpen && GlobalStates.isOn(screenName)

    readonly property string netIcon: Wifi.connected ? Wifi.icon
        : Ethernet.connected ? "settings_ethernet"
        : Wifi.enabled ? "wifi_find" : "wifi_off"

    readonly property string batteryIcon: {
        if (!Battery.available) return "";
        if (Battery.charging || Battery.pluggedIn) return "battery_charging_full";
        const lvl = Battery.level;
        if (lvl > 0.92) return "battery_full";
        return "battery_" + Math.max(0, Math.min(6, Math.floor(lvl * 7))) + "_bar";
    }

    width: row.implicitWidth + 30
    height: 44
    radius: 10
    color: open ? Ink.tint(0.14) : mouse.containsMouse ? Ink.glassHover : "transparent"
    Behavior on color { ColorAnimation { duration: Ink.fast } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 12

        LIcon { name: root.netIcon; size: 22; filled: true; anchors.verticalCenter: parent.verticalCenter }
        LIcon { name: Audio.icon; size: 23; filled: true; anchors.verticalCenter: parent.verticalCenter }
        LIcon {
            visible: BluetoothStatus.connected
            name: "bluetooth_connected"; size: 21; anchors.verticalCenter: parent.verticalCenter
        }
        LIcon {
            visible: Dnd.enabled
            name: "do_not_disturb_on"; size: 21; filled: true; anchors.verticalCenter: parent.verticalCenter
        }
        Row {
            visible: Battery.available
            spacing: 3
            anchors.verticalCenter: parent.verticalCenter
            LIcon {
                name: root.batteryIcon; size: 22; filled: true
                color: Battery.low ? Ink.danger : Ink.text
                anchors.verticalCenter: parent.verticalCenter
            }
            DotText {
                text: Battery.percent + "%"
                font.pixelSize: 20
                font.features: ({ "tnum": 1 })
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: GlobalStates.toggleQuickSettings(root.screenName)
    }
}
