pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire

// Faders (SUPER+U, widgets/nex/FadersView.qml): the volume of every window, on the window.
// "Follow focus" keeps the window you are in at its own volume and turns the others down.
// Focusing a silent window changes nothing, so music does not jump while you type.
//
// An app's own volume (`base`) is kept apart from what is applied. Whatever is turned down is
// also noted on disk (`debts`): PipeWire remembers the low volume of an app that closes (and a
// shell restart forgets ours), so the next time that stream shows up it gets its own back.
Singleton {
    id: root

    readonly property bool ready: true
    readonly property real duck: 0.25
    property bool open: false
    property bool follow: false
    property var windows: []
    property var owner: ({})        // node id -> window pid
    property int lead: 0            // pid of the window that keeps its volume
    property int solo: 0            // pid that is alone audible (0 = nobody)
    property var base: ({})         // node id -> the app's own volume
    property var debts: []          // [{ name, own, applied }]

    readonly property var streams: Pipewire.nodes.values.filter(n => n.isStream && n.audio && owner[n.id] !== undefined)
    PwObjectTracker { objects: root.streams }

    function of(pid) { return streams.filter(n => owner[n.id] === pid); }
    function volumeOf(pid) {
        const s = of(pid);
        return s.length ? Math.max(...s.map(n => base[n.id] ?? n.audio.volume)) : 0;
    }
    function mutedOf(pid) {
        const s = of(pid);
        return s.length > 0 && s.every(n => n.audio.muted);
    }
    function lowered(pid) { return (follow && lead > 0 && pid !== lead) || (solo > 0 && pid !== solo); }

    function set(pid, v) {
        v = Math.max(0, Math.min(1, v));
        const b = Object.assign({}, base);
        for (const n of of(pid)) {
            b[n.id] = v;
            if (v > 0 && n.audio.muted) n.audio.muted = false;
        }
        base = b;
        apply();
    }
    function mute(pid) {
        const m = !mutedOf(pid);
        for (const n of of(pid)) n.audio.muted = m;
    }
    function toggleSolo(pid) { solo = solo === pid ? 0 : pid; apply(); }
    function toggleFollow() {
        follow = !follow;
        if (follow) {
            const top = windows.filter(w => of(w.pid).length).sort((x, y) => x.z - y.z)[0];
            lead = top?.pid ?? 0;
        } else lead = 0;
        apply();
    }

    function goal(n) {
        const pid = owner[n.id], own = base[n.id] ?? n.audio.volume;
        if (solo > 0) return pid === solo ? own : 0;
        return follow && lead > 0 && pid !== lead ? own * duck : own;
    }
    function apply() {
        // remember the volumes before anything is turned down
        const b = {};
        let grew = false;
        for (const n of streams) if (base[n.id] !== undefined) b[n.id] = base[n.id];
        for (const n of streams) if (b[n.id] === undefined && n.ready) { b[n.id] = n.audio.volume; grew = true; }
        if (grew || Object.keys(b).length !== Object.keys(base).length) base = b;
        store();
        seal.stop();
        glide.restart();
    }
    function store() {
        const now = streams.filter(n => goal(n) < (base[n.id] ?? n.audio.volume) - 0.004)
            .map(n => ({ name: n.name, own: base[n.id], applied: goal(n) }));
        const next = now.concat(debts.filter(d => !streams.some(n => n.name === d.name)));
        if (JSON.stringify(next) === JSON.stringify(debts)) return;
        debts = next;
        file.setText(JSON.stringify(next));
    }
    // Volumes slide instead of jumping
    Timer {
        id: glide
        interval: 30
        repeat: true
        onTriggered: {
            let busy = false;
            for (const n of root.streams) {
                if (!n.ready) continue;
                const to = root.goal(n), now = n.audio.volume, d = to - now;
                if (Math.abs(d) < 0.004) continue;
                n.audio.volume = Math.abs(d) < 0.02 ? to : now + d * 0.22;
                busy = true;
            }
            if (busy) return;
            stop();
            seal.pass = 0;
            seal.restart();
            // nothing is held down any more: the apps' own sliders rule again
            if (!root.follow && !root.solo) root.base = {};
        }
    }

    // PipeWire drops writes that come too fast, and the last one is the one that counts:
    // once the slide is over, write the final value again (a hair off first, or it is
    // skipped as unchanged)
    Timer {
        id: seal
        property int pass: 0
        property var goals: ({})
        interval: 120
        onTriggered: {
            if (pass === 0) {
                const g = {};
                for (const n of root.streams) if (n.ready) {
                    g[n.id] = n.audio.volume;
                    n.audio.volume = g[n.id] > 0.5 ? g[n.id] - 0.002 : g[n.id] + 0.002;
                }
                goals = g;
                pass = 1;
                restart();
            } else for (const n of root.streams) if (n.ready && goals[n.id] !== undefined) n.audio.volume = goals[n.id];
        }
    }

    FileView {
        id: file
        path: Paths.state + "/faders.json"
        blockLoading: true
        printErrors: false
    }
    Component.onCompleted: {
        try { debts = JSON.parse(file.text() || "[]"); } catch (e) {}
        if (debts.length) soon.start();
    }
    // PipeWire may have kept any value from the slide down, so "lower than its own" is the test
    function recover() {
        const b = Object.assign({}, base);
        let found = false;
        for (const n of streams) {
            if (b[n.id] !== undefined || !n.ready) continue;
            const d = debts.find(x => x.name === n.name && n.audio.volume < x.own - 0.004);
            if (d) { b[n.id] = d.own; found = true; }
        }
        if (!found) return;
        base = b;
        apply();
    }

    function toggle() {
        if (!open) {
            GlobalStates.closeAll();
            Versus.open = false;
            Strata.open = false;
            Singularity.open = false;
            Melt.open = false;
            Atrium.open = false;
            Metropolis.open = false;
            Cosmos.open = false;
            Nexus.open = false;
            Rewind.open = false;
            Xray.open = false;
            Cutout.picking = false;
            find.running = true;
        }
        open = !open;
    }

    Process {
        id: find
        command: ["python3", Quickshell.shellDir + "/assets/scripts/faders.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                root.windows = d.w;
                if (JSON.stringify(d.n) !== JSON.stringify(root.owner)) root.owner = d.n;
                if (root.solo && !d.w.some(w => w.pid === root.solo)) root.solo = 0;
                settle.restart();
            }
        }
    }
    // new streams need a moment to report their volume
    Timer { id: settle; interval: 250; onTriggered: { root.recover(); if (root.follow || root.solo) root.apply(); } }
    Timer { id: soon; interval: 500; onTriggered: find.running = true }
    Timer { running: root.open; interval: 1000; repeat: true; onTriggered: find.running = true }
    readonly property int streamCount: Pipewire.nodes.values.filter(n => n.isStream && n.audio).length
    onStreamCountChanged: if (follow || solo || debts.length) soon.restart()

    Connections {
        target: Hyprland
        enabled: root.follow
        function onRawEvent(ev) {
            if (ev.name !== "activewindowv2" || !ev.data) return;
            const d = String(ev.data), a = d.startsWith("0x") ? d : "0x" + d;
            const w = root.windows.find(x => x.a === a);
            if (!w) { soon.restart(); return; }
            if (w.pid === root.lead || !root.of(w.pid).length) return;
            root.lead = w.pid;
            root.apply();
        }
    }
    Connections { target: Lock; function onWantedChanged() { if (Lock.wanted) root.open = false; } }
    Connections { target: GlobalStates; function onOverviewOpenChanged() { if (GlobalStates.overviewOpen) root.open = false; } function onLauncherOpenChanged() { if (GlobalStates.launcherOpen) root.open = false; } }
    Connections { target: Rewind; function onOpenChanged() { if (Rewind.open) root.open = false; } }
    Connections { target: Xray; function onOpenChanged() { if (Xray.open) root.open = false; } }

    IpcHandler {
        target: "faders"
        function toggle(): void { root.toggle(); }
        function follow(): void { find.running = true; root.toggleFollow(); }
        function solo(pid: int): void { root.toggleSolo(pid); }
        function set(pid: int, percent: int): void { root.set(pid, percent / 100); }
        function status(): string {
            return JSON.stringify({ follow: root.follow, lead: root.lead, solo: root.solo,
                streams: root.streams.map(n => ({ id: n.id, name: n.name, pid: root.owner[n.id], volume: Math.round(n.audio.volume * 1000) / 1000, own: root.base[n.id] ?? null, muted: n.audio.muted })) });
        }
    }
}



