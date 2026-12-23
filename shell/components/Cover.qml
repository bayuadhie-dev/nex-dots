import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.widgets.nex

// A picture with round corners, or an icon while there is none
ClippingRectangle {
    id: root

    property string source: ""
    property string icon: "album"
    property int edge: 168                      // pixels to decode

    radius: Ink.cardRadius
    color: Colors.primaryContainer
    LIcon { anchors.centerIn: parent; visible: pic.status !== Image.Ready; name: root.icon; size: root.width * 0.42; color: Colors.textOnPrimaryContainer }
    Image {
        id: pic
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(root.edge, root.edge)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
}
