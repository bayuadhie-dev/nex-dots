import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services
import qs.theme
import qs.widgets.nex
import "Pages.js" as Pages

// The settings: pages on the left, one of them on the right, a search over all of them
Item {
    id: root

    property int at: 0
    readonly property var page: Pages.pages[at]
    readonly property bool finding: find.text.trim() !== ""
    readonly property var rows: finding ? Pages.search(find.text) : page.rows
    function go(i) { at = i; find.text = ""; }

    readonly property string asked: GlobalStates.settingsPage
    onAskedChanged: if (asked !== "") go(Pages.indexOf(asked))
    Component.onCompleted: if (asked !== "") go(Pages.indexOf(asked))
    onVisibleChanged: if (visible) { find.forceActiveFocus(); HyprConfig.refresh(); } else find.text = ""
    onAtChanged: { flick.contentY = 0; arrive.restart(); }

    // ── left ──
    Column {
        id: rail
        x: 14; y: 18; width: 200
        spacing: 2

        DotText { x: 12; text: "Settings"; font.pixelSize: 26 }
        Item { width: 1; height: 10 }
        Rectangle {
            width: parent.width; height: 36; radius: Ink.pillRadius
            color: Ink.field; border { width: 1; color: find.activeFocus ? Ink.strokeStrong : "transparent" }
            LIcon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: "search"; size: 17; color: Ink.textDim }
            TextInput {
                id: find
                anchors { fill: parent; leftMargin: 36; rightMargin: 10 }
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                color: Ink.text; selectionColor: Ink.text; selectedTextColor: Ink.textInverse
                font { family: Ink.font; pixelSize: 13 }
                Keys.onEscapePressed: { if (text !== "") text = ""; else GlobalStates.settingsOpen = false; }
                Keys.onUpPressed: root.go((root.at + Pages.pages.length - 1) % Pages.pages.length)
                Keys.onDownPressed: root.go((root.at + 1) % Pages.pages.length)
                LText { anchors.verticalCenter: parent.verticalCenter; visible: find.text === ""; text: "Search"; font.pixelSize: 13; color: Ink.textFaint }
            }
        }
        Item { width: 1; height: 8 }

        Repeater {
            model: Pages.pages
            Rectangle {
                id: tab
                required property var modelData
                required property int index
                readonly property bool on: root.at === index && !root.finding
                width: rail.width; height: 34; radius: Ink.pillRadius
                color: on ? Ink.text : tabOver.hovered ? Ink.glassHover : "transparent"
                LIcon { x: 11; anchors.verticalCenter: parent.verticalCenter; name: tab.modelData.icon; size: 18; color: tab.on ? Ink.textInverse : Ink.textDim }
                LText { x: 38; anchors.verticalCenter: parent.verticalCenter; text: tab.modelData.title; font.pixelSize: 13; color: tab.on ? Ink.textInverse : Ink.text }
                HoverHandler { id: tabOver; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: root.go(tab.index) }
            }
        }
    }
    Rectangle { x: 228; y: 18; width: 1; height: parent.height - 36; color: Ink.stroke }

    // ── right ──
    Flickable {
        id: flick
        anchors { fill: parent; leftMargin: 248; rightMargin: 20; topMargin: 18; bottomMargin: 6 }
        contentHeight: body.height + 24
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: body
            width: parent.width
            spacing: 8
            property real slide: 0
            transform: Translate { y: body.slide }
            ParallelAnimation {
                id: arrive
                NumberAnimation { target: body; property: "slide"; from: 14; to: 0; duration: Ink.medium; easing.type: Easing.OutCubic }
                NumberAnimation { target: body; property: "opacity"; from: 0; to: 1; duration: Ink.medium }
            }

            Item {
                width: parent.width; height: 40
                LText { anchors.verticalCenter: parent.verticalCenter; text: root.finding ? root.rows.length === 0 ? "Nothing found" : "Found" : root.page.title; font.pixelSize: 22; font.weight: Font.Medium }
                WordButton {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    visible: !root.finding && root.page.rows.length > 0
                    dark: false
                    text: "Restore"
                    onClicked: { for (const r of root.page.rows) Settings.restore(r.group, [r.key]) }
                }
            }

            Loader {
                width: parent.width
                active: root.visible && !root.finding && root.page.view !== undefined
                visible: active
                sourceComponent: ({ pictures: pictures, wifi: wifi, bluetooth: bluetooth, cable: cable, outputs: outputs, displays: displays, profile: profile, roles: roles, about: about })[root.page.view] ?? null
            }
            Repeater {
                model: root.rows
                Entry { required property var modelData; width: body.width; row: modelData }
            }
        }
    }

    // ── what isn't a plain value ──
    Component {
        id: pictures
        Column {
            bottomPadding: 8
            Grid {
                id: wall
                columns: 4; spacing: 8
                readonly property real cell: (body.width - spacing * (columns - 1)) / columns
                Repeater {
                    model: Wallpaper.files.slice(0, 60)
                    Cover {
                        id: pic
                        required property string modelData
                        width: wall.cell; height: width * 0.6; edge: 320
                        source: Wallpaper.thumb(modelData)
                        icon: "image"
                        Rectangle { anchors.fill: parent; radius: pic.radius; color: "transparent"; border { width: pic.modelData === Wallpaper.current ? 3 : 1; color: pic.modelData === Wallpaper.current ? Ink.text : Ink.stroke } }
                        LIcon { visible: Wallpaper.isVideo(pic.modelData); x: 8; y: 6; name: "movie"; size: 18; color: "white" }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Wallpaper.set(pic.modelData) }
                    }
                }
            }
            LText { visible: Wallpaper.files.length === 0; text: "No pictures in " + Wallpaper.directory; color: Ink.textDim }
        }
    }
    Component { id: wifi; WifiPanel { active: root.visible; page: true } }
    Component { id: bluetooth; BluetoothPanel { active: root.visible; page: true } }
    Component {
        id: cable
        Column {
            spacing: 8
            Entry {
                width: parent.width
                row: ({ icon: Ethernet.icon, title: Ethernet.status, note: Ethernet.connection })
                side: Ethernet.available && !Ethernet.unplugged ? plug : null
                Component { id: plug; WordButton { dark: false; text: Ethernet.connected ? "Disconnect" : "Connect"; onClicked: if (Ethernet.connected) Ethernet.disconnect(); else Ethernet.connect() } }
            }
            Repeater {
                model: [["tag", "Address", Ethernet.ip], ["speed", "Speed", Ethernet.speed], ["memory", "Hardware address", Ethernet.address], ["settings_ethernet", "Port", Ethernet.device]].filter(x => x[2] !== "")
                Entry { required property var modelData; width: parent.width; row: ({ icon: modelData[0], title: modelData[1], note: modelData[2] }) }
            }
        }
    }
    Component {
        id: outputs
        Column {
            spacing: 8
            LSlider { width: parent.width; icon: Audio.icon; label: Audio.percent + "%"; value: Audio.muted ? 0 : Audio.volume; onMoved: v => Audio.setVolume(v); onIconClicked: Audio.toggleMute() }
            Repeater {
                model: Audio.outputs
                Entry {
                    required property var modelData
                    width: parent.width
                    row: ({ icon: Audio.iconFor(modelData), title: Audio.label(modelData) })
                    side: modelData === Audio.sink ? tick : null
                    onClicked: Audio.setOutput(modelData)
                }
            }
        }
    }
    Component { id: tick; LIcon { name: "check"; size: 20 } }
    Component {
        id: displays
        Column {
            spacing: 8
            Repeater {
                model: HyprConfig.monitors
                Column {
                    id: mon
                    required property var modelData
                    readonly property string size: modelData.mode.split("@")[0]
                    readonly property var sizes: [...new Set(modelData.modes.map(m => m.split("@")[0]))].slice(0, 5)
                    readonly property var rates: [...new Set(modelData.modes.filter(m => m.startsWith(size + "@")).map(m => Math.round(parseFloat(m.split("@")[1]))))].slice(0, 5)
                    width: parent.width; spacing: 4
                    LLabel { topPadding: 6; text: modelData.name + "  ·  " + modelData.make }
                    Entry {
                        width: parent.width
                        row: ({ icon: "monitor", title: "On", note: HyprConfig.monitors.filter(m => !m.off).length === 1 && !mon.modelData.off ? "The only screen that is on" : "" })
                        side: Component { LSwitch { checked: !mon.modelData.off; enabled: mon.modelData.off || HyprConfig.monitors.filter(m => !m.off).length > 1; opacity: enabled ? 1 : 0.4; onToggled: { HyprConfig.setMonitor(mon.modelData.name, { off: !mon.modelData.off }); again.restart(); } } }
                    }
                    Entry {
                        visible: !mon.modelData.off; width: parent.width
                        row: ({ icon: "aspect_ratio", title: "Size" })
                        side: Component { Choice { dark: false; implicitWidth: mon.sizes.length * 84; options: mon.sizes; currentIndex: mon.sizes.indexOf(mon.size); onSelected: i => { HyprConfig.setMonitor(mon.modelData.name, { mode: mon.modelData.modes.find(m => m.startsWith(mon.sizes[i] + "@")) }); again.restart(); } } }
                    }
                    Entry {
                        visible: !mon.modelData.off; width: parent.width
                        row: ({ icon: "speed", title: "Pictures a second" })
                        side: Component { Choice { dark: false; implicitWidth: mon.rates.length * 60; options: mon.rates; currentIndex: mon.rates.indexOf(Math.round(parseFloat(mon.modelData.mode.split("@")[1]))); onSelected: i => { HyprConfig.setMonitor(mon.modelData.name, { mode: mon.modelData.modes.find(m => m.startsWith(mon.size + "@" + String(mon.rates[i]).slice(0, -1)) && Math.round(parseFloat(m.split("@")[1])) === mon.rates[i]) }); again.restart(); } } }
                    }
                    Entry {
                        visible: !mon.modelData.off; width: parent.width
                        row: ({ icon: "zoom_in", title: "Scale" })
                        side: Component { Choice { readonly property var steps: [1, 1.25, 1.5, 2]; dark: false; implicitWidth: 240; options: steps; currentIndex: steps.indexOf(mon.modelData.scale); onSelected: i => { HyprConfig.setMonitor(mon.modelData.name, { scale: steps[i] }); again.restart(); } } }
                    }
                }
            }
            Timer { id: again; interval: 900; onTriggered: HyprConfig.refresh() }
        }
    }
    Component {
        id: profile
        Entry { row: ({ icon: Power.profileIcon, title: "Power profile" }); side: Component { Choice { dark: false; implicitWidth: options.length * 104; options: Power.ladder.map(p => p.name); currentIndex: Power.ladder.indexOf(Power.step); onSelected: i => { while (Power.step !== Power.ladder[i] && i < Power.ladder.length) { const was = Power.step; Power.cycleProfile(); if (Power.step === was) break; } } } } }
    }
    Component {
        id: roles
        Column {
            id: list
            property string open: ""
            spacing: 8
            Repeater {
                model: Apps.roles
                Column {
                    id: role
                    required property var modelData
                    readonly property var chosen: { Settings.apps[modelData.key]; return Apps.entry(modelData.key); }
                    width: parent.width; spacing: 3
                    Entry {
                        width: parent.width
                        row: ({ icon: role.modelData.icon, title: role.modelData.name, note: role.chosen?.name ?? "Default: " + role.modelData.usual })
                        side: Component { LIcon { name: list.open === role.modelData.key ? "expand_less" : "expand_more"; size: 20; color: Ink.textDim } }
                        onClicked: list.open = list.open === role.modelData.key ? "" : role.modelData.key
                    }
                    Repeater {
                        model: list.open === role.modelData.key ? Apps.candidates(role.modelData.key) : []
                        Entry {
                            required property var modelData
                            x: 24; width: parent.width - 24
                            row: ({ icon: AppGlyph.forEntry(modelData), title: modelData.name })
                            side: modelData === role.chosen ? tick : null
                            onClicked: { Apps.choose(role.modelData.key, modelData); list.open = ""; }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: about
        Column {
            spacing: 8
            DotText { text: "nex"; font.pixelSize: 84 }
            LText { width: parent.width; text: "A desktop for Hyprland, drawn in dots."; color: Ink.textDim; bottomPadding: 10 }
            Repeater {
                model: [["person", SystemInfo.user + "@" + SystemInfo.host, "On for " + SystemInfo.uptime], ["memory", SystemStats.cpuName, "Processor"], ["description", Settings.file, "All settings, as text"]]
                Entry { required property var modelData; width: parent.width; row: ({ icon: modelData[0], title: modelData[1], note: modelData[2] }) }
            }
            WordButton { dark: false; text: "Restore all settings"; onClicked: Settings.restoreAll() }
        }
    }
}
