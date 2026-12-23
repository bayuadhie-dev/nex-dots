-- A light title bar with – □ × on every window (hyprbars plugin).
-- The plugin is built for one exact Hyprland version; after a Hyprland update
-- it has to be rebuilt (titlebars/build.sh).
-- If the file is missing or the load fails, the rest of the config is unaffected.

-- The plugin is loaded from outside the config (titlebars/load.sh at
-- startup, through `hyprctl plugin load`). Loading it from inside the config while
-- it is being parsed stalled Hyprland, so this file only styles the bars when the
-- plugin is already there, and does nothing otherwise.
if not (hl.plugin and hl.plugin.hyprbars) then return end

-- Light or dark title bars, following the Control Center's Dark mode tile
-- (stored by the shell in ~/.config/nex-dots/look.json)
local DARK = false
do
    local f = io.open(os.getenv("HOME") .. "/.config/nex-dots/look.json", "r")
    if f then
        local t = f:read("*a") or ""
        f:close()
        DARK = t:match('"windowsDark"%s*:%s*true') ~= nil
    end
end
-- dot-pixel style: neutral monochrome (no blue-slate tint)
local BARCOL  = DARK and "rgba(0e0e0ef2)" or "rgba(f4f4f2f2)"
local TEXTCOL = DARK and "rgb(ededed)"    or "rgb(141414)"
local PILL    = DARK and "rgb(2a2a2a)"    or "rgb(ffffff)"
local GLYPH   = DARK and "rgb(f2f2f2)"    or "rgb(141414)"
local HOVER   = DARK and "rgba(3a3a3aff)" or "rgba(dcdcdcff)"
local IDLE    = DARK and "rgba(222222ff)" or "rgba(e8e8e6ff)"

hl.config({
    plugin = {
        hyprbars = {
            bar_height                 = 36,
            bar_color                  = BARCOL,
            ["col.text"]               = TEXTCOL,
            bar_text_font              = "Space Grotesk",
            bar_text_size              = 11,
            bar_text_weight            = "semibold",
            bar_text_align             = "center",
            bar_blur                   = true,
            bar_part_of_window         = true,
            bar_precedence_over_border = true,
            bar_padding                = 12,
            bar_button_padding         = 8,
            bar_buttons_alignment      = "right",
            inactive_button_color      = IDLE,
            -- needs the patched hyprbars: one white pill behind – □ ×, grey circle under the hovered one
            buttons_pill               = true,
            button_hover_color         = HOVER,
            -- Resting on □ opens Snap Layouts (nex-snap.lua + SnapOverlay.qml)
            on_button_hover            = "qs -c nex ipc call snap hover",
            hover_button_index         = 1,
            -- The bar swallows its own press/release, so it reports title-bar drags itself
            -- (nex-snap.lua: edge snapping and its preview)
            on_drag_start              = [[hyprctl eval 'NEX_SNAP.press()']],
            on_drag_end                = [[hyprctl eval 'NEX_SNAP.release()']],
            on_double_click            = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
        },
    },
})

-- Buttons are added right to left: close, maximise, minimise
hl.plugin.hyprbars.add_button({
    bg_color = PILL,
    fg_color = GLYPH,
    size     = 24,
    icon     = "✕",
    action   = [[hyprctl dispatch 'hl.dsp.window.close()']],
})
hl.plugin.hyprbars.add_button({
    bg_color = PILL,
    fg_color = GLYPH,
    size     = 24,
    icon     = "▢",
    action   = [[hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" })']],
})
-- Hyprland has no minimise: the window goes to a hidden workspace, and clicking
-- its app in the taskbar brings it back
hl.plugin.hyprbars.add_button({
    bg_color = PILL,
    fg_color = GLYPH,
    size     = 24,
    icon     = "—",
    action   = [[hyprctl dispatch 'hl.dsp.window.move({ workspace = "special:minimized", follow = false })']],
})

-- Apps that already draw their own title bar and buttons: no second bar on top.
-- (Google Chrome is not here: it uses "Use system title bar and borders", so it gets this bar.)
hl.window_rule({
    name  = "nex-csd-no-bar",
    match = { class = "^(chromium|brave-browser|firefox|zen|org\\.gnome\\..*|code|Code|codium|VSCodium|discord|vesktop|equibop|legcord|spotify|obsidian|dev\\.zed\\.Zed|com\\.mitchellh\\.ghostty|Windsurf|kiro|Kiro|thorium-browser|microsoft-edge|vivaldi-stable|opera)$" },

    ["hyprbars:no_bar"] = true,
})
-- Floating popups/dialogs without a class: no bar either
hl.window_rule({
    name  = "nex-noclass-no-bar",
    match = { class = "^$" },

    ["hyprbars:no_bar"] = true,
})
