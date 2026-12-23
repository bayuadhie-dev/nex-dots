import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.services
import qs.theme

// Index: the launcher. Search apps and files, filter by category,
// ">" for commands, and the power controls along the bottom.
PanelWindow {
    id: win

    readonly property bool open: GlobalStates.launcherOpen
    property bool held: false
    property string category: "all"
    property string confirm: ""
    property var files: []

    readonly property var categories: [
        { key: "home", name: "Home", match: [] },
        { key: "all", name: "All Apps", match: [] },
        { key: "work", name: "Productivity", match: ["Office", "WordProcessor", "Spreadsheet", "Presentation", "Calendar", "ProjectManagement"] },
        { key: "dev", name: "Developing", match: ["Development", "IDE", "TextEditor", "Debugger", "WebDevelopment"] },
        { key: "media", name: "Multimedia", match: ["AudioVideo", "Audio", "Video", "Graphics", "Photography", "Player"] },
        { key: "games", name: "Games", match: ["Game"] },
        { key: "social", name: "Social", match: ["Network", "Chat", "InstantMessaging", "Email", "WebBrowser"] },
        { key: "system", name: "System", match: ["System", "Settings", "Utility", "FileManager", "Monitor"] }
    ]

    readonly property string text: Launcher.query
    readonly property bool commandMode: Launcher.commandMode
    readonly property bool wallpaperMode: Launcher.wallpaperMode
    readonly property var hiddenCommands: ["Theme", "Light mode", "Dark mode"]

    readonly property var apps: {
        if (commandMode || wallpaperMode) return [];
        const cat = categories.find(c => c.key === category);
        let list = Launcher.apps;
        if (cat && cat.match.length > 0)
            list = list.filter(e => (e.categories ?? []).some(c => cat.match.includes(c)));
        if (Launcher.search !== "")
            list = Launcher.rank(list, e => [e.name, e.genericName, ...(e.keywords ?? [])]);
        else if (category === "all")
            list = list.slice().sort((a, b) => a.name.localeCompare(b.name));
        return list;
    }

    // Home page (Start): pinned apps + recently opened files
    readonly property bool home: category === "home" && Launcher.search === "" && !commandMode && !wallpaperMode
    readonly property var pinnedApps: {
        const all = Launcher.apps;
        return Look.startPins.map(id => all.find(e => e.id === id)).filter(e => e);
    }
    // until something is pinned, suggest the most used apps
    readonly property var homeApps: pinnedApps.length > 0 ? pinnedApps : suggested
    // taskbar apps, running apps, then the everyday kinds of app
    readonly property var suggested: {
        const all = Launcher.apps;
        const out = [];
        const add = e => { if (e && !out.includes(e) && !e.noDisplay) out.push(e); };
        for (const id of Dock.pinned) add(all.find(e => e.id === id));
        for (const key of Object.keys(Dock.apps)) add(all.find(e => e.id === key));
        const kinds = ["WebBrowser", "FileManager", "TerminalEmulator", "TextEditor", "WordProcessor", "Spreadsheet", "Email", "InstantMessaging", "AudioVideo", "Graphics", "Settings", "Calculator"];
        for (const k of kinds) add(all.find(e => (e.categories ?? []).includes(k) && !out.includes(e)));
        for (const e of all) { if (out.length >= 12) break; add(e); }
        return out.slice(0, 12);
    }
    property var recentFiles: []

    Process {
        id: recentProc
        command: ["python3", "-c", "import sys,os,re,urllib.parse,json,html\np=os.path.expanduser('~/.local/share/recently-used.xbel')\ntry: t=open(p,encoding='utf-8').read()\nexcept Exception: print('[]'); sys.exit()\nout=[]\nfor m in re.finditer(r'<bookmark href=\"([^\"]+)\"[^>]*?modified=\"([^\"]+)\"',t):\n  u=html.unescape(m.group(1))\n  if not u.startswith('file://'): continue\n  f=urllib.parse.unquote(u[7:])\n  if os.path.isfile(f): out.append((m.group(2),f))\nout.sort(reverse=True)\nseen=[]\nfor d,f in out:\n  if f not in [x['path'] for x in seen]: seen.append({'path':f,'when':d})\n  if len(seen)>=6: break\nprint(json.dumps(seen))"]
        stdout: StdioCollector {
            onStreamFinished: { try { win.recentFiles = JSON.parse(this.text); } catch (e) { win.recentFiles = []; } }
        }
    }

    function fileIcon(path) {
        const ext = path.split(".").pop().toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "svg"].includes(ext)) return "image";
        if (["pdf"].includes(ext)) return "picture_as_pdf";
        if (["mp4", "mkv", "webm", "mov"].includes(ext)) return "movie";
        if (["mp3", "flac", "ogg", "wav", "m4a"].includes(ext)) return "music_note";
        if (["doc", "docx", "odt", "txt", "md"].includes(ext)) return "description";
        if (["xls", "xlsx", "ods", "csv"].includes(ext)) return "table_chart";
        if (["zip", "tar", "gz", "xz", "7z", "rar"].includes(ext)) return "folder_zip";
        return "draft";
    }
    function whenText(iso) {
        const t = Date.parse(iso);
        if (isNaN(t)) return "";
        const s = (Time.now.getTime() - t) / 1000;
        if (s < 3600) return Math.max(1, Math.floor(s / 60)) + " min ago";
        if (s < 86400) return Math.floor(s / 3600) + " h ago";
        if (s < 172800) return "Yesterday";
        return new Date(t).toLocaleDateString(Qt.locale(), "d MMM");
    }

    // Right-click menu on an app: pin to Start / taskbar
    property var menuApp: null
    property real menuX: 0
    property real menuY: 0
    function showMenu(app, item, mx, my) {
        const p = item.mapToItem(panelWrap, mx, my);
        menuX = Math.min(p.x, panelWrap.width - 210);
        menuY = Math.min(p.y, panelWrap.height - 110);
        menuApp = app;
    }
    readonly property var commands: commandMode ? Launcher.results.filter(c => !hiddenCommands.includes(c.name)) : []
    readonly property var walls: wallpaperMode ? Launcher.results : []

    onOpenChanged: {
        if (open) {
            hideTimer.stop();
            held = true;
            category = "home";
            menuApp = null;
            recentProc.running = true;
            confirm = "";
            files = [];
            input.text = "";
            grid.currentIndex = 0;
            input.forceActiveFocus();
        } else {
            hideTimer.restart();
        }
    }

    Timer { id: hideTimer; interval: Ink.medium + 40; onTriggered: win.held = false }

    Connections {
        target: Launcher
        function onClearRequested() { input.text = ""; }
    }

    // File search through fd, debounced
    Timer {
        id: fileTimer
        interval: 180
        onTriggered: {
            const q = Launcher.search;
            if (q.length < 2 || win.commandMode || win.wallpaperMode) { win.files = []; return; }
            fd.running = false;
            fd.buffer = [];
            fd.command = ["fd", "-i", "--max-results", "6", "--type", "f", "--exclude", "node_modules", "--exclude", ".git", "--", q, Quickshell.env("HOME")];
            fd.running = true;
        }
    }
    Process {
        id: fd
        property var buffer: []
        stdout: SplitParser { onRead: line => fd.buffer.push(line) }
        onExited: win.files = fd.buffer.slice()
    }

    function launchCurrent() {
        if (commandMode) { if (commands.length > 0) Launcher.activate(commands[Math.max(0, cmdList.currentIndex)]); return; }
        if (wallpaperMode) { if (walls.length > 0) Launcher.activate(walls[Math.max(0, grid.currentIndex)]); return; }
        if (apps.length > 0) Launcher.activate(apps[Math.max(0, grid.currentIndex)]);
        else if (files.length > 0) openFile(files[0]);
    }

    function openFile(path) {
        Launcher.close();
        Quickshell.execDetached(["xdg-open", path]);
    }

    function guarded(name, action) {
        if (confirm === name) { confirm = ""; Launcher.close(); action(); return; }
        confirm = name;
        confirmReset.restart();
    }
    Timer { id: confirmReset; interval: 3000; onTriggered: win.confirm = "" }

    screen: Quickshell.screens.find(s => s.name === GlobalStates.screen) ?? Quickshell.screens[0]
    visible: open || held
    // Only the panel's box, not the whole screen: this layer is blurred, and
    // Hyprland re-blurs its whole box every frame (full screen = stuttery open/close).
    // Clicks outside the panel fall through to PopupsView' catcher, which closes it.
    readonly property real sw: screen?.width ?? 1920
    readonly property real sh: screen?.height ?? 1080
    // bottom only: the layer shell centres it horizontally, over the X button
    anchors { bottom: true }
    implicitWidth: Math.min(600, sw - Ink.barMargin * 2) + 80
    implicitHeight: Math.min(640, sh - Ink.reserve - 40) + Ink.reserve + 2 + 40
    // The clickable area is the panel at its resting place. Bound to its geometry, not
    // `item: panelWrap`: that region kept the panel's opening pose (scaled 0.9, 24 px lower),
    // so its top — the search field — was outside it and a click there closed Index.
    mask: Region { x: panelWrap.x; y: panelWrap.y; width: panelWrap.width; height: panelWrap.height }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:nex-index"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    MouseArea {
        anchors.fill: parent
        onClicked: Launcher.close()
    }

    Item {
        id: panelWrap
        // Grows up out of the X button in the middle of the taskbar
        width: Math.min(600, win.sw - Ink.barMargin * 2)
        height: Math.min(640, win.sh - Ink.reserve - 40)
        // centred above the X button (the launcher sits in the middle of the taskbar)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Ink.reserve + 2
        transformOrigin: Item.Bottom
        // arrives from the Start button on a long glide with a soft spring, leaves fast
        opacity: win.open ? 1 : 0
        scale: win.open ? 1 : 0.9
        transform: Translate {
            y: win.open ? 0 : 24
            Behavior on y { NumberAnimation { duration: win.open ? Ink.enter + 60 : Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Ink.glide : Ink.exit } }
        }
        Behavior on opacity { NumberAnimation { duration: win.open ? Ink.enter * 0.6 : Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Ink.glide : Ink.exit } }
        Behavior on scale { NumberAnimation { duration: win.open ? Ink.enter + 60 : Ink.leave; easing.type: Easing.BezierSpline; easing.bezierCurve: win.open ? Ink.pop : Ink.exit } }

        MouseArea { anchors.fill: parent; onClicked: win.menuApp = null }   // keep clicks inside from closing

        // right-click menu: pin to Start / taskbar
        Rectangle {
            id: appMenu
            z: 100
            visible: win.menuApp !== null
            x: win.menuX
            y: win.menuY
            width: 210
            height: menuCol.implicitHeight + 12
            radius: 8
            color: Ink.dark ? "#262a31" : "#fbfcfd"
            border.width: 1
            border.color: Ink.strokeStrong
            readonly property string appKey: win.menuApp?.id ?? ""
            Column {
                id: menuCol
                anchors.fill: parent
                anchors.margins: 6
                Repeater {
                    model: [
                        { icon: "keep", label: Look.isStartPinned(appMenu.appKey) ? "Unpin from Start" : "Pin to Start", act: () => Look.toggleStartPin(appMenu.appKey) },
                        { icon: "dock_to_bottom", label: Dock.isPinned(appMenu.appKey) ? "Unpin from taskbar" : "Pin to taskbar", act: () => Dock.togglePin(appMenu.appKey) },
                        { icon: "open_in_new", label: "Open", act: () => Launcher.activate(win.menuApp) }
                    ]
                    Rectangle {
                        required property var modelData
                        width: menuCol.width
                        height: 34
                        radius: 6
                        color: itemMouse.containsMouse ? Ink.glassHover : "transparent"
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            LIcon { name: modelData.icon; size: 17; anchors.verticalCenter: parent.verticalCenter }
                            LText { text: modelData.label; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { const f = modelData.act; win.menuApp = null; f(); }
                        }
                    }
                }
            }
        }

        RectangularShadow {
            anchors.fill: panel
            radius: panel.radius
            blur: 40
            offset.y: 10
            color: Qt.rgba(0, 0, 0, 0.35)
        }

        Rectangle {
            id: panel
            anchors.fill: parent
            radius: 14
            color: Ink.panel
            border.width: 1
            border.color: Ink.stroke
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            // Search field
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                radius: 8
                color: Ink.field
                border.width: input.activeFocus ? 1 : 0
                border.color: Ink.tint(0.18)

                LIcon {
                    id: searchIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    name: win.commandMode ? "terminal" : win.wallpaperMode ? "wallpaper" : "search"
                    size: 21
                    color: Ink.textDim
                }

                TextInput {
                    id: input
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 10
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    color: Ink.text
                    font.family: Ink.font
                    font.pixelSize: 16
                    selectionColor: Ink.accent
                    clip: true
                    onTextChanged: {
                        Launcher.query = text;
                        grid.currentIndex = 0;
                        cmdList.currentIndex = 0;
                        fileTimer.restart();
                    }

                    LText {
                        visible: input.text === ""
                        text: win.wallpaperMode ? "Pick a wallpaper" : "Search apps and files    ( > for commands )"
                        color: Ink.textFaint
                        font.pixelSize: 16
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Keys.onPressed: e => {
                        const cols = Math.max(1, Math.floor(grid.width / grid.cellWidth));
                        const list = win.commandMode ? cmdList : grid;
                        const count = win.commandMode ? win.commands.length : win.wallpaperMode ? win.walls.length : win.apps.length;
                        if (e.key === Qt.Key_Escape) {
                            if (Launcher.picker !== "") { Launcher.picker = ""; input.text = ""; }
                            else Launcher.close();
                        } else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
                            win.launchCurrent();
                        } else if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                            const i = win.categories.findIndex(c => c.key === win.category);
                            const d = e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier) ? -1 : 1;
                            win.category = win.categories[(i + d + win.categories.length) % win.categories.length].key;
                            grid.currentIndex = 0;
                        } else if (count > 0 && (e.key === Qt.Key_Right || e.key === Qt.Key_Left || e.key === Qt.Key_Down || e.key === Qt.Key_Up)) {
                            const step = win.commandMode ? 1 : (e.key === Qt.Key_Down || e.key === Qt.Key_Up ? cols : 1);
                            const dir = e.key === Qt.Key_Right || e.key === Qt.Key_Down ? 1 : -1;
                            if (win.commandMode && (e.key === Qt.Key_Left || e.key === Qt.Key_Right)) return;
                            list.currentIndex = Math.max(0, Math.min(count - 1, list.currentIndex + dir * step));
                        } else return;
                        e.accepted = true;
                    }
                }
            }

            // Category chips
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 34
                visible: !win.commandMode && !win.wallpaperMode
                contentWidth: chips.implicitWidth
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Row {
                    id: chips
                    spacing: 8
                    Repeater {
                        model: win.categories
                        Rectangle {
                            required property var modelData
                            readonly property bool on: win.category === modelData.key
                            height: 32
                            width: chipText.implicitWidth + 26
                            radius: 10
                            color: on ? Ink.chipOn : chipMouse.containsMouse ? Ink.tint(0.16) : Ink.chip
                            border.width: on ? 0 : 1
                            border.color: Ink.stroke
                            Behavior on color { ColorAnimation { duration: Ink.fast } }
                            LText {
                                id: chipText
                                anchors.centerIn: parent
                                text: modelData.name
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: parent.on ? Ink.chipOnText : Ink.text
                            }
                            MouseArea {
                                id: chipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { win.category = modelData.key; grid.currentIndex = 0; input.forceActiveFocus(); }
                            }
                        }
                    }
                }
            }

            // Home: pinned apps + recommended (recent files)
            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.home
                clip: true
                contentHeight: homeCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: homeCol
                    width: parent.width
                    spacing: 10

                    Item {
                        width: parent.width
                        height: 24
                        LText {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.pinnedApps.length > 0 ? "Pinned" : "Suggested"
                            font.family: Ink.mono
                            font.pixelSize: 11
                            font.letterSpacing: 1.4
                            font.capitalization: Font.AllUppercase
                            color: Ink.textDim
                        }
                        LText {
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.pinnedApps.length > 0 ? "Right-click to unpin" : "Right-click any app to pin it here"
                            font.pixelSize: 11
                            color: Ink.textFaint
                        }
                    }

                    Grid {
                        id: pinGrid
                        columns: 6
                        width: parent.width
                        readonly property real cw: width / columns
                        Repeater {
                            model: win.homeApps
                            Item {
                                id: pin
                                required property var modelData
                                width: pinGrid.cw
                                height: 96
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    radius: 10
                                    color: pinMouse.containsMouse ? Ink.glassHover : "transparent"
                                    Behavior on color { ColorAnimation { duration: Ink.fast } }
                                }
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    AppIcon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        size: 44
                                        entry: pin.modelData ?? null
                                        scale: pinMouse.pressed ? 0.88 : pinMouse.containsMouse ? 1.06 : 1
                                        Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }
                                    }
                                    LText {
                                        width: pinGrid.cw - 12
                                        horizontalAlignment: Text.AlignHCenter
                                        text: pin.modelData?.name ?? ""
                                        font.pixelSize: 11
                                        maximumLineCount: 2
                                        wrapMode: Text.Wrap
                                    }
                                }
                                MouseArea {
                                    id: pinMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) win.showMenu(pin.modelData, pinMouse, mouse.x, mouse.y);
                                        else Launcher.activate(pin.modelData);
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: 28
                        visible: win.recentFiles.length > 0
                        LText {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.bottom: parent.bottom
                            text: "Recommended"
                            font.family: Ink.mono
                            font.pixelSize: 11
                            font.letterSpacing: 1.4
                            font.capitalization: Font.AllUppercase
                            color: Ink.textDim
                        }
                    }

                    Grid {
                        id: recGrid
                        columns: 2
                        width: parent.width
                        rowSpacing: 4
                        columnSpacing: 6
                        Repeater {
                            model: win.recentFiles
                            Rectangle {
                                id: rec
                                required property var modelData
                                width: (recGrid.width - recGrid.columnSpacing) / 2
                                height: 52
                                radius: 8
                                color: recMouse.containsMouse ? Ink.glassHover : "transparent"
                                Rectangle {
                                    id: recIcon
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 36; height: 36; radius: 6
                                    color: Ink.tint(0.08)
                                    LIcon { anchors.centerIn: parent; name: win.fileIcon(rec.modelData.path); size: 20; color: Ink.accentHi }
                                }
                                Column {
                                    anchors.left: recIcon.right
                                    anchors.leftMargin: 10
                                    anchors.right: parent.right
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1
                                    LText { width: parent.width; text: rec.modelData.path.split("/").pop(); font.pixelSize: 12; elide: Text.ElideMiddle }
                                    LText { width: parent.width; text: win.whenText(rec.modelData.when); font.pixelSize: 11; color: Ink.textFaint }
                                }
                                MouseArea {
                                    id: recMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.openFile(rec.modelData.path)
                                }
                            }
                        }
                    }
                }
            }

            // App grid (or wallpaper grid)
            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !win.commandMode && !win.home
                clip: true
                cellWidth: win.wallpaperMode ? Math.floor(width / 3) : Math.floor(width / 5)
                cellHeight: win.wallpaperMode ? Math.floor(cellWidth * 0.68) : 104
                model: win.wallpaperMode ? win.walls : win.apps
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: Ink.fast
                currentIndex: 0
                keyNavigationEnabled: false

                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    readonly property bool current: GridView.isCurrentItem
                    width: grid.cellWidth
                    height: grid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 10
                        color: cell.current ? Ink.tint(0.14) : cellMouse.containsMouse ? Ink.glassHover : "transparent"
                        border.width: cell.current ? 1 : 0
                        border.color: Ink.stroke
                        Behavior on color { ColorAnimation { duration: Ink.fast } }
                    }

                    // App cell
                    Column {
                        visible: !win.wallpaperMode
                        anchors.centerIn: parent
                        spacing: 7
                        AppIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            size: 50
                            entry: win.wallpaperMode ? null : (cell.modelData ?? null)
                            scale: cellMouse.pressed ? 0.88 : cellMouse.containsMouse ? 1.06 : 1
                            Behavior on scale { NumberAnimation { duration: Ink.fast; easing.type: Easing.OutBack } }
                        }
                        LText {
                            width: grid.cellWidth - 14
                            horizontalAlignment: Text.AlignHCenter
                            text: cell.modelData?.name ?? ""
                            font.pixelSize: 12
                            maximumLineCount: 2
                            wrapMode: Text.Wrap
                        }
                    }

                    // Wallpaper cell
                    ClippingRectangle {
                        visible: win.wallpaperMode
                        anchors.fill: parent
                        anchors.margins: 8
                        radius: 7
                        color: Ink.field
                        border.width: (cell.modelData?.path ?? "") === Wallpaper.current ? 2 : 0
                        border.color: Ink.accentHi
                        Image {
                            anchors.fill: parent
                            source: win.wallpaperMode ? Wallpaper.thumb(cell.modelData.path) : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(320, 200)
                            asynchronous: true
                        }
                    }

                    MouseArea {
                        id: cellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton && !win.wallpaperMode) win.showMenu(cell.modelData, cellMouse, mouse.x, mouse.y);
                            else Launcher.activate(cell.modelData);
                        }
                    }
                }

                LText {
                    anchors.centerIn: parent
                    visible: grid.count === 0 && win.files.length === 0
                    text: Launcher.search === "" ? "Nothing here yet" : "No apps match “" + input.text + "”"
                    color: Ink.textFaint
                }
            }

            // Commands list ( > )
            ListView {
                id: cmdList
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: win.commandMode
                model: win.commands
                spacing: 4
                clip: true
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: cmdList.width
                    height: 44
                    radius: 7
                    color: ListView.isCurrentItem ? Ink.tint(0.14) : rowMouse.containsMouse ? Ink.glassHover : "transparent"
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12
                        LIcon { name: row.modelData.icon; size: 20 }
                        LText { text: row.modelData.name; font.pixelSize: 14 }
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Launcher.activate(row.modelData)
                    }
                }
            }

            // Files from Index's search
            ColumnLayout {
                Layout.fillWidth: true
                visible: win.files.length > 0 && !win.commandMode && !win.wallpaperMode
                spacing: 2

                LText {
                    text: "Files"
                    color: Ink.textDim
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    Layout.leftMargin: 6
                }
                Repeater {
                    model: win.files
                    Rectangle {
                        id: fileRow
                        required property string modelData
                        Layout.fillWidth: true
                        height: 34
                        radius: 6
                        color: fileMouse.containsMouse ? Ink.glassHover : "transparent"
                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 10
                            LIcon { name: "description"; size: 18; color: Ink.textDim }
                            LText {
                                width: parent.width - 30
                                text: fileRow.modelData.split("/").pop() + "   " + fileRow.modelData.replace(Quickshell.env("HOME"), "~").split("/").slice(0, -1).join("/")
                                font.pixelSize: 13
                                elide: Text.ElideMiddle
                            }
                        }
                        MouseArea {
                            id: fileMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.openFile(fileRow.modelData)
                        }
                    }
                }
            }

            // Footer: who's here, and the power controls
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Ink.stroke }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    width: 30; height: 30; radius: 8
                    color: Ink.accent
                    LText {
                        anchors.centerIn: parent
                        text: (Quickshell.env("USER") ?? "?").charAt(0).toUpperCase()
                        font.weight: Font.Bold
                        color: Ink.textOnAccent
                    }
                }
                LText {
                    text: Quickshell.env("USER") ?? ""
                    font.weight: Font.Medium
                }
                Item { Layout.fillWidth: true }
                LText {
                    visible: win.confirm !== ""
                    text: "Click again"
                    color: Ink.danger
                    font.pixelSize: Ink.small
                }
                LButton { icon: "settings"; onClicked: { Launcher.close(); GlobalStates.openSettings(""); } }
                LButton { icon: "palette"; onClicked: { const sc = GlobalStates.screen; Launcher.close(); Look.togglePersonalize(sc); } }
                LButton { icon: "wallpaper"; onClicked: Launcher.enterWallpapers() }
                LButton { icon: "lock"; onClicked: { Launcher.close(); Power.lock(); } }
                LButton { icon: "bedtime"; onClicked: { Launcher.close(); Power.suspend(); } }
                LButton { icon: "logout"; base: win.confirm === "logout" ? Qt.rgba(1, 0.37, 0.34, 0.35) : "transparent"; onClicked: win.guarded("logout", () => Power.logout()) }
                LButton { icon: "restart_alt"; base: win.confirm === "restart" ? Qt.rgba(1, 0.37, 0.34, 0.35) : "transparent"; onClicked: win.guarded("restart", () => Power.reboot()) }
                LButton { icon: "power_settings_new"; base: win.confirm === "shutdown" ? Qt.rgba(1, 0.37, 0.34, 0.35) : "transparent"; onClicked: win.guarded("shutdown", () => Power.shutdown()) }
            }
        }
    }
}
