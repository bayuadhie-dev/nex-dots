pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The apps behind the shortcuts. The choice is written to hypr/apps.lua, which the keybinds read.
Singleton {
    id: root

    readonly property var roles: [
        { key: "terminal", usual: "kitty", name: "Terminal", icon: "terminal", is: ["TerminalEmulator"] },
        { key: "browser", usual: "firefox", name: "Browser", icon: "public", is: ["WebBrowser"] },
        { key: "files", usual: "nautilus", name: "Files", icon: "folder", is: ["FileManager"] },
        { key: "editor", usual: "code", name: "Editor", icon: "edit_note", is: ["TextEditor", "IDE"] }
    ]
    readonly property var all: DesktopEntries.applications.values.filter(e => !e.noDisplay).sort((a, b) => a.name.localeCompare(b.name))

    function candidates(role) { const is = roles.find(r => r.key === role)?.is ?? []; return all.filter(e => e.categories.some(c => is.includes(c))); }
    function entry(role) { return all.find(e => e.id === Settings.apps[role]) ?? null; }
    function choose(role, e) { Settings.apps[role] = e.id; write(); }

    function write() {
        const word = a => /^[\w@%+=:,.\/-]+$/.test(a) ? a : "'" + a.replace(/'/g, "'\\''") + "'";
        const rows = roles.map(r => ({ r: r.key, e: entry(r.key) })).filter(x => x.e)
            .map(x => `    ${x.r} = ${JSON.stringify(x.e.command.map(word).join(" "))},`);
        out.setText(`-- Written by the shell (Settings > Apps)\nreturn {\n${rows.join("\n")}\n}\n`);
    }
    FileView { id: out; path: Paths.config + "/apps.lua"; preload: false; printErrors: false }
}
