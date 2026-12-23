import QtQuick
import Quickshell.Widgets
import qs.services
import qs.theme

// One app in the taskbar: icon, running/active indicator, hover label.
Item {
    id: root

    required property string modelData
    property string screenName: ""
    readonly property var app: Dock.apps[modelData] ?? null
    readonly property int windowCount: app?.windows.length ?? 0
    readonly property bool active: app?.active ?? false
    readonly property bool launching: Dock.launching[modelData] !== undefined
    readonly property bool allMinimized: { Dock.minimizedSet; return windowCount > 0 && (app?.windows ?? []).every(w => Dock.isMinimized(w)); }
    signal hint(Item target, string text)

    width: 58
    height: 58

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: 10
        color: mouse.pressed ? Ink.glassPress : root.active ? Ink.tint(0.12) : "transparent"
        border.width: root.active ? 1 : 0
        border.color: Ink.stroke
        Behavior on color { ColorAnimation { duration: Ink.fast } }
    }

    AppIcon {
        id: icon
        anchors.centerIn: parent
        size: 30
        plain: true
        glyph: root.app?.entry ? AppGlyph.forEntry(root.app.entry) : AppGlyph.glyph("", root.modelData, root.app?.name ?? "", "")
        opacity: root.allMinimized ? 0.55 : 1
        scale: mouse.pressed ? 0.86 : 1
        Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }

        SequentialAnimation on y {
            running: root.launching
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { from: icon.y; to: icon.y - 5; duration: 260; easing.type: Easing.OutQuad }
            NumberAnimation { to: icon.y; duration: 260; easing.type: Easing.InQuad }
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        height: 4
        radius: 2
        width: root.active ? 20 : 6
        color: root.active ? Ink.accentHi : Ink.textDim
        opacity: root.windowCount > 0 ? 1 : 0
        Behavior on width { NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }
        Behavior on opacity { NumberAnimation { duration: Ink.medium } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onContainsMouseChanged: root.hint(containsMouse ? root : null, root.app?.name ?? "")
        onClicked: m => {
            if (m.button === Qt.MiddleButton) Dock.launch(root.modelData);
            else if (m.button === Qt.RightButton) Look.openAppMenu(root.modelData, root.screenName, root.mapToItem(null, root.width / 2, 0).x);
            else Dock.activate(root.modelData);
        }
    }
}
