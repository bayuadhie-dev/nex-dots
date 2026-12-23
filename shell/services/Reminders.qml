pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property var items: []

    function parse(raw) {
        try {
            const data = JSON.parse(raw);
            return Array.isArray(data) ? data : [];
        } catch (e) {
            return [];
        }
    }

    function sync() {
        items = parse(Settings.reminders.items);
    }

    function save(next) {
        items = next;
        Settings.reminders.items = JSON.stringify(next);
    }

    function add(text) {
        const trimmed = text.trim();
        if (trimmed === "") return;
        save(items.concat([{ id: Date.now().toString(36), text: trimmed, done: false }]));
    }

    function toggle(id) {
        save(items.map(i => i.id === id ? Object.assign({}, i, { done: !i.done }) : i));
    }

    function remove(id) {
        save(items.filter(i => i.id !== id));
    }

    function clearDone() {
        save(items.filter(i => !i.done));
    }

    Connections {
        target: Settings.reminders
        function onItemsChanged() {
            if (Settings.reminders.items !== JSON.stringify(root.items)) root.sync();
        }
    }

    Connections {
        target: Settings
        function onReadyChanged() { root.sync(); }
    }

    Component.onCompleted: if (Settings.ready) sync()
}
