import QtQuick
import qs.theme

// A small lock-screen reading (LockTelemetry): icon, mono label, optional signal-style meter.
Row {
    id: chip
    property string icon: ""
    property string label: ""
    property real level: -1
    spacing: 7
    LIcon { name: chip.icon; size: 15; color: "white"; anchors.verticalCenter: parent.verticalCenter }
    LLabel { text: chip.label; font.pixelSize: 9; color: "white"; anchors.verticalCenter: parent.verticalCenter }
    Row {
        visible: chip.level >= 0
        spacing: 2
        anchors.verticalCenter: parent.verticalCenter
        height: 12
        Repeater {
            model: 5
            Rectangle {
                required property int index
                width: 3; height: 4 + index * 2; radius: 1
                y: 12 - height
                color: index < Math.round(chip.level * 5) ? "white" : Qt.rgba(1, 1, 1, 0.13)
            }
        }
    }
}
