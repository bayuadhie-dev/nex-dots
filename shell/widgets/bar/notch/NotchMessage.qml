import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.components
import qs.services
import qs.theme

// The message the drop was announcing, shown inside the notch once the bead
// has been reabsorbed. Reply is offered only when the sending app actually
// advertises inline reply — otherwise the button would do nothing.
ColumnLayout {
    id: root

    // NOT `data`: that is QtObject's own children list, and shadowing it
    // silently breaks the layout.
    property var message: null
    property string notificationKey: ""
    property bool canReply: false
    property string replyPlaceholder: ""

    // Typing is opt-in: the panel appears without taking the keyboard, and
    // only asks for it once you choose to reply.
    property bool replying: false

    signal opened()
    signal closed()
    signal sent(string text)

    function focusInput() {
        input.forceActiveFocus();
    }

    function reset() {
        replying = false;
        input.text = "";
    }

    spacing: Theme.spacing.md

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.md

        Item {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 36
            implicitHeight: 36

            Rectangle { anchors.fill: parent; radius: Ink.pillRadius; color: Colors.primaryContainer }

            IconImage {
                anchors.centerIn: parent
                visible: source !== ""
                implicitSize: Theme.button.iconSize
                source: root.message ? Notifications.iconFor(root.message) : ""
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: 1

            Words {
                Layout.fillWidth: true
                text: root.message?.summary ?? ""
                elide: Text.ElideRight
                maximumLineCount: 1
                font.pixelSize: Theme.font.large
                font.weight: Font.DemiBold
            }

            Words {
                quiet: true
                Layout.fillWidth: true
                text: root.message?.appName ?? ""
                elide: Text.ElideRight
            }
        }

        IconButton {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 28
            implicitHeight: 28
            icon: "close"
            onClicked: root.closed()
        }
    }

    Words {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.message?.body ?? ""
        wrapMode: Text.WordWrap
        elide: Text.ElideRight
        maximumLineCount: 3
    }

    // ---- reply ----
    RowLayout {
        Layout.fillWidth: true
        visible: root.replying
        spacing: Theme.spacing.sm

        Field {
            id: input
            hint: root.replyPlaceholder || "Reply…"
            onAccepted: if (text.trim() !== "") root.sent(text)
        }

        IconButton {
            implicitWidth: Theme.button.size
            implicitHeight: Theme.button.size
            icon: "send"
            onClicked: if (input.text.trim() !== "") root.sent(input.text)
        }
    }

    // ---- actions ----
    RowLayout {
        Layout.fillWidth: true
        visible: !root.replying
        spacing: Theme.spacing.sm

        Item { Layout.fillWidth: true }

        WordButton {
            text: "Open"
            onClicked: root.opened()
        }

        WordButton {
            // Hidden rather than disabled when the app offers no inline
            // reply: a button that cannot do its job is worse than none.
            visible: root.canReply
            text: "Reply"
            filled: true
            onClicked: {
                root.replying = true;
                root.focusInput();
            }
        }
    }
}
