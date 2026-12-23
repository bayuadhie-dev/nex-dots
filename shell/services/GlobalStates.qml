pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Which surface is open, and on which monitor. Only one is ever open at a time, so the
// truth is a single name; the booleans below are views of it that can be written to as well.
Singleton {
    id: root

    property string surface: ""                 // "launcher", "quick", "calendar", "media", "missed", "settings", "overview", "keys", "assistant"
    property string screen: ""

    property bool launcherOpen: false
    property bool quickSettingsOpen: false
    property bool calendarOpen: false
    property bool mediaExpanded: false
    property bool galaxyOpen: false             // the notification centre
    property bool settingsOpen: false
    property bool overviewOpen: false
    property bool cheatsheetOpen: false
    property bool assistantOpen: false

    readonly property var flags: ({
        launcher: "launcherOpen", quick: "quickSettingsOpen", calendar: "calendarOpen", media: "mediaExpanded", missed: "galaxyOpen",
        settings: "settingsOpen", overview: "overviewOpen", keys: "cheatsheetOpen", assistant: "assistantOpen"
    })
    // these hang from the bar and go away by themselves; the others stay until closed
    readonly property var light: ["quick", "calendar", "media", "missed", "assistant"]
    readonly property bool popupOpen: light.some(n => root[flags[n]])

    // The message in the notch is shared by all monitors: the notch exists once on each
    property bool notchFocus: false             // only while its field is typed into
    property string notchMessageKey: ""
    property var notchMessageData: null
    property string notchMessageScreen: ""

    property string settingsPage: ""
    property bool capturing: false              // a picture or film is being taken: stay out of it

    function focusedScreen() { return Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? ""; }
    function isOn(name) { return screen === name; }

    function show(name, where) {
        for (const n in flags) if (n !== name) root[flags[n]] = false;
        screen = where || focusedScreen();
        surface = name;
        if (name !== "") root[flags[name]] = true;
    }
    function flip(name, where) {
        const at = where || focusedScreen();
        if (root[flags[name]] && screen === at) root[flags[name]] = false;
        else show(name, at);
    }

    function toggleLauncher(where) { flip("launcher", where); }
    function toggleQuickSettings(where) { flip("quick", where); }
    function toggleCalendar(where) { flip("calendar", where); }
    function toggleMedia(where) { flip("media", where); }
    function toggleGalaxy(where) { flip("missed", where); }
    function toggleOverview(where) { flip("overview", where); }
    function toggleCheatsheet(where) { flip("keys", where); }
    function toggleAssistant(where) { flip("assistant", where); }
    function toggleSettings(where) { settingsPage = ""; flip("settings", where); }
    function openSettings(page, tab) { settingsPage = tab || page || ""; show("settings", ""); }

    function closePopups() { for (const n of light) root[flags[n]] = false; }
    function closeAll() { for (const n in flags) root[flags[n]] = false; surface = ""; }

    // Looking elsewhere puts the light ones away. The assistant stays: its answer may take a while.
    Connections {
        target: Hyprland
        function onRawEvent(e) {
            if (!root.popupOpen || root.assistantOpen) return;
            if (e.name === "workspacev2" || (e.name === "activewindowv2" && e.data !== "")
                || (e.name === "focusedmonv2" && e.data.split(",")[0] !== root.screen)) root.closePopups();
        }
    }

    IpcHandler { target: "media"; function toggle(): void { root.toggleMedia(); } }
    IpcHandler { target: "missed"; function toggle(): void { root.toggleGalaxy(); } function clear(): void { Notifications.clearMissed(); } }
    signal tabWanted(int index)
    // the notch, opened on one of its tabs
    IpcHandler {
        target: "notch"
        function tab(name: string): string {
            const names = ["assistant", "music", "focus", "reminders", "screentime", "shelf", "services", "dev", "today", "controls"], i = names.indexOf(name);
            if (i < 0) return "One of: " + names.join(", ");
            if (!root.assistantOpen) root.toggleAssistant();
            root.tabWanted(i);
            return "";
        }
    }
    IpcHandler { target: "assistant"; function toggle(): void { root.toggleAssistant(); } }
    IpcHandler { target: "calendar"; function toggle(): void { root.toggleCalendar(); } }
    IpcHandler { target: "quicksettings"; function toggle(): void { root.toggleQuickSettings(); } }
    IpcHandler { target: "settings"; function toggle(): void { root.toggleSettings(); } function open(page: string): void { root.openSettings(page); } }
    IpcHandler { target: "overview"; function toggle(): void { root.toggleOverview(); } }
    IpcHandler { target: "cheatsheet"; function toggle(): void { root.toggleCheatsheet(); } }
}
