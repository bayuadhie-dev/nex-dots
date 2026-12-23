pragma Singleton

import QtQuick
import Quickshell

// Do not disturb: notifications are kept for later, urgent ones still show
Singleton {
    readonly property bool enabled: Settings.notifications.doNotDisturb
    readonly property string icon: enabled ? "do_not_disturb_on" : "notifications"
    function toggle() { Settings.notifications.doNotDisturb = !enabled; }
}
