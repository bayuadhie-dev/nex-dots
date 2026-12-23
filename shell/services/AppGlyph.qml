pragma Singleton

import QtQuick
import Quickshell

// Monochrome line icons for apps (dot-pixel style). No line-icon theme for Linux apps
// fits the look, so each app is drawn with a thin Material Symbols Sharp glyph — the same
// family as every other icon in the shell. Matched on the desktop entry's icon name,
// id and name; then on its categories; else a generic app glyph.
Singleton {
    // [pattern, glyph], first match wins. Patterns are tested on "icon id name", lowercase.
    readonly property var rules: [
        [/kitty|ghostty|alacritty|foot|konsole|terminal|xterm|wezterm/, "terminal"],
        [/n?vim|gvim|micro|kate|kwrite|mousepad|texteditor|gedit|code|\bzed\b|sublime/, "code"],
        [/firefox|\bzen\b|librewolf/, "language"],
        [/chrome|chromium|brave|vivaldi|opera|edge|browser/, "public"],
        [/atlas/, "explore"],
        [/claude/, "asterisk"],
        [/whatsie|whatsapp|telegram|signal|discord|equibop|vesktop|slack|element/, "chat"],
        [/thunderbird|mail|geary|evolution/, "mail"],
        [/kcalc|qalculate|calculator/, "calculate"],
        [/libreoffice-writer|writer|word/, "description"],
        [/libreoffice-calc|calc$|sheets|spreadsheet/, "table_chart"],
        [/libreoffice-impress|impress|slides/, "slideshow"],
        [/libreoffice-draw|draw/, "draw"],
        [/libreoffice-math|\bmath\b/, "function"],
        [/libreoffice-base|dbeaver|sqlite|database/, "database"],
        [/libreoffice|office/, "docs"],
        [/okular|evince|pdf|zathura/, "picture_as_pdf"],
        [/dolphin|thunar|nautilus|files|nemo|pcmanfm/, "folder"],
        [/\bark\b|archive|file-roller|peazip/, "folder_zip"],
        [/gwenview|loupe|image|photo|lighttable|darktable|gimp|krita|inkscape/, "image"],
        [/spectacle|screenshot|flameshot/, "screenshot_region"],
        [/kooha|\bobs\b|recorder|vidcap|qv4l2|camera|cheese/, "videocam"],
        [/mpv|haruna|vlc|video|celluloid|totem/, "play_circle"],
        [/spotify|music|rhythmbox|elisa|audacious|amberol/, "music_note"],
        [/easyeffects|pavucontrol|pwvucontrol|volume|sound|audio/, "graphic_eq"],
        [/steam|lutris|retroarch|mgba|heroic|bottles|wine|game/, "sports_esports"],
        [/btop|htop|nvtop|missioncenter|systemmonitor|monitor|hwinfo/, "monitoring"],
        [/nvidia|gpu/, "memory"],
        [/partition|gparted|disk|balena|etcher|ventoy|woeusb/, "hard_drive"],
        [/virt-manager|virt-viewer|virtualbox|boxes|qemu/, "dns"],
        [/qbittorrent|transmission|torrent|download/, "download"],
        [/kdeconnect|phone/, "smartphone"],
        [/blueman|bluetooth/, "bluetooth"],
        [/network|nm-|wifi|wireless|vpn|firewall|advanced network/, "lan"],
        [/kwallet|password|keyring|seahorse|pinentry|stoken/, "key"],
        [/cups|print/, "print"],
        [/fontforge|font/, "font_download"],
        [/emoji|emoticon/, "mood"],
        [/kvantum|nwg-look|theme|klassy|appearance/, "palette"],
        [/nwg-displays|display|randr/, "desktop_windows"],
        [/ibus|keyboard|input/, "keyboard"],
        [/designer|linguist|qdbus|cmake|java|electron/, "build"],
        [/conky|rofi|plank|krunner|search/, "search"],
        [/map|globe|location|gpsd/, "map"],
        [/meld|diff/, "difference"],
        [/settings|preferences|systemsettings|control/, "settings"],
        [/about|\binfo\b|help|\bktip\b/, "info"],
    ]
    readonly property var categories: [
        ["TerminalEmulator", "terminal"], ["WebBrowser", "public"], ["Development", "code"],
        ["Office", "docs"], ["Graphics", "image"], ["AudioVideo", "play_circle"],
        ["Audio", "music_note"], ["Video", "play_circle"], ["Game", "sports_esports"],
        ["Network", "lan"], ["Settings", "settings"], ["System", "memory"],
        ["Utility", "construction"], ["Education", "school"], ["Science", "science"],
    ]

    function glyph(icon, id, name, cats) {
        const hay = [icon, id, name].filter(x => x).join(" ").toLowerCase()
            .replace(/^.*\//, "").replace(/\.(svg|png)$/, "");
        for (const r of rules) if (r[0].test(hay)) return r[1];
        const cs = Array.isArray(cats) ? cats : String(cats ?? "").split(";");
        for (const c of categories) if (cs.includes(c[0])) return c[1];
        return "apps";
    }
    // from a DesktopEntry (Index, launcher)
    function forEntry(e) {
        return e ? glyph(e.icon, e.id, e.name, e.categories) : "apps";
    }
}
