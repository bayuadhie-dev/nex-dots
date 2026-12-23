import QtQuick
import qs.theme

// Pill switch: accent when on.
Rectangle {
    id: root
    property bool checked: false
    signal toggled()

    implicitWidth: 48
    implicitHeight: 28
    radius: height / 2
    color: checked ? Ink.accent : Ink.tint(0.16)
    Behavior on color { ColorAnimation { duration: Ink.medium } }

    Rectangle {
        width: 22; height: 22; radius: 7
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        color: root.checked ? Ink.textOnAccent : "white"
        Behavior on x { NumberAnimation { duration: Ink.medium; easing.type: Easing.OutBack } }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggled()
    }
}
