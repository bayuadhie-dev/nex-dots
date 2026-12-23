import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

// The to-do list, moved to where you are already looking. It lived in the
// bottom-left hover corner, which meant remembering it was there and
// travelling to the one corner of the screen nothing else uses.
ColumnLayout {
    id: root

    property bool active: false

    readonly property var open: Reminders.items.filter(i => !i.done)
    readonly property var done: Reminders.items.filter(i => i.done)
    // Done items sink, so the list reads as "what is left" from the top.
    readonly property var ordered: open.concat(done)

    onActiveChanged: if (active) entry.forceActiveFocus();

    spacing: Theme.spacing.sm

    RowLayout {
        Layout.fillWidth: true

        Words {
            quiet: true
            Layout.fillWidth: true
            text: Reminders.items.length === 0 ? "Reminders"
                : root.open.length === 0 ? "All done"
                : root.open.length + " to do"
            font.weight: Font.DemiBold
        }

        Words {
            visible: root.done.length > 0
            text: "Clear " + root.done.length + " done"
            font.pixelSize: Theme.font.small
            color: clearMouse.containsMouse ? Colors.primary : Colors.outline

            MouseArea {
                id: clearMouse
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Reminders.clearDone()
            }
        }
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        Words {
            anchors.centerIn: parent
            visible: Reminders.items.length === 0
            text: "Nothing on the list"
            font.pixelSize: Theme.font.small
            color: Qt.alpha(Colors.textOnSurfaceVariant, 0.7)
        }

        ListView {
            anchors.fill: parent
            visible: Reminders.items.length > 0
            clip: true
            spacing: 2
            model: root.ordered

            // Items arrive from the side they were typed into and leave by
            // shrinking away. Without this a tick re-sorts the whole list
            // in one frame and you lose track of the row you just touched.
            add: Transition {
                NumberAnimation {
                    properties: "x"
                    from: -24
                    duration: Theme.anim.medium
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.anim.emphasizedDecel
                }
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.anim.medium
                }
            }

            remove: Transition {
                NumberAnimation {
                    property: "opacity"
                    to: 0
                    duration: Theme.anim.fast
                }
                NumberAnimation {
                    property: "scale"
                    to: 0.9
                    duration: Theme.anim.fast
                }
            }

            // The rows that had to move out of the way. This is the one
            // that actually makes a tick legible: the row sinks past the
            // others instead of teleporting to the bottom.
            displaced: Transition {
                NumberAnimation {
                    properties: "x,y"
                    duration: Theme.anim.medium
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.anim.emphasizedDecel
                }
            }

            move: Transition {
                NumberAnimation {
                    properties: "x,y"
                    duration: Theme.anim.medium
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.anim.emphasizedDecel
                }
            }

            delegate: Rectangle {
                id: row

                required property var modelData

                width: ListView.view.width
                implicitHeight: 34
                radius: Theme.radius.small
                color: rowMouse.containsMouse ? Colors.surfaceContainer : "transparent"

                Behavior on color {
                    ColorAnimation { duration: Theme.anim.fast }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spacing.xs
                    anchors.rightMargin: Theme.spacing.xs
                    spacing: Theme.spacing.sm

                    // The box is the control, and it is the whole row's
                    // left edge — a 16px target you have to hit exactly is
                    // the wrong one for a list you tick off in passing.
                    Rectangle {
                        implicitWidth: 18
                        implicitHeight: 18
                        radius: 5
                        color: row.modelData.done ? Colors.primary : "transparent"
                        border.width: row.modelData.done ? 0 : 2
                        border.color: rowMouse.containsMouse ? Colors.primary : Colors.outline
                        scale: rowMouse.pressed ? 0.85 : 1

                        Behavior on color {
                            ColorAnimation { duration: Theme.anim.fast }
                        }

                        Behavior on border.color {
                            ColorAnimation { duration: Theme.anim.fast }
                        }

                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.anim.fast
                                easing.type: Easing.OutBack
                                easing.overshoot: Theme.anim.overshoot
                            }
                        }

                        // The tick lands rather than appears — it is the
                        // one moment of reward the whole panel has.
                        Text {
                            anchors.centerIn: parent
                            text: "check"
                            font.family: Theme.font.icons
                            font.pixelSize: 13
                            color: Colors.textOnPrimary
                            scale: row.modelData.done ? 1 : 0

                            Behavior on scale {
                                NumberAnimation {
                                    duration: Theme.anim.medium
                                    easing.type: Easing.OutBack
                                    easing.overshoot: Theme.anim.overshoot * 1.6
                                }
                            }
                        }
                    }

                    Words {
                        Layout.fillWidth: true
                        text: row.modelData.text
                        elide: Text.ElideRight
                        font.pixelSize: Theme.font.small
                        font.strikeout: row.modelData.done
                        color: row.modelData.done
                            ? Qt.alpha(Colors.textOnSurfaceVariant, 0.6)
                            : Colors.textOnSurface
                    }

                    Text {
                        visible: rowMouse.containsMouse
                        text: "close"
                        font.family: Theme.font.icons
                        font.pixelSize: Theme.font.large
                        color: killMouse.containsMouse ? Colors.errorColor : Colors.outline

                        MouseArea {
                            id: killMouse
                            anchors.fill: parent
                            anchors.margins: -5
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Reminders.remove(row.modelData.id)
                        }
                    }
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    anchors.rightMargin: 28
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Reminders.toggle(row.modelData.id)
                }
            }
        }
    }

    Field {
        id: entry
        hint: "Add a reminder…"
        onAccepted: { Reminders.add(text); clear(); }     // keeps the focus: lists come in bursts
    }
}
