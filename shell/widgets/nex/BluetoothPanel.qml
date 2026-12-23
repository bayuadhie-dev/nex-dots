import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import qs.services
import qs.theme

// Control Center's Bluetooth page (the › on the Bluetooth tile), the sibling of WifiPanel:
// your devices (click to connect / disconnect, battery when the device reports it, forget)
// and, while the page is open, devices nearby to pair.
Item {
    id: root

    property bool active: false
    property bool page: false         // in the settings window, which has its own title
    signal back()

    implicitHeight: col.implicitHeight

    // look for devices only while the page is shown
    onActiveChanged: BluetoothStatus.scan(active)
    Connections {
        target: BluetoothStatus
        function onEnabledChanged() { if (root.active) BluetoothStatus.scan(true); }
    }

    function statusOf(d) {
        if (d.state === BluetoothDeviceState.Connecting) return "Connecting…";
        if (d.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…";
        if (d.connected) return "Connected" + (d.batteryAvailable ? " · " + Math.round(d.battery * 100) + "%" : "");
        return "Not connected";
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            LButton { icon: "arrow_back"; visible: !root.page; onClicked: root.back() }
            LText {
                Layout.fillWidth: true
                text: root.page ? "" : "Bluetooth"
                font.pixelSize: Ink.large
                font.weight: Font.Bold
            }
            LIcon {
                name: "progress_activity"
                size: 18
                color: Ink.textDim
                visible: BluetoothStatus.scanning
                RotationAnimation on rotation { running: BluetoothStatus.scanning; loops: Animation.Infinite; from: 0; to: 360; duration: 1100 }
            }
            LSwitch { checked: BluetoothStatus.enabled; onToggled: BluetoothStatus.toggle() }
        }

        LText {
            Layout.fillWidth: true
            visible: !BluetoothStatus.enabled
            text: "Bluetooth is off."
            color: Ink.textDim
            Layout.topMargin: 8
            Layout.bottomMargin: 8
        }

        Flickable {
            id: list
            Layout.fillWidth: true
            visible: BluetoothStatus.enabled
            Layout.preferredHeight: Math.min(rows.implicitHeight, 400)
            contentHeight: rows.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Column {
                id: rows
                width: list.width
                spacing: 4

                Section { text: "Your devices"; visible: BluetoothStatus.paired.length > 0 }
                Repeater {
                    model: BluetoothStatus.paired
                    DeviceRow {
                        required property var modelData
                        device: modelData
                        subtitle: root.statusOf(modelData)
                        highlighted: modelData.connected
                        busy: modelData.state === BluetoothDeviceState.Connecting || modelData.state === BluetoothDeviceState.Disconnecting
                        canForget: true
                        onActivated: BluetoothStatus.activate(modelData)
                        onForgetClicked: modelData.forget()
                    }
                }

                Section { text: "Nearby"; topGap: BluetoothStatus.paired.length > 0 ? 10 : 0 }
                LText {
                    width: rows.width
                    visible: BluetoothStatus.nearby.length === 0
                    leftPadding: 10
                    bottomPadding: 6
                    text: BluetoothStatus.scanning ? "Looking… put your device in pairing mode." : "No devices found."
                    font.pixelSize: Ink.small
                    color: Ink.textDim
                }
                Repeater {
                    model: BluetoothStatus.nearby
                    DeviceRow {
                        required property var modelData
                        device: modelData
                        subtitle: modelData.pairing ? "Pairing…" : "Click to pair"
                        busy: modelData.pairing
                        onActivated: if (!modelData.pairing) BluetoothStatus.pair(modelData)
                    }
                }
            }
        }

        LText {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: !root.page
            text: "More Bluetooth settings"
            color: Ink.accent
            font.pixelSize: Ink.small
            font.weight: Font.DemiBold
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: GlobalStates.openSettings("connections", "bluetooth", true)
            }
        }
    }

    component Section: LText {
        property real topGap: 0
        width: rows.width
        leftPadding: 10
        topPadding: topGap
        bottomPadding: 2
        font.family: Ink.mono
        font.pixelSize: 11
        font.letterSpacing: 1.4
        font.capitalization: Font.AllUppercase
        color: Ink.textDim
    }

    component DeviceRow: Rectangle {
        id: row
        property var device
        property string subtitle: ""
        property bool highlighted: false
        property bool busy: false
        property bool canForget: false
        signal activated()
        signal forgetClicked()

        width: rows.width
        height: 52
        radius: 8
        color: highlighted ? Qt.rgba(Ink.accent.r, Ink.accent.g, Ink.accent.b, 0.16)
             : hov.hovered ? Ink.tint(0.10) : "transparent"
        Behavior on color { ColorAnimation { duration: Ink.fast } }

        HoverHandler { id: hov }      // stays true over the forget button too
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.activated()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 6
            spacing: 10
            LIcon {
                name: BluetoothStatus.iconFor(row.device)
                size: 20
                filled: true
                color: row.highlighted ? Ink.accent : Ink.text
                // connecting: it pulses
                SequentialAnimation on opacity {
                    running: row.busy
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    NumberAnimation { to: 0.35; duration: 450 }
                    NumberAnimation { to: 1; duration: 450 }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                LText {
                    Layout.fillWidth: true
                    text: row.device ? row.device.name : ""
                    elide: Text.ElideRight
                    font.weight: row.highlighted ? Font.DemiBold : Font.Normal
                }
                LText {
                    Layout.fillWidth: true
                    text: row.subtitle
                    font.pixelSize: Ink.small
                    color: Ink.textDim
                }
            }
            LButton {
                visible: row.canForget && hov.hovered
                icon: "delete"
                iconSize: 17
                width: 32; height: 32
                onClicked: row.forgetClicked()
            }
        }
    }
}
