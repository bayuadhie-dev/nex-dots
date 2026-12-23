.pragma library

// The settings as a list. A row is { icon, title, note, kind, group, key, … }:
//   switch                      number: min max step unit
//   choice: options [[value, name], …]      text: hint
//   a page may also have `view`, a component in SettingsContent for what isn't a plain value.
const pages = [
    { key: "wallpaper", icon: "wallpaper", title: "Wallpaper", view: "pictures", rows: [
        { icon: "animation", title: "Change with", kind: "choice", group: "wallpaper", key: "transition", options: [["wipe", "Wipe"], ["fade", "Fade"], ["circle", "Circle"], ["blinds", "Blinds"], ["none", "None"]] },
        { icon: "folder", title: "Folder", note: "Empty: Pictures/Wallpapers", kind: "text", group: "wallpaper", key: "directory", hint: "/path/to/pictures" },
        { icon: "fullscreen", title: "Pause films behind a full screen window", kind: "switch", group: "wallpaper", key: "pauseOnFullscreen" },
        { icon: "battery_saver", title: "Pause films on battery", kind: "switch", group: "wallpaper", key: "pauseOnBattery" },
        { icon: "visibility", title: "Living eye", note: "Drawn over the wallpaper and follows the pointer. Click it for the next stage", kind: "switch", group: "wallpaper", key: "liveEye" }
    ] },
    { key: "notch", icon: "toolbar", title: "Notch", rows: [
        { icon: "toolbar", title: "Show the notch", kind: "switch", group: "notch", key: "enabled" },
        { icon: "schedule", title: "Clock when idle", kind: "switch", group: "notch", key: "showClock" },
        { icon: "rainy", title: "Weather inside", note: "Rain, snow, sun or stars, as it is outside", kind: "switch", group: "notch", key: "weatherSkin" },
        { icon: "lyrics", title: "Lyrics while playing", kind: "switch", group: "notch", key: "showLyrics" },
        { icon: "water_drop", title: "Drop when Claude's quota rises", kind: "switch", group: "notch", key: "quotaDrop" },
        { icon: "mark_chat_unread", title: "Messages in the notch", note: "With a reply field when the app offers one", kind: "switch", group: "notch", key: "notifyDrop" },
        { icon: "apps", title: "Messages from", note: "App names, with commas between them", kind: "text", group: "notch", key: "notifyApps", hint: "whatsapp, telegram" }
    ] },
    { key: "windows", icon: "select_window", title: "Windows", also: ["desktop", "bar"], rows: [
        { icon: "rounded_corner", title: "Round corners", kind: "number", group: "windows", key: "rounding", min: 0, max: 30, step: 1, unit: "px" },
        { icon: "padding", title: "Gap between windows", kind: "number", group: "windows", key: "gapsIn", min: 0, max: 30, step: 1, unit: "px" },
        { icon: "margin", title: "Gap at the edges", kind: "number", group: "windows", key: "gapsOut", min: 0, max: 60, step: 2, unit: "px" },
        { icon: "opacity", title: "Opacity", kind: "number", group: "windows", key: "opacity", min: 40, max: 100, step: 5, unit: "%" },
        { icon: "blur_on", title: "Blur behind them", kind: "switch", group: "windows", key: "blurOn" },
        { icon: "lens_blur", title: "Blur size", kind: "number", group: "blur", key: "size", min: 1, max: 12, step: 1, unit: "" },
        { icon: "motion_photos_off", title: "Less motion", note: "Quick changes instead of animations, in the notch", kind: "switch", group: "theme", key: "reduceMotion" }
    ] },
    { key: "wifi", icon: "wifi", title: "Wi-Fi", also: ["connections"], view: "wifi", rows: [] },
    { key: "bluetooth", icon: "bluetooth", title: "Bluetooth", view: "bluetooth", rows: [] },
    { key: "ethernet", icon: "lan", title: "Cable", view: "cable", rows: [] },
    { key: "sound", icon: "volume_up", title: "Sound", view: "outputs", rows: [
        { icon: "bluetooth_audio", title: "Bluetooth first", note: "Headphones take over as soon as they connect", kind: "switch", group: "sound", key: "bluetoothFirst" },
        { icon: "graphic_eq", title: "Bars that follow the music", kind: "switch", group: "bar", key: "visualizer" }
    ] },
    { key: "displays", icon: "monitor", title: "Displays", also: ["system"], view: "displays", rows: [
        { icon: "battery_saver", title: "Laptop screen at 60 Hz on battery", kind: "switch", group: "power", key: "slowPanelOnBattery" }
    ] },
    { key: "input", icon: "keyboard", title: "Input", rows: [
        { icon: "language", title: "Keyboard layout", note: "Such as us, or us,id for two", kind: "text", group: "input", key: "layout", hint: "us" },
        { icon: "speed", title: "Repeat speed", kind: "number", group: "input", key: "repeatRate", min: 5, max: 80, step: 5, unit: "/s" },
        { icon: "timer", title: "Repeat after", kind: "number", group: "input", key: "repeatDelay", min: 150, max: 1000, step: 50, unit: "ms" },
        { icon: "mouse", title: "Pointer speed", kind: "number", group: "input", key: "sensitivity", min: -1, max: 1, step: 0.1, unit: "" },
        { icon: "trending_flat", title: "No pointer acceleration", kind: "switch", group: "input", key: "flatAccel" },
        { icon: "swap_vert", title: "Natural scrolling", kind: "switch", group: "input", key: "naturalScroll" },
        { icon: "touch_app", title: "Tap to click", kind: "switch", group: "input", key: "tapToClick" },
        { icon: "do_not_touch", title: "Touchpad off while typing", kind: "switch", group: "input", key: "disableWhileTyping" }
    ] },
    { key: "power", icon: "bolt", title: "Power", view: "profile", rows: [
        { icon: "battery_alert", title: "Warn below", kind: "number", group: "power", key: "lowBattery", min: 5, max: 50, step: 5, unit: "%" },
        { icon: "power", title: "Tell when the charger goes in or out", kind: "switch", group: "bar", key: "eventCharger" }
    ] },
    { key: "notifications", icon: "notifications", title: "Notifications", rows: [
        { icon: "do_not_disturb_on", title: "Do not disturb", note: "Keeps them for later; urgent ones still show", kind: "switch", group: "notifications", key: "doNotDisturb" },
        { icon: "timer", title: "Show for", kind: "number", group: "notifications", key: "normalTimeout", min: 1000, max: 20000, step: 500, unit: "s", scale: 0.001 },
        { icon: "priority_high", title: "Show urgent ones for", kind: "number", group: "notifications", key: "urgentTimeout", min: 2000, max: 60000, step: 1000, unit: "s", scale: 0.001 },
        { icon: "volume_up", title: "Show volume changes", kind: "switch", group: "bar", key: "eventVolume" },
        { icon: "brightness_6", title: "Show brightness changes", kind: "switch", group: "bar", key: "eventBrightness" }
    ] },
    { key: "capture", icon: "screenshot_region", title: "Screen capture", also: ["recorder"], rows: [
        { icon: "content_copy", title: "Copy screenshots", kind: "switch", group: "screenshot", key: "copy" },
        { icon: "pause_presentation", title: "Freeze the screen while choosing", kind: "switch", group: "screenshot", key: "freeze" },
        { icon: "notifications", title: "Tell where it was saved", kind: "switch", group: "screenshot", key: "notify" },
        { icon: "volume_up", title: "Record sound", kind: "switch", group: "recorder", key: "sound" },
        { icon: "screenshot_region", title: "Record a part of the screen", kind: "switch", group: "recorder", key: "useRegion" },
        { icon: "60fps", title: "Frames a second", kind: "choice", group: "recorder", key: "framerate", options: [[30, "30"], [60, "60"], [120, "120"]] }
    ] },
    { key: "weather", icon: "partly_cloudy_day", title: "Time and weather", rows: [
        { icon: "schedule", title: "24-hour clock", kind: "switch", group: "clock", key: "use24h" },
        { icon: "my_location", title: "Weather for where I am", note: "Guessed from the internet address (ipapi.co)", kind: "switch", group: "weather", key: "useLocation" },
        { icon: "location_city", title: "City", note: "Used when the switch above is off", kind: "text", group: "weather", key: "city", hint: "Jakarta" }
    ] },
    { key: "apps", icon: "apps", title: "Apps", view: "roles", rows: [] },
    { key: "about", icon: "info", title: "About", view: "about", rows: [] }
];

// Rows of all pages that have every word that was typed
function search(text) {
    const words = text.toLowerCase().split(/\s+/).filter(w => w);
    const out = [];
    for (const p of pages) for (const r of p.rows) {
        const s = [p.title, r.title, r.note || "", r.hint || ""].join(" ").toLowerCase();
        if (words.every(w => s.includes(w))) out.push(r);
    }
    return out;
}
function indexOf(name) { return Math.max(0, pages.findIndex(p => p.key === name || (p.also || []).includes(name))); }
