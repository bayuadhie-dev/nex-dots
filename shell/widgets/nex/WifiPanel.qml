import QtQuick
import QtQuick.Layouts
import qs.services
import qs.theme

// Control Center's Wi-Fi page (the › on the Wi-Fi tile), like Windows 11 quick settings:
// pick a network right here. A secured network you have not used opens a password field
// in its row; the connected one offers Disconnect and Forget. Scans while it is shown.
Item {
    id: root

    property bool active: false
    property bool page: false         // in the settings window, which has its own title
    signal back()

    property string openName: ""      // the row that is expanded
    implicitHeight: col.implicitHeight

    // scan only while the page is shown
    Binding { target: Wifi; property: "scanning"; value: root.active; when: root.active; restoreMode: Binding.RestoreValue }
    onActiveChanged: if (!active) openName = ""

    // a password that worked: fold the row up again
    Connections {
        target: Wifi
        function onSsidChanged() { if (Wifi.ssid !== "" && Wifi.ssid === root.openName) root.openName = ""; }
    }

    // Rows keyed by network name, so a scan reorders/updates them without rebuilding a row
    // (which would throw away a password being typed)
    ListModel { id: netModel }
    function sync() {
        const want = Wifi.networks.map(n => n.name);
        for (let i = netModel.count - 1; i >= 0; i--)
            if (want.indexOf(netModel.get(i).name) < 0) netModel.remove(i);
        for (let i = 0; i < want.length; i++) {
            let at = -1;
            for (let j = 0; j < netModel.count; j++) if (netModel.get(j).name === want[i]) { at = j; break; }
            if (at < 0) netModel.insert(i, { name: want[i] });
            else if (at !== i) netModel.move(at, i, 1);
        }
    }
    Connections { target: Wifi; function onNetworksChanged() { root.sync(); } }
    Component.onCompleted: sync()

    function statusOf(n) {
        if (Wifi.pending === n.name) return "Connecting…";
        if (n.connected) return "Connected" + (Wifi.secured(n) ? ", secured" : "");
        if (n.known) return "Saved";
        return Wifi.secured(n) ? "Secured" : "Open";
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 10

        // header
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            LButton { icon: "arrow_back"; visible: !root.page; onClicked: root.back() }
            LText {
                Layout.fillWidth: true
                text: root.page ? "" : "Wi-Fi"
                font.pixelSize: Ink.large
                font.weight: Font.Bold
            }
            // scanning: a small spinning arc
            LIcon {
                name: "progress_activity"
                size: 18
                color: Ink.textDim
                visible: root.active && Wifi.enabled
                RotationAnimation on rotation { running: root.active && Wifi.enabled; loops: Animation.Infinite; from: 0; to: 360; duration: 1100 }
            }
            LSwitch { checked: Wifi.enabled; onToggled: Wifi.toggle() }
        }

        LText {
            Layout.fillWidth: true
            visible: !Wifi.enabled
            text: "Wi-Fi is off."
            color: Ink.textDim
            Layout.topMargin: 8
            Layout.bottomMargin: 8
        }
        LText {
            Layout.fillWidth: true
            visible: Wifi.enabled && Wifi.networks.length === 0
            text: "Looking for networks…"
            color: Ink.textDim
            Layout.topMargin: 8
            Layout.bottomMargin: 8
        }

        // networks
        Flickable {
            id: list
            Layout.fillWidth: true
            visible: Wifi.enabled && Wifi.networks.length > 0
            Layout.preferredHeight: Math.min(rows.implicitHeight, 380)
            contentHeight: rows.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            Column {
                id: rows
                width: list.width
                spacing: 4

                Repeater {
                    model: netModel

                    Rectangle {
                        id: row
                        required property string name
                        required property int index
                        readonly property var net: Wifi.networks.find(n => n.name === row.name) ?? ({ name: row.name, connected: false, known: false, signalStrength: 0, security: 0 })
                        readonly property bool open: root.openName === net.name
                        readonly property bool askPassword: open && !net.connected && Wifi.needsPassword(net)
                        width: rows.width
                        height: body.implicitHeight + 16
                        radius: 8
                        color: net.connected ? Qt.rgba(Ink.accent.r, Ink.accent.g, Ink.accent.b, 0.16)
                             : open || hover.containsMouse ? Ink.tint(0.10) : "transparent"
                        Behavior on color { ColorAnimation { duration: Ink.fast } }
                        Behavior on height { NumberAnimation { duration: Ink.medium; easing.type: Easing.OutCubic } }
                        clip: true

                        // rows drift in one after another when the page opens
                        opacity: 0
                        property real shift: 10
                        transform: Translate { y: row.shift }
                        Component.onCompleted: rowIn.start()
                        SequentialAnimation {
                            id: rowIn
                            PauseAnimation { duration: Math.max(0, Math.min(row.index, 8)) * 30 }
                            ParallelAnimation {
                                NumberAnimation { target: row; property: "opacity"; to: 1; duration: 220 }
                                NumberAnimation { target: row; property: "shift"; to: 0; duration: 320; easing.type: Easing.OutCubic }
                            }
                        }

                        MouseArea {
                            id: hover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (row.net.connected || Wifi.needsPassword(row.net)) {
                                    root.openName = row.open ? "" : row.net.name;
                                    if (row.askPassword) pw.forceActiveFocus();
                                } else {
                                    root.openName = "";
                                    Wifi.connect(row.net);
                                }
                            }
                        }

                        ColumnLayout {
                            id: body
                            x: 10; y: 8
                            width: parent.width - 20
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                LIcon {
                                    name: Wifi.strengthIcon(row.net)
                                    size: 20
                                    filled: true
                                    color: row.net.connected ? Ink.accent : Ink.text
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    LText {
                                        Layout.fillWidth: true
                                        text: row.net.name
                                        elide: Text.ElideRight
                                        font.weight: row.net.connected ? Font.DemiBold : Font.Normal
                                    }
                                    LText {
                                        Layout.fillWidth: true
                                        text: root.statusOf(row.net)
                                        font.pixelSize: Ink.small
                                        color: Ink.textDim
                                    }
                                }
                                LIcon { visible: Wifi.secured(row.net); name: "lock"; size: 15; color: Ink.textDim }
                            }

                            // connected: Disconnect / Forget
                            RowLayout {
                                Layout.fillWidth: true
                                visible: row.open && row.net.connected
                                spacing: 8
                                Item { Layout.fillWidth: true }
                                Pill { text: "Forget"; onClicked: { Wifi.forget(row.net); root.openName = ""; } }
                                Pill { text: "Disconnect"; strong: true; onClicked: { Wifi.disconnect(); root.openName = ""; } }
                            }

                            // not known and secured: the password, right here
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: row.askPassword
                                spacing: 6
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 38
                                    radius: 7
                                    color: Ink.field
                                    border.width: 1
                                    border.color: pw.activeFocus ? Ink.accent : Ink.stroke
                                    TextInput {
                                        id: pw
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 40
                                        verticalAlignment: TextInput.AlignVCenter
                                        echoMode: show.on ? TextInput.Normal : TextInput.Password
                                        color: Ink.text
                                        font.family: Ink.font
                                        font.pixelSize: Ink.normal
                                        clip: true
                                        onAccepted: if (text !== "") Wifi.connect(row.net, text)
                                        Keys.onEscapePressed: root.openName = ""
                                    }
                                    LText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: 12
                                        visible: pw.text === ""
                                        text: "Network password"
                                        color: Ink.textFaint
                                    }
                                    LButton {
                                        id: show
                                        property bool on: false
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 32; height: 32
                                        iconSize: 17
                                        icon: on ? "visibility_off" : "visibility"
                                        onClicked: on = !on
                                    }
                                }
                                LText {
                                    Layout.fillWidth: true
                                    visible: Wifi.error !== "" && Wifi.pending === ""
                                    text: Wifi.error
                                    wrapMode: Text.Wrap
                                    font.pixelSize: Ink.small
                                    color: Ink.danger
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Item { Layout.fillWidth: true }
                                    Pill { text: "Cancel"; onClicked: root.openName = "" }
                                    Pill {
                                        text: Wifi.pending === row.net.name ? "Connecting…" : "Connect"
                                        strong: true
                                        onClicked: if (pw.text !== "") Wifi.connect(row.net, pw.text)
                                    }
                                }
                                onVisibleChanged: if (visible) { pw.text = ""; pw.forceActiveFocus(); }
                            }
                        }
                    }
                }
            }
        }

        // footer
        LText {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: !root.page
            text: "More Wi-Fi settings"
            color: Ink.accent
            font.pixelSize: Ink.small
            font.weight: Font.DemiBold
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: GlobalStates.openSettings("connections", "wifi", true)
            }
        }
    }

    // small text button used in the rows
    component Pill: Rectangle {
        id: pill
        property string text: ""
        property bool strong: false
        signal clicked()
        implicitWidth: label.implicitWidth + 24
        implicitHeight: 30
        radius: 8
        color: strong ? (pm.containsMouse ? Ink.accentHi : Ink.accent) : (pm.containsMouse ? Ink.tint(0.16) : Ink.tint(0.10))
        Behavior on color { ColorAnimation { duration: Ink.fast } }
        LText {
            id: label
            anchors.centerIn: parent
            text: pill.text
            font.pixelSize: Ink.small
            font.weight: Font.DemiBold
            color: pill.strong ? Ink.textOnAccent : Ink.text
        }
        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pill.clicked() }
    }
}
