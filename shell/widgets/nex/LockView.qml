import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Session lock with the lock screen on every monitor.
Scope {
    WlSessionLock {
        locked: Lock.wanted

        WlSessionLockSurface {
            color: "#061a4a"
            LockSceneView { anchors.fill: parent }
        }
    }
}
