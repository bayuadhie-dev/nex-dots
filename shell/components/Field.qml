import QtQuick
import QtQuick.Layouts
import qs.theme

// One line to type in, in a capsule that lights up while it has the keyboard.
TextInput {
    id: line
    property string hint: ""

    Layout.fillWidth: true
    Layout.preferredHeight: Theme.button.size
    leftPadding: Theme.spacing.md; rightPadding: leftPadding
    verticalAlignment: Text.AlignVCenter
    selectByMouse: true; clip: true
    font { family: Theme.font.family; pixelSize: Theme.font.small }
    color: Colors.textOnSurface; selectionColor: Colors.primary; selectedTextColor: Colors.textOnPrimary

    Rectangle {
        z: -1; anchors.fill: line; radius: height / 2
        color: line.activeFocus ? Colors.surfaceContainerHighest : Colors.surfaceContainer
        border { width: line.activeFocus ? 2 : 1; color: line.activeFocus ? Colors.primary : Colors.outlineVariant }
        Behavior on color { ColorAnimation { duration: Theme.anim.fast } }
    }
    // stays while the field has focus: it is focused the moment it appears
    Words {
        quiet: true; text: line.hint; visible: line.text === ""
        x: line.leftPadding; width: line.width - 2 * x; elide: Text.ElideRight
        anchors.verticalCenter: line.verticalCenter
    }
}
