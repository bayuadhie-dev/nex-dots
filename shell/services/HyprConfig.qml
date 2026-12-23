pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.theme

// Hands the settings that belong to Hyprland over to it, as Lua through `hyprctl eval`.
// Each part goes again when one of its settings changes, and all of them after a reload.
Singleton {
    id: root

    property var monitors: []                   // [{ name, make, model, modes, mode, x, y, scale, off, mirror }]

    readonly property var parts: ({
        input: () => {
            const i = Settings.input;
            return `hl.config({ input = { kb_layout = ${str(i.layout)}, repeat_rate = ${i.repeatRate}, repeat_delay = ${i.repeatDelay}, sensitivity = ${i.sensitivity}, `
                + `accel_profile = "${i.flatAccel ? "flat" : "adaptive"}", natural_scroll = ${i.naturalScroll}, `
                + `touchpad = { natural_scroll = ${i.naturalScroll}, tap_to_click = ${i.tapToClick}, disable_while_typing = ${i.disableWhileTyping} } } })`;
        },
        look: () => {
            const w = Settings.windows, b = Settings.blur, o = w.opacity / 100;
            return `hl.config({ general = { gaps_in = ${w.gapsIn}, gaps_out = ${w.gapsOut} }, decoration = { rounding = ${w.rounding}, active_opacity = ${o}, inactive_opacity = ${o}, `
                + `blur = { enabled = ${w.blurOn}, size = ${b.size}, passes = ${b.passes} } } })`;
        },
        // a thin line round every window, bright on the one in use
        edge: () => `hl.config({ general = { border_size = 2, col = { active_border = "rgba(${String(Look.accent).slice(-6)}ff)", inactive_border = "${Look.windowsDark ? "rgba(2a2a2ad0)" : "rgba(d8d8d8d0)"}" } } })`,
        apps: () => Object.entries(Settings.parse(Settings.windows.appOpacity, {}))
            .map(([c, p]) => `hl.window_rule({ name = ${str("nex-opacity-" + c)}, match = { class = ${str("^(" + c.replace(/[.+*?()[\]{}^$|\\]/g, "\\$&") + ")$")} }, opacity = "${p / 100} ${p / 100}" })`).join("\n"),
        displays: () => Object.entries(Settings.parse(Settings.displays.monitors, {})).map(([n, m]) => rule(n, m)).join("\n")
    })
    function str(s) { return JSON.stringify(String(s)); }      // Lua reads these escapes the same way
    function rule(name, m) {
        return m.off ? `hl.monitor({ output = ${str(name)}, disabled = true })`
            : `hl.monitor({ output = ${str(name)}, disabled = false, mode = ${str(m.mode ?? "preferred")}, position = ${str(m.position ?? "auto")}, scale = ${m.scale ?? 1}, mirror = ${str(m.mirror || "none")} })`;
    }

    property var due: []
    function apply(...names) { due = [...new Set(due.concat(names))]; soon.restart(); }
    function applyAll() { apply(...Object.keys(parts)); }
    Timer {
        id: soon
        interval: 120
        onTriggered: {
            if (!Settings.ready) return restart();
            const code = root.due.map(n => root.parts[n]()).filter(c => c !== "").join("\n");
            root.due = [];
            if (code !== "") Quickshell.execDetached(["hyprctl", "eval", code]);
        }
    }

    // A window's own opacity, by class; null takes it away
    function setAppOpacity(cls, percent) {
        const all = Settings.parse(Settings.windows.appOpacity, {});
        if (percent === null) { delete all[cls]; Quickshell.execDetached(["hyprctl", "eval", `hl.window_rule({ name = ${str("nex-opacity-" + cls)}, enabled = false })`]); }
        else all[cls] = percent;
        Settings.windows.appOpacity = JSON.stringify(all);
    }
    function setMonitor(name, change) {
        const all = Settings.parse(Settings.displays.monitors, {}), m = monitors.find(x => x.name === name);
        all[name] = Object.assign(m ? { mode: m.mode, position: m.x + "x" + m.y, scale: m.scale } : {}, all[name], change);
        Settings.displays.monitors = JSON.stringify(all);
    }

    Watch { group: Settings.input; part: "input" }
    Watch { group: Settings.windows; part: "look" }
    Watch { group: Settings.blur; part: "look" }
    Watch { group: Settings.displays; part: "displays" }
    Connections { target: Settings.windows; function onAppOpacityChanged() { root.apply("apps"); } }
    Connections { target: Look; function onAccentChanged() { root.apply("edge"); } function onWindowsDarkChanged() { root.apply("edge"); } }
    component Watch: QtObject {
        required property JsonObject group
        required property string part
        readonly property string all: Settings.ready ? Settings.fields(group === Settings.input ? "input" : group === Settings.blur ? "blur" : group === Settings.displays ? "displays" : "windows").map(k => group[k]).join("|") : ""
        onAllChanged: if (all !== "") root.apply(part)
    }

    // ── the laptop panel rests at 60 Hz without the charger ──
    readonly property bool resting: Settings.power.slowPanelOnBattery && Battery.available && !Battery.pluggedIn
    onRestingChanged: pace.restart()
    Timer {
        id: pace
        interval: 1500
        onTriggered: {
            const m = root.monitors.find(x => /^(eDP|LVDS)/.test(x.name));
            if (!m || m.off) return;
            const size = m.mode.split("@")[0], rates = m.modes.filter(x => x.startsWith(size + "@")).map(x => parseFloat(x.split("@")[1])).sort((a, b) => a - b);
            if (rates.length < 2) return;
            const hz = root.resting ? rates.reduce((a, b) => Math.abs(b - 60) < Math.abs(a - 60) ? b : a) : rates[rates.length - 1];
            Quickshell.execDetached(["hyprctl", "eval", root.rule(m.name, { mode: size + "@" + hz, position: m.x + "x" + m.y, scale: m.scale, mirror: m.mirror })]);
        }
    }

    function refresh() { ask.running = true; }
    Process {
        id: ask
        running: true
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const first = root.monitors.length === 0;
                root.monitors = Settings.parse(text, []).map(m => ({ name: m.name, make: m.make, model: m.model, modes: m.availableModes.map(x => x.replace("Hz", "")), mode: `${m.width}x${m.height}@${m.refreshRate.toFixed(2)}`,
                                                                    width: m.width, height: m.height, x: m.x, y: m.y, scale: m.scale, off: m.disabled, disabled: m.disabled, mirror: m.mirrorOf === "none" ? "" : m.mirrorOf, mirrorOf: m.mirrorOf }));
                if (first && root.resting) pace.restart();
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(e) {
            if (e.name === "configreloaded") root.applyAll();
            else if (e.name.startsWith("monitoradded") || e.name.startsWith("monitorremoved")) root.refresh();
        }
    }
}
