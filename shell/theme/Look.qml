pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services

// personalisation, saved to ~/.config/nex-dots/look.json:
// accent colour, lock-screen clock style, dynamic (day/night) wallpaper.
// Also holds shared runtime state, like where each screen's Activity capsule sits.
Singleton {
    id: root

    readonly property var accents: [
        { key: "blue", name: "Blue", color: "#0a84ff" },
        { key: "purple", name: "Purple", color: "#8e5cf7" },
        { key: "pink", name: "Pink", color: "#ff4f8b" },
        { key: "orange", name: "Orange", color: "#ff8a1f" },
        { key: "green", name: "Green", color: "#2fbf71" },
        { key: "graphite", name: "Graphite", color: "#8a96a3" }
    ]
    readonly property var lockStyles: [
        { key: "classic", name: "Classic" },
        { key: "stacked", name: "Stacked" },
        { key: "words", name: "Words" },
        { key: "centered", name: "Centered" },
        { key: "condensed", name: "Condensed" }
    ]

    // Dot-pixel wallpapers (wallpapers/dotgen.py): light by day, dark at night
    readonly property string dotDir: Quickshell.env("HOME") + "/Pictures/Wallpapers/nex-dots/"
    readonly property var themes: [
        { key: "halftone", name: "Halftone", day: dotDir + "dot-halftone.png", night: dotDir + "dot-halftone-night.png" },
        { key: "field", name: "Field", day: dotDir + "dot-field.png", night: dotDir + "dot-field-night.png" },
        { key: "wave", name: "Wave", day: dotDir + "dot-wave.png", night: dotDir + "dot-wave-night.png" },
        { key: "signal", name: "Signal", day: dotDir + "dot-signal.png", night: dotDir + "dot-signal-night.png" },
        { key: "text", name: "Text", day: dotDir + "dot-text-night.png", night: dotDir + "dot-text-night.png" }   // dark all day
    ]
    readonly property var themeObj: themes.find(t => t.key === adapter.theme) ?? themes[0]

    function isNight() {
        const h = new Date().getHours();
        return h >= 18 || h < 6;
    }
    function wallFor(t) {
        return adapter.dynamicWallpaper && isNight() ? t.night : t.day;
    }
    // Only steers wallpapers that came from one of these themes, never one you picked yourself
    function applyTheme(force) {
        if (!Settings.ready) return;
        const cur = Wallpaper.current;
        if (!force && !themes.some(t => t.day === cur || t.night === cur)) return;
        const want = wallFor(themeObj);
        if (cur !== want) Wallpaper.set(want);
    }

    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: root.applyTheme(false)
    }

    readonly property string accentKey: adapter.accent
    // Dot-pixel style is monochrome: the accent is a neutral ink (the colour picker is gone)
    readonly property color accent: adapter.windowsDark ? "#e6e6e6" : "#161616"
    readonly property string lockStyle: adapter.lockStyle
    readonly property bool dynamicWallpaper: adapter.dynamicWallpaper
    readonly property string theme: adapter.theme

    // Apps pinned to the Start (Index) home page, by desktop-entry id
    readonly property var startPins: adapter.startPins ?? []
    function isStartPinned(id) { return startPins.includes(id); }
    function toggleStartPin(id) {
        adapter.startPins = isStartPinned(id) ? startPins.filter(x => x !== id) : startPins.concat([id]);
    }

    function setAccent(key) { adapter.accent = key; Qt.callLater(applyWindowTheme); }
    function setLockStyle(key) { adapter.lockStyle = key; }
    function setDynamic(on) { adapter.dynamicWallpaper = on; Qt.callLater(() => applyTheme(false)); }
    function setTheme(key) { adapter.theme = key; Qt.callLater(() => applyTheme(true)); }

    // ── Window theme (the Control Center's Dark mode tile) ──────────
    // The shell itself stays slate; this switches app windows (GTK) and the
    // hyprbars title bars between light and dark.
    readonly property bool windowsDark: adapter.windowsDark
    function setWindowsDark(on) {
        adapter.windowsDark = on;
        Qt.callLater(applyWindowTheme);
    }
    function gtkCss(dark, gtk4) {
        // neutral greys (dot-pixel, monochrome) instead of blue-slate
        const c = dark
            ? { win: "#0e0e0e", view: "#141414", head: "#0e0e0e", side: "#0a0a0a", card: "#1b1b1b", pop: "#1b1b1b", panel: "#161616" }
            : { win: "#f4f4f2", view: "#ffffff", head: "#f4f4f2", side: "#ebebe8", card: "#ffffff", pop: "#ffffff", panel: "#ffffff" };
        let css = `/* nex-dots (${dark ? "dark" : "light"}) — written by the shell, see theme/Look.qml */
@define-color accent_color ${accent};
@define-color accent_bg_color ${accent};
@define-color accent_fg_color ${dark ? "#0a0a0a" : "#ffffff"};
@define-color window_bg_color ${c.win};
@define-color view_bg_color ${c.view};
@define-color headerbar_bg_color ${c.head};
@define-color sidebar_bg_color ${c.side};
@define-color card_bg_color ${c.card};
@define-color popover_bg_color ${c.pop};
`;
        if (gtk4) css += `
/* Sidebar as a floating rounded panel inside the window */
window.background .navigation-sidebar,
window.background placessidebar > scrolledwindow,
window.background .sidebar-pane .navigation-sidebar {
    margin: 4px 6px 8px 8px;
    border-radius: 16px;
    background-color: ${c.panel};
    box-shadow: 0 1px 3px rgba(0,0,0,${dark ? 0.35 : 0.08});
}
window.background .sidebar-pane,
window.background .sidebar-pane > * {
    background-color: @window_bg_color;
}
.navigation-sidebar row:selected {
    background-color: @accent_bg_color;
    color: @accent_fg_color;
    border-radius: 10px;
}
`;
        return css;
    }
    function applyWindowTheme() {
        const dark = adapter.windowsDark;
        Quickshell.execDetached(["sh", "-c", `
            mkdir -p "$HOME/.config/gtk-3.0" "$HOME/.config/gtk-4.0"
            # someone else's gtk.css is set aside, once
            for v in 3 4; do f="$HOME/.config/gtk-$v.0/gtk.css"; [ -s "$f" ] && ! grep -q nex-dots "$f" && mv -n "$f" "$f.before-nex"; done
            printf '%s' "$1" > "$HOME/.config/gtk-3.0/gtk.css"
            printf '%s' "$2" > "$HOME/.config/gtk-4.0/gtk.css"
            gsettings set org.gnome.desktop.interface color-scheme "$3"
            gsettings set org.gnome.desktop.interface gtk-theme "$4"
            gsettings set org.gnome.desktop.interface icon-theme "$9"
            for f in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"; do
                sed -i "s/^gtk-application-prefer-dark-theme=.*/gtk-application-prefer-dark-theme=$5/; s/^gtk-theme-name=.*/gtk-theme-name=$4/; s/^gtk-icon-theme-name=.*/gtk-icon-theme-name=$9/" "$f"
            done
            # KDE / Qt apps: colour scheme with the current accent
            name=$6
            mkdir -p "$HOME/.local/share/color-schemes"
            sed "s/@ACCENT@/$7/g" "$8/$name.colors.in" > "$HOME/.local/share/color-schemes/$name.colors"
            if command -v plasma-apply-colorscheme >/dev/null; then
                # re-applying the same name is a no-op, so bounce through Breeze when only the accent changed
                if grep -q "^ColorScheme=$name\$" "$HOME/.config/kdeglobals" 2>/dev/null; then
                    plasma-apply-colorscheme BreezeLight >/dev/null 2>&1
                fi
                plasma-apply-colorscheme "$name" >/dev/null 2>&1
            fi
            # btop, when terminal/setup.py was run (kitty, cava and Neovim follow by themselves)
            t="$HOME/.config/btop/themes/nex.theme"
            if [ -L "$t" ]; then ln -sfn "nex-\${3#prefer-}.theme" "$t"; pkill -USR2 -x btop; fi
            hyprctl reload >/dev/null`,
            "sh", gtkCss(dark, false), gtkCss(dark, true),
            dark ? "prefer-dark" : "prefer-light", dark ? "adw-gtk3-dark" : "adw-gtk3", dark ? "true" : "false",
            dark ? "NexDark" : "NexLight",
            Math.round(accent.r * 255) + "," + Math.round(accent.g * 255) + "," + Math.round(accent.b * 255),
            Quickshell.shellDir + "/assets/kde",
            "nex-line"]);   // monochrome line app icons, icons/make-nex-line.py
    }

    // Runtime only: the notch is being eaten (Screen Muncher), see NotchView.qml
    property bool munching: false

    // Runtime only: the Personalize panel
    property bool personalizeOpen: false
    property string personalizeScreen: ""
    function togglePersonalize(screenName) {
        if (personalizeOpen && personalizeScreen === screenName) { personalizeOpen = false; return; }
        GlobalStates.closeAll();
        personalizeScreen = screenName;
        personalizeOpen = true;
    }
    // Clipboard history panel (SUPER+V style) and the session menu (SUPER+M).
    // Taskbar app right-click menu (AppMenu.qml), shown above the button at appMenuX
    property string appMenuKey: ""
    property string appMenuScreen: ""
    property real appMenuX: 0
    function openAppMenu(key, screenName, x) {
        if (appMenuKey === key && appMenuScreen === screenName) { closeAppMenu(); return; }
        appMenuKey = key; appMenuScreen = screenName; appMenuX = x;
    }
    function closeAppMenu() { appMenuKey = ""; }

    // Hosted in PopupsView on `panelScreen`.
    property bool clipboardOpen: false
    property bool sessionOpen: false
    property string panelScreen: ""
    function togglePanel(which) {
        const screenName = Hyprland.focusedMonitor?.name ?? "";
        const isOpen = which === "clipboard" ? clipboardOpen : sessionOpen;
        if (isOpen && panelScreen === screenName) { clipboardOpen = false; sessionOpen = false; return; }
        GlobalStates.closeAll();
        personalizeOpen = false;
        panelScreen = screenName;
        clipboardOpen = which === "clipboard";
        sessionOpen = which === "session";
    }
    IpcHandler {
        target: "clipboard"
        function toggle(): void { root.togglePanel("clipboard"); }
    }
    IpcHandler {
        target: "session"
        function toggle(): void { root.togglePanel("session"); }
    }

    IpcHandler {
        target: "personalize"
        function toggle(): void { root.togglePersonalize(Hyprland.focusedMonitor?.name ?? ""); }
        function theme(key: string): void { root.setTheme(key); }
        function accent(key: string): void { root.setAccent(key); }
        function lockStyle(key: string): void { root.setLockStyle(key); }
        function windowsDark(dark: bool): void { root.setWindowsDark(dark); }
        function flash(text: string, icon: string): void { root.flashActivity(text, icon); }
    }

    // Runtime only: the Activity capsule's rectangle per screen, in screen coordinates,
    // so the expanded card can grow out of it.
    property var capsules: ({})
    function setCapsule(screenName, rect) {
        const next = Object.assign({}, capsules);
        next[screenName] = rect;
        capsules = next;
    }

    // Transient activity ("Connected to Pixel 10 Pro"), shown in the capsule for a few seconds
    property string flash: ""
    property string flashIcon: ""
    function flashActivity(text, icon) {
        flash = text;
        flashIcon = icon;
        flashTimer.restart();
    }
    Timer {
        id: flashTimer
        interval: 4500
        onTriggered: { root.flash = ""; root.flashIcon = ""; }
    }

    // Things worth a moment in the Activity Bar
    Connections {
        target: BluetoothStatus
        function onConnectedChanged() {
            if (BluetoothStatus.connected) root.flashActivity("Connected to " + BluetoothStatus.deviceName, "bluetooth_connected");
        }
    }
    Connections {
        target: Battery
        function onPluggedInChanged() {
            if (Battery.available && Battery.pluggedIn) root.flashActivity("Charging · " + Battery.percent + "%", "battery_charging_full");
        }
    }

    FileView {
        path: Paths.config + "/look.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) { writeAdapter(); Qt.callLater(root.applyWindowTheme); } }     // first start: apps follow too

        JsonAdapter {
            id: adapter
            property string accent: "blue"
            property string lockStyle: "classic"
            property bool dynamicWallpaper: true
            property bool windowsDark: true
            property string theme: "text"
            property var startPins: []
        }
    }
}
