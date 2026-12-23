import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.theme
import qs.widgets.settings

// Every taskbar popup, per screen. A full-screen base layer WITHOUT blur catches
// clicks outside (closing everything), dims behind the big panels and hosts them
// (Settings, Personalize, session menu, the Activity card). The small cards
// (Control Center, calendar, notifications, clipboard, Send to Claude) each get
// their own small blurred layer (CardWindowView): blurring a full-screen layer
// on every animation frame is what made opening and closing them stutter.
Variants {
    model: Quickshell.screens

  Scope {
    id: scope
    required property ShellScreen modelData

    PanelWindow {
        id: win

        readonly property ShellScreen modelData: scope.modelData
        readonly property string screenName: modelData?.name ?? ""
        readonly property bool here: GlobalStates.isOn(screenName)
        readonly property bool ccOpen: here && GlobalStates.quickSettingsOpen
        readonly property bool calOpen: here && GlobalStates.calendarOpen
        readonly property bool mediaOpen: here && GlobalStates.mediaExpanded && Media.active
        readonly property bool settingsOpen: here && GlobalStates.settingsOpen
        readonly property bool personalizeOpen: Look.personalizeOpen && Look.personalizeScreen === screenName
        readonly property bool notifOpen: here && GlobalStates.galaxyOpen
        readonly property bool clipOpen: Look.clipboardOpen && Look.panelScreen === screenName
        readonly property bool sessionOpen: Look.sessionOpen && Look.panelScreen === screenName
        readonly property bool claudeOpen: ClaudeSend.open && ClaudeSend.screenName === screenName
        readonly property bool appMenuOpen: Look.appMenuKey !== "" && Look.appMenuScreen === screenName
        // the launcher (IndexLauncher) is its own small layer; this catches clicks outside it
        readonly property bool launcherOpen: here && GlobalStates.launcherOpen
        readonly property bool anyOpen: launcherOpen || ccOpen || calOpen || mediaOpen || settingsOpen || personalizeOpen || notifOpen || clipOpen || sessionOpen || claudeOpen || appMenuOpen
        property bool held: false

        onAnyOpenChanged: {
            if (anyOpen) { hideTimer.stop(); held = true; focusCatcher.forceActiveFocus(); }
            else hideTimer.restart();
        }

        Timer {
            id: hideTimer
            interval: 600
            onTriggered: win.held = false
        }

        function closeAll() {
            GlobalStates.closePopups();
            GlobalStates.galaxyOpen = false;     // closePopups predates the Notification Center
            GlobalStates.settingsOpen = false;
            Look.personalizeOpen = false;
            Look.clipboardOpen = false;
            Look.sessionOpen = false;
            Look.closeAppMenu();
            ClaudeSend.close();
            Launcher.close();
        }

        screen: modelData
        visible: anyOpen || held
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"

        // Top, under the card layers (Overlay) but above the taskbar; no blur rule
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:nex-popup-base"
        WlrLayershell.keyboardFocus: settingsOpen || personalizeOpen || sessionOpen ? WlrKeyboardFocus.Exclusive : anyOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

        // Dim only behind Settings; the small cards float over the desktop untouched
        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: win.sessionOpen ? 0.72 : win.settingsOpen || win.personalizeOpen ? 0.3 : 0
            Behavior on opacity { NumberAnimation { duration: Ink.medium } }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: win.closeAll()
        }

        Item {
            id: focusCatcher
            focus: true
            Keys.onEscapePressed: win.closeAll()
        }

        // Session menu (SUPER+M)
        LPop {
            open: win.sessionOpen
            rise: 20
            width: session.width; height: session.height
            anchors.centerIn: parent
            SessionMenu { id: session; open: win.sessionOpen; onDone: Look.sessionOpen = false }
        }

        // Activity card: grows out of the Activity capsule in the taskbar and shrinks back into it
        Item {
            id: morphHost
            function lerp(a, b, t) { return a + (b - a) * t; }
            readonly property var from: Look.capsules[win.screenName] ?? ({ x: win.width - 420, y: win.height - Ink.reserve + 14, w: 180, h: 44 })
            readonly property real tw: 440
            readonly property real th: 212
            readonly property real toX: Math.max(Ink.barMargin, Math.min(win.width - tw - Ink.barMargin, from.x + from.w - tw))
            readonly property real toY: from.y - th - 12
            property real t: win.mediaOpen ? 1 : 0
            Behavior on t {
                NumberAnimation {
                    duration: win.mediaOpen ? 560 : 380
                    easing.type: win.mediaOpen ? Easing.OutBack : Easing.InOutCubic
                    easing.overshoot: 0.7
                }
            }

            visible: t > 0.001
            x: lerp(from.x, toX, t)
            y: lerp(from.y, toY, t)
            width: lerp(from.w, tw, Math.min(1, t))
            height: lerp(from.h, th, Math.min(1, t))

            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

            ActivityCard {
                anchors.fill: parent
                morph: Math.min(1, morphHost.t)
                cornerRadius: morphHost.lerp(morphHost.from.h / 2, 28, Math.min(1, morphHost.t))
            }
        }

        LPop {
            open: win.personalizeOpen
            rise: 24
            width: pers.width; height: pers.height
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Ink.reserve / 2
            Personalize { id: pers }
        }

        LPop {
            open: win.settingsOpen
            rise: 24
            width: Math.min(940, win.width - 40)
            height: Math.min(700, win.height - Ink.reserve - 40)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Ink.reserve / 2

            GlassCard {
                anchors.fill: parent
                radius: Ink.panelRadius + 4
                fill: Colors.surface
                SettingsContent {
                    anchors.fill: parent
                    visible: win.settingsOpen || win.held
                }
            }
        }
    }

    CardWindowView {
        screen: scope.modelData
        open: win.appMenuOpen
        align: "anchor"
        anchorX: Look.appMenuX
        cardWidth: appMenu.width; cardHeight: appMenu.height
        AppMenu { id: appMenu }
    }

    CardWindowView {
        screen: scope.modelData
        open: win.ccOpen
        wantsKeys: cc.wantsKeys
        cardWidth: cc.width; cardHeight: cc.height
        ControlCenter { id: cc; screenName: win.screenName }
    }

    CardWindowView {
        screen: scope.modelData
        open: win.calOpen
        align: "left"          // the clock is at the bar's left end
        cardWidth: cal.width; cardHeight: cal.height
        CalendarCard { id: cal }
    }

    // Notification Center: the bell / SUPER+N (GlobalStates.galaxyOpen, `missed` IPC)
    CardWindowView {
        screen: scope.modelData
        open: win.notifOpen
        cardWidth: nc.width; cardHeight: nc.height
        NotificationCenter { id: nc; maxHeight: (scope.modelData?.height ?? 1080) - Ink.reserve - 80 }
    }

    // Clipboard history (SUPER+SHIFT+V)
    CardWindowView {
        screen: scope.modelData
        open: win.clipOpen
        wantsKeys: true
        align: "bottom"
        cardWidth: clip.width; cardHeight: clip.height
        ClipboardPanel { id: clip; open: win.clipOpen; onDone: Look.clipboardOpen = false }
    }

    // Send to Claude (SUPER+SHIFT+A / X / F, Shelf)
    CardWindowView {
        screen: scope.modelData
        open: win.claudeOpen
        wantsKeys: true
        align: "center"
        cardWidth: claude.width; cardHeight: claude.height
        ClaudeSendPanel { id: claude; open: win.claudeOpen; maxHeight: (scope.modelData?.height ?? 1080) - Ink.reserve - 60 }
    }
  }
}
