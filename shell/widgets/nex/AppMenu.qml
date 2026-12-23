import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// Right-click menu of the taskbar, like Windows 11's. On an app (key = its id): : the app, its open windows (click to
// go there, × to close one), New window, Pin/Unpin, Close window(s). Opened by AppButton
// through Look.openAppMenu and shown above the button by PopupsView.
Item {
    id: root

    readonly property string key: Look.appMenuKey
    // On the taskbar's empty space (key "@taskbar"): Task Manager, Task View, Personalize,
    // Taskbar settings
    readonly property bool barMode: key === "@taskbar"
    readonly property var app: key !== "" && !barMode ? Dock.apps[key] ?? null : null
    readonly property var wins: app?.windows ?? []
    readonly property bool pinned: key !== "" && !barMode && Dock.isPinned(key)

    width: 284
    height: col.implicitHeight + 16

    function close() { Look.closeAppMenu(); }

    GlassCard { anchors.fill: parent }
    function titleOf(w) { return w?.title || w?.lastIpcObject?.title || app?.name || ""; }

    ColumnLayout {
        id: col
        x: 8; y: 8
        width: root.width - 16
        spacing: 2

        // the taskbar itself
        MenuRow {
            visible: root.barMode
            icon: "monitoring"
            text: "Task Manager"
            onActivated: { Quickshell.execDetached(["missioncenter"]); root.close(); }
        }
        MenuRow {
            visible: root.barMode
            icon: "view_carousel"
            text: "Task View"
            onActivated: { root.close(); GlobalStates.toggleOverview(Look.appMenuScreen); }
        }
        MenuRow {
            visible: root.barMode
            icon: "palette"
            text: "Personalize"
            onActivated: { root.close(); Look.togglePersonalize(Look.appMenuScreen); }
        }
        MenuRow {
            visible: root.barMode
            icon: "settings"
            text: "Taskbar settings"
            onActivated: { root.close(); GlobalStates.openSettings("bar", "", true); }
        }

        // the app
        RowLayout {
            visible: !root.barMode
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            spacing: 10
            AppIcon { size: 26; plain: true; glyph: root.app?.entry ? AppGlyph.forEntry(root.app.entry) : AppGlyph.glyph("", root.app?.key ?? "", root.app?.name ?? "", "") }
            LText {
                Layout.fillWidth: true
                text: root.app?.name ?? ""
                elide: Text.ElideRight
                font.weight: Font.DemiBold
            }
        }

        // its windows
        Repeater {
            model: root.wins.length > 1 ? root.wins : []
            MenuRow {
                required property var modelData
                icon: Dock.isMinimized(modelData) ? "minimize" : modelData.activated ? "radio_button_checked" : "web_asset"
                text: root.titleOf(modelData)
                closable: true
                onActivated: { Dock.isMinimized(modelData) ? Dock.restore(modelData) : Dock.focusWindow(modelData); root.close(); }
                onCloseClicked: Dock.closeWindow(modelData)
            }
        }
        Rectangle {
            visible: root.wins.length > 1
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            color: Ink.stroke
        }

        MenuRow {
            visible: !root.barMode && root.app?.entry !== null && root.app?.entry !== undefined
            icon: "add"
            text: root.wins.length > 0 ? "New window" : "Open"
            onActivated: { Dock.launch(root.key); root.close(); }
        }
        MenuRow {
            visible: !root.barMode
            icon: root.pinned ? "keep_off" : "keep"
            text: root.pinned ? "Unpin from taskbar" : "Pin to taskbar"
            onActivated: { Dock.togglePin(root.key); root.close(); }
        }
        MenuRow {
            visible: !root.barMode && root.wins.length > 0
            icon: "close"
            text: root.wins.length > 1 ? "Close all windows" : "Close window"
            danger: true
            onActivated: { Dock.closeAll(root.key); root.close(); }
        }
    }

    component MenuRow: Rectangle {
        id: row
        property string icon: ""
        property string text: ""
        property bool closable: false
        property bool danger: false
        signal activated()
        signal closeClicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 38
        radius: 7
        color: hov.hovered ? Ink.tint(0.10) : "transparent"
        Behavior on color { ColorAnimation { duration: Ink.fast } }
        HoverHandler { id: hov }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: row.activated()
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 4
            spacing: 10
            LIcon { name: row.icon; size: 18; color: row.danger ? Ink.danger : Ink.text }
            LText {
                Layout.fillWidth: true
                text: row.text
                elide: Text.ElideRight
                color: row.danger ? Ink.danger : Ink.text
            }
            LButton {
                visible: row.closable && hov.hovered
                icon: "close"
                iconSize: 16
                width: 30; height: 30
                onClicked: row.closeClicked()
            }
        }
    }
}
