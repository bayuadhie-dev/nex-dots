import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.theme

// Control Center: your avatar and uptime,
// every tile in the order set in Settings > Bar > Right island, the sliders —
// opened from the status capsule.
GlassCard {
    id: root

    property string screenName: ""
    property string confirm: ""   // "restart" / "shutdown" waiting for a second click
    property string page: ""      // "" = the main page, "wifi" / "bluetooth" = pick a network / device
    readonly property bool wantsKeys: page === "wifi"   // a network password may be typed
    property real pageT: page === "" ? 0 : 1
    Behavior on pageT { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
    // back to the main page whenever the card closes
    Connections { target: GlobalStates; function onQuickSettingsOpenChanged() { if (!GlobalStates.quickSettingsOpen) root.page = ""; } }
    // From the screen, not the card's own window: that window is sized from this card,
    // so measuring it made the card shrink itself and hid most of the tiles.
    readonly property real maxHeight: (QsWindow.window?.screen?.height ?? 1000) - Ink.reserve - 24

    width: 392
    height: Math.min(maxHeight, (page === "wifi" ? wifiPage.implicitHeight : page === "bluetooth" ? btPage.implicitHeight : column.implicitHeight) + 32)
    clip: true

    // a page slides in from the right, the main page drifts out to the left
    property string shownPage: ""          // keeps the last page drawn while sliding back
    onPageChanged: if (page !== "") shownPage = page
    WifiPanel {
        id: wifiPage
        x: 16 + (1 - root.pageT) * 60
        y: 16
        width: root.width - 32
        opacity: root.shownPage === "wifi" ? root.pageT : 0
        visible: opacity > 0.01
        active: root.page === "wifi"
        onBack: root.page = ""
    }
    BluetoothPanel {
        id: btPage
        x: 16 + (1 - root.pageT) * 60
        y: 16
        width: root.width - 32
        opacity: root.shownPage === "bluetooth" ? root.pageT : 0
        visible: opacity > 0.01
        active: root.page === "bluetooth"
        onBack: root.page = ""
    }

    Timer {
        id: confirmReset
        interval: 3000
        onTriggered: root.confirm = ""
    }

    function guarded(name, action) {
        if (confirm === name) { confirm = ""; action(); return; }
        confirm = name;
        confirmReset.restart();
    }

    function close() { GlobalStates.closePopups(); }

    // ── Tiles: one place that knows what each key looks like and does ──
    function tileIcon(k) {
        switch (k) {
        case "wifi": return Wifi.enabled ? (Wifi.connected ? Wifi.icon : "wifi_find") : "wifi_off";
        case "bluetooth": return BluetoothStatus.icon;
        case "dnd": return Dnd.icon;
        case "darkMode": return Look.windowsDark ? "dark_mode" : "light_mode";
        case "record": return Recorder.recording ? "stop_circle" : "screen_record";
        case "screenshot": return "screenshot_region";
        case "powerMode": return Power.profileIcon;
        case "keepAwake": return KeepAwake.icon;
        case "mic": return Audio.micIcon;
        case "project": return Project.icons[Project.mode] ?? "cast";
        case "fanProfile": return AsusFan.icon;
        case "kbdBacklight": return KbdBacklight.icon;
        case "chargeFull": return "battery_charging_full";
        case "assistant": return "smart_toy";
        }
        return Tiles.info(k)?.icon ?? "circle";
    }
    function tileTitle(k) {
        switch (k) {
        case "wifi": return "Wi-Fi";
        case "dnd": return "Do not disturb";
        case "darkMode": return "Dark mode";
        case "kbdBacklight": return "Kbd backlight";
        }
        return Tiles.info(k)?.title ?? k;
    }
    function tileSubtitle(k) {
        switch (k) {
        case "wifi": return !Wifi.enabled ? "Off" : Wifi.connected ? Wifi.ssid : Ethernet.connected ? "Ethernet" : "Not connected";
        case "bluetooth": return !BluetoothStatus.enabled ? "Off" : BluetoothStatus.connected ? BluetoothStatus.deviceName : "On";
        case "dnd": return Dnd.enabled ? "On" : "Off";
        case "darkMode": return Look.windowsDark ? "Dark windows" : "Light windows";
        case "record": return !Recorder.recording ? "Off" : !Recorder.capturing ? "Starting" : Recorder.elapsedText;
        case "screenshot": return "Pick a region";
        case "powerMode": return Power.profileName;
        case "keepAwake": return KeepAwake.enabled ? "Screen stays on" : "Off";
        case "mic": return Audio.micMuted ? "Muted" : "On";
        case "project": return Project.labels[Project.mode] ?? "";
        case "fanProfile": return AsusFan.profile;
        case "kbdBacklight": return KbdBacklight.label;
        case "chargeFull": return "Bypass the 80% limit once";
        case "assistant": return Assistant.available ? "Ask or suggest a command" : "Claude Code CLI not found";
        }
        return "";
    }
    function tileOn(k) {
        switch (k) {
        case "wifi": return Wifi.enabled;
        case "bluetooth": return BluetoothStatus.enabled;
        case "dnd": return Dnd.enabled;
        case "darkMode": return Look.windowsDark;
        case "record": return Recorder.recording;
        case "powerMode": return Power.profileName !== "Balanced";
        case "keepAwake": return KeepAwake.enabled;
        case "mic": return !Audio.micMuted;
        case "project": return Project.mode !== "extend";
        case "fanProfile": return AsusFan.profile !== "Balanced";
        case "kbdBacklight": return KbdBacklight.level > 0;
        case "assistant": return GlobalStates.assistantOpen;
        }
        return false;
    }
    // tiles: Wi-Fi and Bluetooth as two big blocks, the rest as small square keys
    readonly property var shownTiles: Tiles.keys.filter(k => Tiles.available(k))
    readonly property var bigTiles: ["wifi", "bluetooth"].filter(k => shownTiles.includes(k))
    readonly property var smallTiles: shownTiles.filter(k => !bigTiles.includes(k))
    readonly property int perRow: 5
    readonly property int perPage: perRow * 3
    readonly property int pageCount: Math.max(1, Math.ceil(smallTiles.length / perPage))
    readonly property int tileRows: Math.max(1, Math.min(3, Math.ceil(smallTiles.length / perRow)))
    readonly property int tileH: 78
    readonly property int tileGap: 10
    // the name under a tile: the network / device when connected, else the tile's name
    // short names for the small square keys
    function tileShort(k) {
        switch (k) {
        case "dnd": return "Silent";
        case "darkMode": return "Dark";
        case "microphone": case "mic": return "Mic";
        case "powerMode": return "Power";
        case "record": return "Record";
        case "screenshot": return "Shot";
        case "keepAwake": return "Awake";
        case "project": return "Display";
        case "fanProfile": return "Fan";
        case "kbdBacklight": return "Keys";
        case "chargeFull": return "Full";
        case "assistant": return "Claude";
        }
        return tileTitle(k);
    }
    function tileLabel(k) {
        if (k === "wifi" && Wifi.enabled && Wifi.connected) return Wifi.ssid;
        if (k === "bluetooth" && BluetoothStatus.connected) return BluetoothStatus.deviceName;
        return tileTitle(k);
    }
    function tileClick(k) {
        switch (k) {
        case "wifi": Wifi.toggle(); break;
        case "bluetooth": BluetoothStatus.toggle(); break;
        case "dnd": Dnd.toggle(); break;
        case "darkMode": Look.setWindowsDark(!Look.windowsDark); break;
        case "record":
            if (!Recorder.recording) close();
            Recorder.toggle();
            break;
        case "screenshot":
            close();
            shotDelay.restart();
            break;
        case "powerMode": Power.cycleProfile(); break;
        case "keepAwake": KeepAwake.toggle(); break;
        case "mic": Audio.toggleMic(); break;
        case "project": Project.cycle(); break;
        case "fanProfile": AsusFan.cycle(); break;
        case "kbdBacklight": KbdBacklight.cycle(); break;
        case "chargeFull":
            if (AsusFan.available) Quickshell.execDetached(["asusctl", "battery", "oneshot"]);
            break;
        case "assistant": GlobalStates.toggleAssistant(root.screenName); break;
        }
    }
    function tileHold(k) {
        switch (k) {
        case "wifi": GlobalStates.openSettings("connections", "wifi", true); break;
        case "bluetooth": GlobalStates.openSettings("connections", "bluetooth", true); break;
        case "powerMode": GlobalStates.openSettings("system", "power", true); break;
        }
    }

    // Let the card fade out of the screenshot before the region picker appears
    Timer {
        id: shotDelay
        interval: 320
        onTriggered: Screenshot.region()
    }

    ColumnLayout {
        id: column
        x: 16 - root.pageT * 60
        y: 16
        width: root.width - 32
        opacity: 1 - root.pageT
        visible: opacity > 0.01
        spacing: 12

        // ── You ──────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Item {
                Layout.preferredWidth: 46
                Layout.preferredHeight: 46

                ClippingRectangle {
                    anchors.fill: parent
                    radius: 23
                    color: "transparent"
                    Rectangle {
                        anchors.fill: parent
                        visible: SystemInfo.avatar === ""
                        gradient: Gradient {
                            GradientStop { position: 0; color: Ink.accentHi }
                            GradientStop { position: 1; color: Ink.accentDeep }
                        }
                        LText {
                            anchors.centerIn: parent
                            text: SystemInfo.user.charAt(0).toUpperCase()
                            font.pixelSize: 20
                            font.weight: Font.Bold
                            color: Ink.textOnAccent
                        }
                    }
                    Image {
                        anchors.fill: parent
                        visible: SystemInfo.avatar !== ""
                        source: SystemInfo.avatar
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(92, 92)
                        asynchronous: true
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.45)
                        opacity: avatarMouse.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Ink.fast } }
                        LIcon { anchors.centerIn: parent; name: "add_a_photo"; size: 20 }
                    }
                }
                MouseArea {
                    id: avatarMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.close(); SystemInfo.pickAvatar(); }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                LText {
                    Layout.fillWidth: true
                    text: SystemInfo.user + "@" + SystemInfo.host
                    font.pixelSize: 16
                    font.weight: Font.Bold
                }
                LText {
                    Layout.fillWidth: true
                    text: SystemInfo.uptime + (Battery.available ? " · " + Battery.percent + "%" : "")
                    color: Ink.textDim
                    font.pixelSize: 12
                }
            }

            LButton {
                icon: "palette"
                onClicked: Look.togglePersonalize(root.screenName)
            }
            LButton {
                icon: "settings"
                onClicked: GlobalStates.toggleSettings(GlobalStates.focusedScreen(), true)
            }
        }

        // ── Big tiles: Wi-Fi and Bluetooth ───────────────────────
        Row {
            Layout.fillWidth: true
            Layout.topMargin: 2
            visible: root.bigTiles.length > 0
            spacing: root.tileGap
            Repeater {
                model: root.bigTiles
                CcBigTile {
                    required property string modelData
                    cc: root
                    key: modelData
                    width: (column.width - root.tileGap * (root.bigTiles.length - 1)) / root.bigTiles.length
                }
            }
        }

        // ── Small tiles: five across, three rows a page, swipe or scroll for more ──
        ListView {
            id: pages
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.preferredHeight: root.tileRows * root.tileH + (root.tileRows - 1) * 4
            orientation: ListView.Horizontal
            snapMode: ListView.SnapOneItem
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: 320
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            model: root.pageCount
            interactive: root.pageCount > 1

            delegate: Grid {
                required property int index
                width: pages.width
                columns: root.perRow
                columnSpacing: (pages.width - root.perRow * 60) / (root.perRow - 1)
                rowSpacing: 4
                Repeater {
                    model: root.smallTiles.slice(index * root.perPage, index * root.perPage + root.perPage)
                    CcTile {
                        required property string modelData
                        cc: root
                        key: modelData
                        width: 60
                    }
                }
            }

            // a mouse wheel turns the page too
            WheelHandler {
                enabled: root.pageCount > 1
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                property real acc: 0
                onWheel: e => {
                    acc += e.angleDelta.y + e.angleDelta.x;
                    if (Math.abs(acc) < 100) return;
                    if (acc < 0) pages.incrementCurrentIndex(); else pages.decrementCurrentIndex();
                    acc = 0;
                }
            }
        }

        // page dots
        Row {
            Layout.alignment: Qt.AlignHCenter
            visible: root.pageCount > 1
            spacing: 6
            Repeater {
                model: root.pageCount
                Rectangle {
                    required property int index
                    readonly property bool cur: pages.currentIndex === index
                    width: cur ? 18 : 6; height: 6; radius: 3
                    color: cur ? Ink.text : Ink.tint(0.28)
                    Behavior on width { NumberAnimation { duration: Ink.medium; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: Ink.medium } }
                    MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: pages.currentIndex = parent.index }
                }
            }
        }

        // ── Sliders ─────────────────────────────────────────────
        CcSlider {
            Layout.fillWidth: true
            Layout.topMargin: 4
            icon: Audio.icon
            value: Audio.muted ? 0 : Audio.volume
            onMoved: v => { if (Audio.muted && v > 0) Audio.toggleMute(); Audio.setVolume(v); }
            onIconClicked: Audio.toggleMute()
        }
        CcSlider {
            Layout.fillWidth: true
            visible: Brightness.available
            icon: "light_mode"
            value: Brightness.level
            onMoved: v => Brightness.setBrightness(Math.max(0.02, v))
        }
        LText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: Audio.ready
            text: "Output · " + Audio.outputName
            elide: Text.ElideRight
            color: Ink.textDim
            font.family: Ink.mono
            font.pixelSize: 11
            font.letterSpacing: 1.2
            font.capitalization: Font.AllUppercase
        }

        // ── Footer band: battery and power ─────────────────────
        Rectangle {
            Layout.fillWidth: true
            Layout.leftMargin: -16
            Layout.rightMargin: -16
            Layout.bottomMargin: -16
            Layout.topMargin: 2
            Layout.preferredHeight: 56
            color: Ink.tint(0.05)
            bottomLeftRadius: root.radius
            bottomRightRadius: root.radius
            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: Ink.stroke }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 12
                spacing: 4

                Row {
                    spacing: 6
                    visible: Battery.available
                    LIcon {
                        name: Battery.charging ? "battery_charging_full" : "battery_full"
                        filled: true; size: 18
                        color: Battery.low ? Ink.danger : Ink.text
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    DotText {
                        text: Battery.percent + "%"
                        font.pixelSize: 20
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    LText {
                        visible: Battery.charging || Battery.full
                        text: Battery.charging ? "CHARGING" : "FULL"
                        font.family: Ink.mono
                        font.pixelSize: 11
                        font.letterSpacing: 1
                        color: Ink.textDim
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Item { Layout.fillWidth: true }

                LText {
                    visible: root.confirm !== ""
                    text: "Click again"
                    color: Ink.danger
                    font.pixelSize: Ink.small
                }
                LButton { icon: "lock"; onClicked: { root.close(); Power.lock(); } }
                LButton { icon: "bedtime"; onClicked: { root.close(); Power.suspend(); } }
                LButton {
                    icon: "restart_alt"
                    base: root.confirm === "restart" ? Qt.rgba(1, 0.37, 0.34, 0.35) : "transparent"
                    onClicked: root.guarded("restart", () => Power.reboot())
                }
                LButton {
                    icon: "power_settings_new"
                    base: root.confirm === "shutdown" ? Qt.rgba(1, 0.37, 0.34, 0.35) : "transparent"
                    onClicked: root.guarded("shutdown", () => Power.shutdown())
                }
            }
        }
    }
}
