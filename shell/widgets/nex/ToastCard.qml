import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// One notification: slate card, app icon, name and time on top,
// then the title and up to three lines of body. Hover pauses, click opens.
Item {
    id: root

    required property string modelData
    readonly property string key: modelData
    readonly property var group: { Notifications.revision; return Notifications.group(key); }
    readonly property var info: group?.data ?? null
    readonly property bool leaving: Notifications.leaving.includes(key)
    readonly property var live: { Notifications.revision; return Notifications.live(key); }
    readonly property var actions: (live?.actions ?? []).filter(a => a.identifier !== "default").slice(0, 3)
    readonly property real arrivedAt: group && group.entries.length > 0 ? group.entries[group.entries.length - 1].time : Date.now()
    property bool entered: false

    width: 384
    height: leaving ? 0 : card.height + 10
    clip: false
    Behavior on height { NumberAnimation { duration: Ink.medium; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

    Component.onCompleted: entered = true

    onLeavingChanged: if (leaving) finishTimer.restart()
    Timer {
        id: finishTimer
        interval: Ink.medium + 20
        onTriggered: Notifications.finish(root.key)
    }

    function ago(t) {
        Time.now;
        const s = Math.floor((Date.now() - t) / 1000);
        if (s < 45) return "now";
        if (s < 3600) return Math.floor(s / 60) + "m";
        return Qt.formatTime(new Date(t), Time.use24h ? "HH:mm" : "h:mm AP");
    }

    Item {
        id: card
        width: parent.width
        height: body.implicitHeight + 28
        opacity: root.entered && !root.leaving ? 1 : 0
        x: root.leaving ? 60 : root.entered ? 0 : 40
        Behavior on opacity { NumberAnimation { duration: Ink.medium } }
        Behavior on x { NumberAnimation { duration: Ink.slow; easing.type: Easing.BezierSpline; easing.bezierCurve: Ink.glide } }

        RectangularShadow {
            anchors.fill: bg
            radius: bg.radius
            blur: 22
            offset.y: 4
            color: Qt.rgba(0, 0, 0, 0.25)
        }

        Rectangle {
            id: bg
            anchors.fill: parent
            radius: Ink.cardRadius
            color: mouse.containsMouse ? Ink.cardHover : Ink.glassStrong
            border.width: 1
            border.color: Notifications.isUrgent(root.info) ? Qt.rgba(1, 0.37, 0.34, 0.6) : Ink.stroke
            Behavior on color { ColorAnimation { duration: Ink.fast } }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onContainsMouseChanged: Notifications.paused = containsMouse
            onClicked: m => {
                if (m.button === Qt.LeftButton) Notifications.activate(root.key);
                else Notifications.dismiss(root.key);
            }
        }

        RowLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            Item {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 6
                    color: "transparent"
                    visible: (root.info?.image ?? "") !== ""
                    Image {
                        anchors.fill: parent
                        source: root.info?.image ?? ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(76, 76)
                        asynchronous: true
                    }
                }
                AppIcon {
                    anchors.centerIn: parent
                    size: 38
                    visible: (root.info?.image ?? "") === ""
                    glyph: {
                        const d = root.info?.data ?? root.info ?? {};
                        const e = DesktopEntries.heuristicLookup(d.desktopEntry || d.appName || "");
                        return e ? AppGlyph.forEntry(e) : AppGlyph.glyph(d.appIcon || "", d.desktopEntry || "", d.appName || "", "");
                    }
                }
                LIcon {
                    anchors.centerIn: parent
                    visible: false
                    name: "notifications"; size: 24; filled: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    LText {
                        Layout.fillWidth: true
                        text: root.info?.appName || "Notification"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Ink.textDim
                    }
                    Rectangle {
                        visible: (root.group?.count ?? 1) > 1
                        width: countLabel.implicitWidth + 10; height: 16; radius: 8
                        color: Ink.field
                        LText { id: countLabel; anchors.centerIn: parent; text: root.group?.count ?? ""; font.pixelSize: 11 }
                    }
                    LText {
                        visible: !mouse.containsMouse
                        text: root.ago(root.arrivedAt)
                        font.pixelSize: 12
                        color: Ink.textFaint
                    }
                    LButton {
                        visible: mouse.containsMouse
                        width: 22; height: 22
                        icon: "close"; iconSize: 15
                        base: Ink.field
                        onClicked: Notifications.dismiss(root.key)
                    }
                }

                LText {
                    Layout.fillWidth: true
                    text: root.info?.summary ?? ""
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    visible: text !== ""
                }

                Text {
                    Layout.fillWidth: true
                    text: root.info?.body ?? ""
                    visible: text !== ""
                    color: Ink.text
                    opacity: 0.86
                    font.family: Ink.font
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    lineHeight: 1.1
                }

                Row {
                    Layout.topMargin: 6
                    visible: root.actions.length > 0
                    spacing: 6
                    Repeater {
                        model: root.actions
                        Rectangle {
                            required property var modelData
                            height: 28
                            width: actionText.implicitWidth + 20
                            radius: 8
                            color: actionMouse.containsMouse ? Ink.tint(0.16) : Ink.field
                            LText { id: actionText; anchors.centerIn: parent; text: modelData.text; font.pixelSize: 12; font.weight: Font.Medium }
                            MouseArea {
                                id: actionMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { modelData.invoke(); Notifications.dismiss(root.key); }
                            }
                        }
                    }
                }
            }
        }
    }
}
