import QtQuick
import QtQuick.Layouts
import qs.services
import qs.theme

// Panel buttons for the expanded notch, sitting in the header strip rather
// than on a row of their own: a full-width tab bar made the notch read as a
// small app window, and cost a row of height on every panel.
RowLayout {
    id: root

    property var tabs: []
    property int currentIndex: 0
    // 0..1 from the notch, so the buttons can arrive in sequence instead of
    // all at once — the same staging the panel sections use.
    property real reveal: 1

    signal selected(int index)

    function stage(index) {
        const start = Math.min(0.5, index * 0.1);
        const t = Math.max(0, Math.min(1, (reveal - start) / (1 - start)));
        return t * t * (3 - 2 * t);
    }

    spacing: Theme.spacing.xs

    Repeater {
        model: root.tabs

        Rectangle {
            id: tab

            required property var modelData
            required property int index
            readonly property bool active: index === root.currentIndex

            implicitWidth: Theme.button.size - Theme.spacing.xs
            implicitHeight: Theme.button.size - Theme.spacing.xs
            radius: height / 2

            readonly property real entry: root.stage(index)
            opacity: entry
            // Arrives with a small rise and settle rather than just fading.
            scale: (mouse.pressed ? 0.88 : 1) * (0.82 + 0.18 * entry)
            transform: Translate { y: (1 - tab.entry) * 8 }

            Behavior on scale {
                NumberAnimation {
                    duration: Theme.anim.fast
                    easing.type: Easing.OutBack
                    easing.overshoot: Theme.anim.overshoot
                }
            }
            color: active ? Colors.primaryContainer
                : mouse.containsMouse ? Colors.surfaceContainerHigh
                : "transparent"

            Behavior on color {
                ColorAnimation { duration: Theme.anim.fast }
            }

            Text {
                anchors.centerIn: parent
                text: tab.modelData.icon
                font.family: Theme.font.icons
                font.pixelSize: Theme.button.iconSize - 2
                color: tab.active ? Colors.textOnPrimaryContainer : Colors.textOnSurfaceVariant
            }

            // A small dot marks tabs with something worth looking at.
            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 5
                readonly property bool lit: !tab.active && (tab.modelData.badge ?? false)
                visible: scale > 0.01
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: Colors.primary
                scale: lit ? 1 : 0

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.anim.medium
                        easing.type: Easing.OutBack
                        easing.overshoot: Theme.anim.overshoot * 2
                    }
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.selected(tab.index)
            }
        }
    }
}
