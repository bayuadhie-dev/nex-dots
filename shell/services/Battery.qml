pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.UPower

Singleton {
    readonly property UPowerDevice device: UPower.displayDevice
    readonly property bool available: (device?.ready ?? false) && device.isLaptopBattery
    readonly property real level: available ? device.percentage : 1
    readonly property int percent: Math.round(level * 100)
    readonly property bool pluggedIn: !UPower.onBattery
    readonly property bool charging: available && device.state === UPowerDeviceState.Charging
    readonly property bool full: available && (device.state === UPowerDeviceState.FullyCharged || percent >= 99)
    readonly property bool low: available && !pluggedIn && percent <= Settings.power.lowBattery
    readonly property real timeToEmpty: device?.timeToEmpty ?? 0      // seconds
    readonly property real timeToFull: device?.timeToFull ?? 0
}
