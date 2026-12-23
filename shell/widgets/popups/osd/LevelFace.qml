import QtQuick
import qs.components
import qs.services
import qs.theme
import qs.widgets.nex

// Volume or brightness inside the notch: icon, line, number
Row {
    id: root

    property string kind: "volume"
    readonly property bool light: kind === "brightness"
    spacing: 12

    LIcon { anchors.verticalCenter: parent.verticalCenter; name: root.light ? "brightness_6" : Audio.icon; size: 20; color: Colors.textOnSurface }
    Slider {
        anchors.verticalCenter: parent.verticalCenter
        width: 130
        value: root.light ? Brightness.level : Audio.muted ? 0 : Audio.volume
        onMoved: if (root.light) Brightness.setBrightness(value); else Audio.setVolume(value)
    }
    DotText { anchors.verticalCenter: parent.verticalCenter; width: 40; text: root.light ? Brightness.percent : Audio.muted ? 0 : Audio.percent; font.pixelSize: 20; color: Colors.textOnSurface }
}
