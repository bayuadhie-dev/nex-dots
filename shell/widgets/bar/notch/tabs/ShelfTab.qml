import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.components
import qs.services
import qs.widgets.nex
import qs.theme

// Things you're carrying: clipboard history, and a tray you can drag files
// onto to hold them while you go find where they belong.
ColumnLayout {
    id: root

    property bool active: false

    onActiveChanged: if (active) Clipboard.refresh()

    spacing: Theme.spacing.md

    // ---- drop tray ----
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Shelf.files.length > 0 ? 64 : 52
        radius: Theme.radius.medium
        color: drop.containsDrag ? Colors.primaryContainer : Colors.surfaceContainer
        border.width: drop.containsDrag ? 2 : 1
        border.color: drop.containsDrag ? Colors.primary : Colors.outlineVariant

        Behavior on color {
            ColorAnimation { duration: Theme.anim.fast }
        }
        Behavior on implicitHeight {
            NumberAnimation { duration: Theme.anim.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.anim.emphasizedDecel }
        }

        DropArea {
            id: drop
            anchors.fill: parent
            onDropped: event => {
                if (event.hasUrls) Shelf.add(event.urls);
            }
        }

        // Empty state: the invitation.
        RowLayout {
            anchors.centerIn: parent
            visible: Shelf.files.length === 0
            spacing: Theme.spacing.sm

            Text {
                text: "download"
                font.family: Theme.font.icons
                font.pixelSize: Theme.button.iconSize
                color: drop.containsDrag ? Colors.textOnPrimaryContainer : Colors.textOnSurfaceVariant
            }

            Words {
                text: drop.containsDrag ? "Drop to hold"
                    : Shelf.files.length > 0 ? "Drag a file out · right-click to copy · middle-click for its folder"
                    : "Drag files here"
                font.pixelSize: Theme.font.small
                color: drop.containsDrag ? Colors.textOnPrimaryContainer : Colors.textOnSurfaceVariant
            }
        }

        // Held files, as a row of chips you can drag back out.
        RowLayout {
            anchors.fill: parent
            anchors.margins: Theme.spacing.sm
            visible: Shelf.files.length > 0
            spacing: Theme.spacing.xs

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                orientation: ListView.Horizontal
                clip: true
                spacing: Theme.spacing.xs
                model: Shelf.files

                delegate: Rectangle {
                    id: chip
                    required property var modelData

                    width: Math.min(140, label.implicitWidth + 44)
                    height: ListView.view.height
                    radius: Theme.radius.medium
                    color: Colors.surfaceContainerHigh

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.spacing.sm
                        anchors.rightMargin: 2
                        spacing: Theme.spacing.xs

                        Text {
                            text: Shelf.iconFor(chip.modelData.name)
                            font.family: Theme.font.icons
                            font.pixelSize: Theme.font.normal
                            color: Colors.textOnSurfaceVariant
                        }

                        Words {
                            id: label
                            Layout.fillWidth: true
                            text: chip.modelData.name
                            elide: Text.ElideMiddle
                            maximumLineCount: 1
                            font.pixelSize: Theme.font.small
                        }

                        IconButton {
                            implicitWidth: 22
                            implicitHeight: 22
                            icon: "close"
                            onClicked: Shelf.remove(chip.modelData.path)
                        }
                    }

                    // Getting files back out: drag the chip into any app, click to open,
                    // right-click to copy the file, middle-click to show it in its folder
                    Drag.active: dragOut.active
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction
                    Drag.mimeData: ({ "text/uri-list": Shelf.uri(chip.modelData.path) + "\r\n" })
                    Drag.hotSpot.x: width / 2
                    Drag.hotSpot.y: height / 2

                    DragHandler {
                        id: dragOut
                        target: null
                        acceptedButtons: Qt.LeftButton
                    }
                    TapHandler {
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onTapped: (ev, button) => {
                            if (button === Qt.RightButton) Shelf.copyFile(chip.modelData.path);
                            else if (button === Qt.MiddleButton) Shelf.reveal(chip.modelData.path);
                            else Shelf.open(chip.modelData.path);
                        }
                    }
                    HoverHandler { cursorShape: dragOut.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor }
                    opacity: dragOut.active ? 0.5 : 1
                }
            }

            // everything on the shelf -> a Claude Code session (ClaudeSend)
            IconButton {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 28
                implicitHeight: 28
                icon: "auto_awesome"
                onClicked: ClaudeSend.sendFiles(Shelf.files.map(f => f.path))
            }

            IconButton {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 28
                implicitHeight: 28
                icon: "delete_sweep"
                onClicked: Shelf.clear()
            }
        }
    }

    // ---- clipboard ----
    RowLayout {
        Layout.fillWidth: true

        Words {
            quiet: true
            Layout.fillWidth: true
            text: "Clipboard"
            font.weight: Font.DemiBold
        }

        Words {
            text: "Clear"
            font.pixelSize: Theme.font.small
            color: clearMouse.containsMouse ? Colors.primary : Colors.outline

            MouseArea {
                id: clearMouse
                anchors.fill: parent
                anchors.margins: -Theme.spacing.xs
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Clipboard.wipeAll()
            }
        }
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        spacing: Theme.spacing.xs
        model: Clipboard.entries

        delegate: Rectangle {
            id: row
            required property var modelData

            width: ListView.view.width
            implicitHeight: Theme.clipboard.rowHeight
            radius: Theme.radius.medium
            color: rowHover.hovered ? Colors.surfaceContainerHigh : Colors.surfaceContainer

            HoverHandler { id: rowHover }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Theme.spacing.sm
                anchors.rightMargin: Theme.spacing.xs
                spacing: Theme.spacing.sm

                Text {
                    text: row.modelData.isImage ? "image" : "notes"
                    font.family: Theme.font.icons
                    font.pixelSize: Theme.font.normal
                    color: Colors.textOnSurfaceVariant
                }

                Words {
                    Layout.fillWidth: true
                    text: row.modelData.isImage ? "Image" : row.modelData.preview
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    font.pixelSize: Theme.font.small
                }

                IconButton {
                    implicitWidth: 26
                    implicitHeight: 26
                    icon: "close"
                    onClicked: Clipboard.remove(row.modelData.id)
                }
            }

            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: 28
                cursorShape: Qt.PointingHandCursor
                onClicked: Clipboard.copy(row.modelData.id)
            }
        }
    }
}
