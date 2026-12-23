import QtQuick
import qs.components
import qs.services
import qs.theme
import qs.widgets.nex

// One setting: what it is on the left, how to change it on the right.
// Pages.js says which; anything else can put its own control in as `side`.
Rectangle {
    id: root

    required property var row                   // see Pages.js
    property Component side: null
    readonly property var now: row.group ? Settings[row.group][row.key] : undefined
    function put(v) { Settings[row.group][row.key] = v; }
    signal clicked()

    implicitHeight: Math.max(58, words.height + 22)
    radius: Ink.cardRadius
    color: over.hovered ? Ink.tint(0.07) : Ink.tint(0.035)
    Behavior on color { ColorAnimation { duration: Ink.fast } }

    HoverHandler { id: over }
    TapHandler { onTapped: { if (root.row.kind === "switch") root.put(!root.now); root.clicked(); } }

    LIcon { x: 16; anchors.verticalCenter: parent.verticalCenter; name: root.row.icon; size: 20; color: Ink.textDim }
    Column {
        id: words
        x: 50; anchors.verticalCenter: parent.verticalCenter
        width: parent.width - 50 - slot.width - 32
        spacing: 2
        LText { width: parent.width; text: root.row.title; font.pixelSize: 14; elide: Text.ElideRight }
        LText { width: parent.width; visible: text !== ""; text: root.row.note ?? ""; font.pixelSize: 12; color: Ink.textDim; wrapMode: Text.Wrap }
    }
    Loader {
        id: slot
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        sourceComponent: root.side ?? { "switch": onoff, number: amount, choice: choice, text: field }[root.row.kind] ?? null
    }

    Component { id: onoff; LSwitch { checked: root.now; onToggled: root.put(!root.now) } }
    Component { id: choice; Choice { dark: false; options: root.row.options.map(o => o[1]); currentIndex: root.row.options.findIndex(o => o[0] === root.now); onSelected: i => root.put(root.row.options[i][0]) } }
    Component {
        id: amount
        Row {
            spacing: 10
            function step(by) {
                const r = root.row, v = Math.round((root.now + by * r.step) / r.step) * r.step;
                root.put(Number(Math.max(r.min, Math.min(r.max, v)).toFixed(3)));
            }
            LButton { icon: "remove"; iconSize: 17; implicitWidth: 30; implicitHeight: 30; base: Ink.field; enabled: root.now > root.row.min; opacity: enabled ? 1 : 0.4; onClicked: parent.step(-1) }
            LText {
                anchors.verticalCenter: parent.verticalCenter
                width: 58; horizontalAlignment: Text.AlignHCenter
                text: Number((root.now * (root.row.scale ?? 1)).toFixed(2)) + (root.row.unit ? " " + root.row.unit : "")
                font.pixelSize: 13
            }
            LButton { icon: "add"; iconSize: 17; implicitWidth: 30; implicitHeight: 30; base: Ink.field; enabled: root.now < root.row.max; opacity: enabled ? 1 : 0.4; onClicked: parent.step(1) }
        }
    }
    Component {
        id: field
        Rectangle {
            implicitWidth: 230; implicitHeight: 34; radius: Ink.pillRadius
            color: Ink.field; border { width: 1; color: input.activeFocus ? Ink.strokeStrong : "transparent" }
            TextInput {
                id: input
                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true; selectByMouse: true
                text: root.now
                color: Ink.text; selectionColor: Ink.text; selectedTextColor: Ink.textInverse
                font { family: Ink.font; pixelSize: 13 }
                onEditingFinished: if (text !== root.now) root.put(text.trim())
                LText { anchors.verticalCenter: parent.verticalCenter; visible: input.text === ""; text: root.row.hint ?? ""; font.pixelSize: 13; color: Ink.textFaint }
            }
        }
    }
}
