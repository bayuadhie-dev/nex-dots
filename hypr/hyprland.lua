-- nex-dots for Hyprland. What is yours goes in ~/.config/nex-dots, which git never sees:
--   keys.lua   return { terminal = "SUPER + Return", … }   names as in nex/keys.lua
--   user.lua   runs last: your own binds, rules, monitors, autostart

local mine = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/nex-dots/"
NEX = {
    -- a file of yours, or {} when it isn't there. A mistake in it is shown, not fatal.
    load = function(name)
        local f = io.open(mine .. name .. ".lua")
        if not f then return {} end
        f:close()
        local ok, got = pcall(dofile, mine .. name .. ".lua")
        if not ok then hl.notification.create({ text = "nex-dots: " .. tostring(got), timeout = 10000 }) end
        return ok and type(got) == "table" and got or {}
    end,
    call = function(what) return hl.dsp.exec_cmd("qs -c nex ipc call " .. what) end,
}

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

-- Gaps, corners, blur, opacity and input can be changed in the shell's settings; it sends them here
hl.config({
    general = { border_size = 2, gaps_in = 5, gaps_out = 10, col = { active_border = "rgba(e6e6e6ff)", inactive_border = "rgba(2a2a2ad0)" } },
    dwindle = { preserve_split = true },
    decoration = {
        rounding = 10,
        shadow = { range = 18, color = "rgba(00000033)" },
        blur = { size = 4, passes = 2, popups = true },
    },
    input = { follow_mouse = 2 },                    -- windows overlap here: focus goes with a click
    gestures = { workspace_swipe_distance = 600 },
    misc = {
        force_default_wallpaper = 0, disable_hyprland_logo = true, disable_splash_rendering = true, background_color = "rgb(0a0a0a)",
        allow_session_lock_restore = true,           -- the shell may take its lock screen back after a crash
    },
})
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

require("nex.motion")
require("nex.rules")
require("nex.bars")
require("nex.snap")
require("nex.switcher")
require("nex.desktops")
require("nex.keys")
require("nex.start")
NEX.load("user")
