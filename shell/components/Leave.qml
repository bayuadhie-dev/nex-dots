import QtQuick

// Says when the pointer, having been here once, has gone for good
Item {
    id: root
    property bool active: false
    property bool hovered: false
    property int patience: 550
    signal dismissed()

    property bool visited: false
    onActiveChanged: { visited = false; wait.stop(); }
    onHoveredChanged: {
        if (hovered) { visited = true; wait.stop(); }
        else if (active && visited) wait.restart();
    }
    Timer { id: wait; interval: root.patience; onTriggered: if (root.active && !root.hovered) root.dismissed() }
}
