pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Every choice the user can make, in one JSON file that is also pleasant to edit by hand.
// Lists and maps are stored as JSON text: a JsonAdapter only watches plain values.
Singleton {
    id: root

    readonly property string file: Paths.config + "/settings.json"
    property bool ready: false
    property var defaults: ({})

    readonly property JsonObject clock: store.clock
    readonly property JsonObject notch: store.notch
    readonly property JsonObject bar: store.bar
    readonly property JsonObject theme: store.theme
    readonly property JsonObject wallpaper: store.wallpaper
    readonly property JsonObject windows: store.windows
    readonly property JsonObject blur: store.blur
    readonly property JsonObject apps: store.apps
    readonly property JsonObject input: store.input
    readonly property JsonObject displays: store.displays
    readonly property JsonObject power: store.power
    readonly property JsonObject sound: store.sound
    readonly property JsonObject quickSettings: store.quickSettings
    readonly property JsonObject notifications: store.notifications
    readonly property JsonObject screenshot: store.screenshot
    readonly property JsonObject recorder: store.recorder
    readonly property JsonObject weather: store.weather
    readonly property JsonObject screenTime: store.screenTime
    readonly property JsonObject reminders: store.reminders
    readonly property JsonObject pomodoro: store.pomodoro

    signal restored(string group)

    function fields(group) {
        const o = root[group], names = [];
        for (const k in o)
            if (k !== "objectName" && typeof o[k] !== "function") names.push(k);
        return names;
    }

    // Puts a group, or only the given names in it, back to how it shipped
    function restore(group, names) {
        const was = defaults[group];
        if (!was) return;
        for (const k of names ?? Object.keys(was)) root[group][k] = was[k];
        restored(group);
    }

    function restoreAll() {
        for (const g of Object.keys(defaults))
            if (!["reminders", "screenTime", "apps"].includes(g)) restore(g, Object.keys(defaults[g]).filter(k => k !== "path"));
    }

    // Parsing the text fields, with something sensible when a hand edit went wrong
    function parse(text, otherwise) {
        try { return JSON.parse(text) ?? otherwise; } catch (e) { return otherwise; }
    }

    Component.onCompleted: {
        const all = {};
        for (const g of ["clock", "notch", "bar", "theme", "wallpaper", "windows", "blur", "apps", "input", "displays", "power", "sound", "quickSettings",
                         "notifications", "screenshot", "recorder", "weather", "screenTime", "reminders", "pomodoro"]) {
            all[g] = {};
            for (const k of fields(g)) all[g][k] = root[g][k];
        }
        defaults = all;
        disk.path = file;
    }

    Timer { id: later; interval: 250; onTriggered: disk.writeAdapter() }

    FileView {
        id: disk
        watchChanges: true
        printErrors: false
        atomicWrites: true
        onFileChanged: reload()
        onLoaded: root.ready = true
        onLoadFailed: { root.ready = true; later.restart(); }     // first start: write the defaults out
        onAdapterUpdated: if (root.ready) later.restart()

        JsonAdapter {
            id: store

            property JsonObject clock: JsonObject {
                property bool use24h: true
            }
            property JsonObject notch: JsonObject {
                property bool enabled: true
                property bool showClock: true
                property bool showLyrics: true
                property bool weatherSkin: true          // the weather of outside, inside the pill
                property bool quotaDrop: true            // a bead when the Claude quota ticks up
                property bool notifyDrop: true           // a bead when one of notifyApps has a message
                property string notifyApps: "whatsapp"   // comma separated, matched on app name or desktop entry
            }
            property JsonObject bar: JsonObject {
                property string dockPinned: "[]"         // desktop entry ids
                property bool visualizer: true
                property int osdDuration: 1500
                property bool eventVolume: true
                property bool eventBrightness: true
                property bool eventCharger: true
                property bool eventLowBattery: true
            }
            property JsonObject theme: JsonObject {
                property bool reduceMotion: false
            }
            property JsonObject wallpaper: JsonObject {
                property string path: ""
                property string directory: ""
                property string transition: "wipe"
                property bool paused: false
                property bool pauseOnBattery: false
                property bool pauseOnFullscreen: true
                property bool liveEye: false             // the drawn eye over the wallpaper; a shader that never rests
                property int eyeStage: 4                 // 1..6
            }
            property JsonObject windows: JsonObject {
                property int gapsIn: 5
                property int gapsOut: 10
                property int rounding: 10
                property int opacity: 100
                property bool blurOn: true
                property string appOpacity: "{}"         // class -> percent
            }
            property JsonObject blur: JsonObject {
                property int size: 4
                property int passes: 2
            }
            property JsonObject apps: JsonObject {
                property string terminal: ""
                property string browser: ""
                property string files: ""
                property string editor: ""
            }
            property JsonObject input: JsonObject {
                property string layout: "us"
                property int repeatRate: 30
                property int repeatDelay: 400
                property real sensitivity: 0
                property bool flatAccel: false
                property bool naturalScroll: false
                property bool tapToClick: true
                property bool disableWhileTyping: true
            }
            property JsonObject displays: JsonObject {
                property string monitors: "{}"           // name -> { mode, position, scale, off, mirror }
            }
            property JsonObject power: JsonObject {
                property int lowBattery: 20
                property bool slowPanelOnBattery: true   // laptop panel at 60 Hz without the charger
            }
            property JsonObject sound: JsonObject {
                property bool bluetoothFirst: true
                property bool feedback: false
            }
            property JsonObject quickSettings: JsonObject {
                property string tiles: "wifi,bluetooth,dnd,darkMode,mic,powerMode,record,screenshot,keepAwake,project,fanProfile,kbdBacklight,chargeFull,assistant"
            }
            property JsonObject notifications: JsonObject {
                property int normalTimeout: 5000
                property int urgentTimeout: 12000
                property bool doNotDisturb: false
            }
            property JsonObject screenshot: JsonObject {
                property bool copy: true
                property bool notify: true
                property bool freeze: true
            }
            property JsonObject recorder: JsonObject {
                property bool sound: true
                property bool useRegion: false
                property int framerate: 60
            }
            property JsonObject weather: JsonObject {
                property bool useLocation: true
                property string city: ""
            }
            property JsonObject screenTime: JsonObject {
                property string daily: "{}"
            }
            property JsonObject reminders: JsonObject {
                property string items: "[]"
            }
            property JsonObject pomodoro: JsonObject {
                property int workMinutes: 25
                property int breakMinutes: 5
                property string phase: "work"
                property real endsAt: 0
                property bool running: false
            }
        }
    }
}
