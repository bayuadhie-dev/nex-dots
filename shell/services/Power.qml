pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower

Singleton {
    id: root

    readonly property var ladder: [
        { is: PowerProfile.PowerSaver, name: "Power saver", icon: "energy_savings_leaf" },
        { is: PowerProfile.Balanced, name: "Balanced", icon: "balance" },
        { is: PowerProfile.Performance, name: "Performance", icon: "rocket_launch" }
    ].filter(p => p.is !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
    readonly property var step: ladder.find(p => p.is === PowerProfiles.profile) ?? ladder[0]
    readonly property string profileName: step.name
    readonly property string profileIcon: step.icon
    function cycleProfile() { PowerProfiles.profile = ladder[(ladder.indexOf(step) + 1) % ladder.length].is; }

    function lock() { Lock.lock(); }
    function suspend() { Lock.lock(); Quickshell.execDetached(["systemctl", "suspend"]); }
    function logout() { Hyprland.dispatch("hl.dsp.exit()"); }
    function reboot() { Quickshell.execDetached(["systemctl", "reboot"]); }
    function shutdown() { Quickshell.execDetached(["systemctl", "poweroff"]); }
}
