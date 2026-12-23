-- Every shortcut. The names on the left are what keys.lua in ~/.config/nex-dots can change:
-- a key, a list of keys, or false for none.

local apps = NEX.load("apps")                        -- Settings > Apps writes this
local run, call, win = hl.dsp.exec_cmd, NEX.call, hl.dsp.window

local keys = {
    -- apps
    { "terminal",   "SUPER + Return",         run(apps.terminal or "kitty") },
    { "browser",    "SUPER + W",              run(apps.browser or "firefox") },
    { "files",      "SUPER + E",              run(apps.files or "nautilus") },
    { "editor",     "SUPER + C",              run(apps.editor or "code") },
    { "index",      "SUPER + SUPER_L",        call("launcher toggle"), { release = true } },

    -- only here
    { "nexus",       "SUPER + Space",         call("nexus toggle") },
    { "rewind",      "SUPER + T",             call("rewind toggle") },
    { "xray",        "SUPER + I",             call("xray toggle") },
    { "cutout",      "SUPER + O",             call("cutout pick") },
    { "faders",      "SUPER + U",             call("faders toggle") },
    { "beam",        "SUPER + B",             call("beam toggle") },
    { "versus",      "SUPER + D",             call("versus toggle") },
    { "strata",      "SUPER + A",             call("strata toggle") },
    { "singularity", "SUPER + H",             call("singularity toggle") },
    { "melt",        "SUPER + K",             call("melt toggle") },
    { "atrium",      "SUPER + Y",             call("atrium toggle") },
    { "metropolis",  "SUPER + SHIFT + M",     call("metropolis toggle") },
    { "cosmos",      "SUPER + SHIFT + D",     call("cosmos toggle") },

    -- the shell
    { "overview",   "SUPER + Tab",            call("overview toggle") },
    { "missed",     "SUPER + N",              call("missed toggle") },
    { "media",      "SUPER + SHIFT + N",      call("media toggle") },
    { "clipboard",  "SUPER + SHIFT + V",      call("clipboard toggle") },
    { "shortcuts",  "SUPER + slash",          call("cheatsheet toggle") },
    { "session",    "SUPER + M",              call("session toggle") },
    { "lock",       "SUPER + L",              run("loginctl lock-session") },
    { "shotArea",   "SUPER + SHIFT + S",      call("screenshot region") },
    { "shotScreen", "Print",                  call("screenshot screen") },
    { "film",       "SUPER + SHIFT + R",      call("recorder toggle") },
    { "filmArea",   "SUPER + SHIFT + ALT + R", call("recorder region") },

    -- windows
    { "close",      "SUPER + Q",              win.close() },
    { "float",      "SUPER + V",              win.float({ action = "toggle" }) },
    { "fullscreen", "SUPER + F",              win.fullscreen({ mode = "fullscreen" }) },
    { "split",      "SUPER + J",              hl.dsp.layout("togglesplit") },
    { "aside",      "SUPER + S",              hl.dsp.workspace.toggle_special("aside") },
    { "putAside",   "SUPER + ALT + S",        win.move({ workspace = "special:aside" }) },
    { "drag",       "SUPER + mouse:272",      win.drag(),   { mouse = true } },
    { "resize",     "SUPER + mouse:273",      win.resize(), { mouse = true } },
}
-- SUPER + arrows snap (nex/snap.lua); with ALT they move the focus, with CTRL they change desktop
for _, side in ipairs({ "left", "right", "up", "down" }) do
    keys[#keys + 1] = { "focus_" .. side, "SUPER + ALT + " .. side, hl.dsp.focus({ direction = side }) }
end
for _, s in ipairs({ { "previous", "-1", "left", "mouse_up" }, { "next", "+1", "right", "mouse_down" } }) do
    keys[#keys + 1] = { s[1], { "SUPER + CTRL + " .. s[3], "SUPER + " .. s[4] }, hl.dsp.focus({ workspace = s[2] }) }
end
for n = 1, 10 do
    keys[#keys + 1] = { "desktop" .. n, "SUPER + " .. n % 10, hl.dsp.focus({ workspace = n }) }
    keys[#keys + 1] = { "toDesktop" .. n, "SUPER + ALT + " .. n % 10, win.move({ workspace = n }) }
end
-- the keys on the keyboard itself, on the lock screen too
local held, once = { locked = true, repeating = true }, { locked = true }
for key, cmd in pairs({
    XF86AudioRaiseVolume = "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", XF86AudioLowerVolume = "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-",
    XF86MonBrightnessUp = "brightnessctl -e4 set 5%+", XF86MonBrightnessDown = "brightnessctl -e4 -n2 set 5%-",
}) do keys[#keys + 1] = { key, key, run(cmd), held } end
for key, cmd in pairs({
    XF86AudioMute = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", XF86AudioMicMute = "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle",
    XF86AudioPlay = "playerctl play-pause", XF86AudioPause = "playerctl play-pause", XF86AudioNext = "playerctl next", XF86AudioPrev = "playerctl previous",
}) do keys[#keys + 1] = { key, key, run(cmd), once } end

local mine = NEX.load("keys")
for _, k in ipairs(keys) do
    local on = mine[k[1]]
    if on == nil then on = k[2] end
    for _, key in ipairs(type(on) == "table" and on or { on or nil }) do hl.bind(key, k[3], k[4]) end
end
