pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The notification server. What arrives is stacked by app into a toast ("group"); every
// arrival also goes on the missed list, and leaves it when it is opened or dismissed.
//   shown    keys of the toasts on screen, oldest first     leaving  those playing their exit
//   toasts   key -> { key, data, entries: [{ id, time, data, live }], left (ms), revision }
Singleton {
    id: root

    property var shown: []
    property var leaving: []
    property var toasts: ({})
    property int revision: 0                    // bindings can't see into `toasts`: they read this
    property bool paused: false                 // the pointer is on a toast

    signal arrived(string key, var data)        // every arrival, shown or not; the notch listens

    readonly property NotificationServer server: NotificationServer {
        keepOnReload: true
        actionsSupported: true
        actionIconsSupported: false
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true
        persistenceSupported: true
        inlineReplySupported: true              // without this no app ever offers one
        onNotification: n => { n.tracked = true; root.take(n); }
    }

    function group(key) { return toasts[key] ?? null; }
    function newest(key) { const l = toasts[key]?.entries; return l ? l[l.length - 1] : null; }
    function live(key) { return newest(key)?.live ?? null; }
    function isUrgent(d) { return d?.urgency === NotificationUrgency.Critical; }
    function changed() { revision++; }

    // Plain values: the notification itself is gone the moment its app closes it
    function copyOf(n) {
        return { appName: n.appName, appIcon: n.appIcon, image: n.image, summary: n.summary, body: n.body, urgency: n.urgency, desktopEntry: n.desktopEntry };
    }

    // The notch shows these apps' messages itself; a toast would be the same thing twice
    function inNotch(n) {
        if (!Settings.notch.enabled || !Settings.notch.notifyDrop) return false;
        const who = (n.appName + "\n" + n.desktopEntry).toLowerCase();
        return Settings.notch.notifyApps.toLowerCase().split(",").some(a => a.trim() !== "" && who.includes(a.trim()));
    }

    function take(n) {
        const key = (n.desktopEntry || n.appName || "unknown") + (isUrgent(n) ? "!" : "");
        const data = copyOf(n), now = Date.now();
        const t = toasts[key] ?? { key: key, entries: [] };
        // the same id again is an update, not a second message
        const old = t.entries.findIndex(e => e.id === n.id);
        if (old >= 0) t.entries.splice(old, 1);
        t.entries.push({ id: n.id, time: now, data: data, live: n });
        if (t.entries.length > 20) t.entries.shift();
        t.data = data;
        t.left = n.expireTimeout > 0 ? n.expireTimeout : isUrgent(n) ? Settings.notifications.urgentTimeout : Settings.notifications.normalTimeout;
        toasts[key] = t;
        n.closed.connect(() => root.gone(key, n.id));
        if (!n.transient) keep(n.id, data, now);

        leaving = leaving.filter(k => k !== key);
        if (!inNotch(n) && (!Dnd.enabled || isUrgent(n)) && !shown.includes(key)) shown = shown.concat(key);
        changed();
        arrived(key, data);
    }

    // Its app took it back, or an action closed it
    function gone(key, id) {
        const t = toasts[key];
        const e = t?.entries.find(x => x.id === id);
        if (!e) return;
        e.live = null;
        if (t.entries.every(x => !x.live)) leave(key);
        changed();
    }

    // Toasts count down together, and all wait while the pointer rests on one of them
    Timer {
        interval: 200; repeat: true
        running: root.shown.length > 0 && !root.paused && !Lock.wanted
        onTriggered: { for (const k of root.shown) { const t = root.toasts[k]; if (t && !root.leaving.includes(k) && (t.left -= interval) <= 0) root.leave(k); } }
    }
    function leave(key) {
        if (!shown.includes(key)) { drop(key); return; }
        if (!leaving.includes(key)) leaving = leaving.concat(key);
        sweep.restart();
    }
    function finish(key) {                      // the card has left the screen
        if (!leaving.includes(key)) return;     // something new came in meanwhile
        shown = shown.filter(k => k !== key);
        leaving = leaving.filter(k => k !== key);
        drop(key);
    }
    Timer { id: sweep; interval: 1500; onTriggered: { for (const k of root.leaving.slice()) root.finish(k); } }     // a card that never reported back
    // Forgotten here, but kept with the app while it can still be answered
    function drop(key) {
        if (toasts[key]?.entries.some(e => e.live)) return;
        delete toasts[key];
        changed();
    }

    function dismiss(key) {
        const t = toasts[key];
        if (!t) return;
        for (const e of t.entries) { forgetId(e.id); const n = e.live; e.live = null; n?.dismiss(); }
        leave(key);
    }
    function activate(key) {
        const t = toasts[key], n = live(key);
        if (!t) return;
        const main = n?.actions.find(a => a.identifier === "default");
        if (main) main.invoke();
        else bringForward(t.data);
        for (const e of t.entries) forgetId(e.id);
        leave(key);
    }
    function bringForward(d) {
        const id = DesktopEntries.heuristicLookup(d.desktopEntry || d.appName)?.id;
        if (id && (Dock.apps[id]?.windows.length ?? 0) > 0) Dock.focusWindow(Dock.apps[id].windows[0]);
        else if (id && d.desktopEntry) Dock.launch(id);
    }

    function hasReply(key) { return live(key)?.hasInlineReply ?? false; }
    function replyPlaceholder(key) { return live(key)?.inlineReplyPlaceholder ?? ""; }
    function reply(key, text) {
        const n = live(key);
        if (!n?.hasInlineReply) return false;
        n.sendInlineReply(text);
        for (const e of toasts[key]?.entries ?? []) forgetId(e.id);
        leave(key);
        return true;
    }

    function iconFor(d) {
        const i = d?.appIcon ?? "";
        if (i.startsWith("/")) return "file://" + i;
        if (i.includes("://")) return i;
        const e = DesktopEntries.heuristicLookup(d?.desktopEntry || d?.appName || "");
        return Quickshell.iconPath(i || e?.icon || "", "dialog-information");
    }

    // ── missed ─────────────────────────────────────────────────────────
    // One row per message, newest first; the same text again only raises its count
    property var missed: []                     // [{ id, count, time, data }]
    readonly property int missedCount: missed.reduce((n, m) => n + m.count, 0)
    readonly property var missedApps: {
        const by = {};
        for (const m of missed) {
            const name = m.data.appName || "Unknown";
            by[name] = by[name] || { name: name, count: 0, items: [], data: m.data };
            by[name].items.push({ id: m.id, count: m.count, time: m.time, summary: m.data.summary, data: m.data });
            by[name].count += m.count;
        }
        return Object.values(by);
    }

    function keep(id, data, time) {
        const same = missed.find(m => m.data.appName === data.appName && m.data.summary === data.summary && m.data.body === data.body);
        const d = Object.assign({}, data);
        if (d.image.startsWith("image://") && !d.image.startsWith("image://icon")) d.image = "";     // lives only as long as its app
        missed = [{ id: id, count: (same?.count ?? 0) + 1, time: time, data: d }].concat(missed.filter(m => m !== same && m.id !== id)).slice(0, 200);
        save.restart();
    }
    function forgetId(id) {
        const left = missed.filter(m => m.id !== id);
        if (left.length !== missed.length) { missed = left; save.restart(); }
    }
    function forget(item) { missed = missed.filter(m => m.time !== item.time || m.id !== item.id); save.restart(); }
    function clearMissed() { missed = []; save.restart(); }
    function openMissed(item) {
        const n = server.trackedNotifications.values.find(x => x.id === item.id && x.summary === item.summary);
        const main = n?.actions.find(a => a.identifier === "default");
        if (main) main.invoke();
        else bringForward(item.data);
        forget(item);
    }

    Timer { id: save; interval: 800; onTriggered: disk.setText(JSON.stringify(root.missed)) }
    FileView {
        id: disk
        path: Paths.state + "/missed.json"
        printErrors: false
        // ids start again with every server, so the old ones must not match a new message
        onLoaded: root.missed = root.missed.concat(Settings.parse(text(), []).map((m, i) => Object.assign(m, { id: -1 - i })))
    }
}
