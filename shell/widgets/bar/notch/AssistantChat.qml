import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.theme

// The notch's expanded face: the assistant conversation, rendered inline
// inside the island rather than in a separate popup window.
ColumnLayout {
    id: root

    property bool open: false

    // Nothing said yet. The panel is 400px tall either way, so this is the
    // difference between an empty state and an empty slab.
    readonly property bool blank: Assistant.available
        && Assistant.messages.length === 0
        && Assistant.error === ""

    function focusInput() {
        input.forceActiveFocus();
    }

    spacing: Theme.spacing.sm

    Words {
        quiet: true
        Layout.fillWidth: true
        visible: !Assistant.available
        wrapMode: Text.WordWrap
        text: "Claude Code CLI not found on PATH — install it to use the assistant."
    }

    Words {
        Layout.fillWidth: true
        visible: Assistant.error !== ""
        wrapMode: Text.WordWrap
        text: Assistant.error
        color: Colors.errorColor
        font.pixelSize: Theme.font.small
    }

    // The hint used to be a wrapped line jammed under the header with three
    // hundred pixels of nothing below it. It is the only thing on screen —
    // it belongs in the middle of that space, not above it.
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: root.blank

        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - Theme.spacing.lg * 2, 280)
            spacing: Theme.spacing.xs

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: "terminal"
                font.family: Theme.font.icons
                font.pixelSize: 32
                color: Qt.alpha(Colors.textOnSurfaceVariant, 0.45)
            }

            Words {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Theme.spacing.xs
                text: "Ask anything"
                font.weight: Font.DemiBold
            }

            Words {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: "If the answer is a command, you'll get it as a card to run or deny."
                color: Qt.alpha(Colors.textOnSurfaceVariant, 0.8)
                font.pixelSize: Theme.font.small
            }
        }
    }

    ListView {
        id: scrollback
        Layout.fillWidth: true
        Layout.fillHeight: !root.blank
        visible: !root.blank
        clip: true
        spacing: Theme.spacing.sm
        model: Assistant.messages
        onCountChanged: positionViewAtEnd()

        delegate: ColumnLayout {
            id: bubble
            required property var modelData

            width: ListView.view.width
            spacing: Theme.spacing.xs

            Rectangle {
                Layout.maximumWidth: scrollback.width * 0.9

                Layout.alignment: bubble.modelData.role === "user" ? Qt.AlignRight : Qt.AlignLeft
                implicitWidth: body.implicitWidth + Theme.spacing.md * 2
                implicitHeight: body.implicitHeight + Theme.spacing.sm * 2
                radius: Theme.radius.medium
                color: bubble.modelData.role === "user" ? Colors.primaryContainer
                    : Colors.surfaceContainer

                Words {
                    id: body
                    anchors.fill: parent
                    anchors.margins: Theme.spacing.sm
                    wrapMode: Text.WordWrap
                    text: bubble.modelData.text
                    color: bubble.modelData.role === "user" ? Colors.textOnPrimaryContainer
                        : Colors.textOnSurface
                    font.pixelSize: Theme.font.small
                }
            }

            Rectangle {
                visible: (bubble.modelData.command ?? "") !== ""
                Layout.fillWidth: true
                implicitHeight: cmdColumn.implicitHeight + Theme.spacing.md
                radius: Theme.radius.medium
                color: Colors.surfaceContainerHighest
                border.width: 1
                border.color: Colors.outlineVariant

                ColumnLayout {
                    id: cmdColumn
                    anchors.fill: parent
                    anchors.margins: Theme.spacing.sm
                    spacing: Theme.spacing.sm

                    Text {
                        Layout.fillWidth: true
                        text: bubble.modelData.command ?? ""
                        wrapMode: Text.WrapAnywhere
                        font.family: Theme.font.mono
                        font.pixelSize: Theme.font.small
                        color: Colors.textOnSurface
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spacing.sm

                        Words {
                            Layout.fillWidth: true
                            text: bubble.modelData.status === "ran" ? "Ran ✓"
                                : bubble.modelData.status === "errored" ? "Failed"
                                : bubble.modelData.status === "denied" ? "Denied"
                                : bubble.modelData.status === "running" ? "Running…"
                                : ""
                            color: bubble.modelData.status === "errored" ? Colors.errorColor : Colors.textOnSurfaceVariant
                            font.pixelSize: Theme.font.small
                        }

                        WordButton {
                            visible: bubble.modelData.status === "pending"
                            text: "Deny"
                            onClicked: Assistant.deny(bubble.modelData.id)
                        }

                        WordButton {
                            visible: bubble.modelData.status === "pending"
                            text: "Run"
                            filled: true
                            onClicked: Assistant.run(bubble.modelData.id)
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.sm

        Field {
            id: input
            enabled: Assistant.available && !Assistant.busy
            hint: Assistant.busy ? "Thinking…" : "Ask Claude…"
            onAccepted: { Assistant.send(text); clear(); }
        }

        IconButton {
            implicitWidth: Theme.button.size
            implicitHeight: Theme.button.size
            icon: Assistant.messages.length > 0 ? "delete_sweep" : "send"
            onClicked: {
                if (Assistant.messages.length > 0 && input.text.trim() === "") Assistant.clear();
                else {
                    Assistant.send(input.text);
                    input.text = "";
                }
            }
        }
    }
}
