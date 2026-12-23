pragma Singleton

import QtQuick
import Quickshell

Singleton {
    readonly property date now: tick.date
    readonly property bool use24h: Settings.clock.use24h
    readonly property string time: Qt.formatTime(now, use24h ? "HH:mm" : "h:mm AP")
    readonly property string date: now.toLocaleDateString(Qt.locale("en_US"), "ddd d MMM")

    SystemClock { id: tick; precision: SystemClock.Minutes }
}
