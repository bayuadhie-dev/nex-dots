-- ── windows ──
-- A desk, not a grid: windows open floating in the middle. nex/desktops.lua tiles the apps that have a desktop of their own.
hl.window_rule({ name = "nex-float", match = { class = ".*" }, float = true, center = true })
local terminals = "^(kitty|com\\.mitchellh\\.ghostty|Alacritty|foot)$"
-- terminals remember being maximised and ask for it again; here they start at a size that suits a desk
hl.window_rule({ name = "nex-terminal", match = { class = terminals }, size = "1100 680", suppress_event = "maximize" })
-- windows with a piece pinned by Cutout keep drawing while they are out of sight
hl.window_rule({ name = "nex-cutout", match = { tag = "cutout" }, render_unfocused = true })
-- the invisible helper windows XWayland makes while something is dragged
hl.window_rule({ name = "nex-xdrag", match = { class = "^$", title = "^$", xwayland = true, float = true }, no_focus = true })

-- ── the shell's own surfaces ──
-- They animate themselves; a second animation on top leaves them hanging half-way
hl.layer_rule({ name = "nex-still", match = { namespace = "^(quickshell:(nex-.*|freeze|backdrop)|selection)$" }, no_anim = true })
-- Frost only behind small ones: a blurred layer is blurred over its whole box again in every frame
hl.layer_rule({ name = "nex-frost", match = { namespace = "^quickshell:nex-(bar|popup|toast|index|osd|snap)$" }, blur = true, ignore_alpha = 0.35 })

-- ── an app's own minimise button ──
-- Hyprland has no minimised windows. The app stops drawing all the same and seems frozen, so
-- do what it asked for: away to a hidden desktop, from where the taskbar brings it back.
hl.on("window.minimize", function(w, state)
    if state == false or state == 0 then return end
    local ok, a = pcall(function() return tostring(w.address) end)
    if ok then hl.dispatch(hl.dsp.window.move({ window = "address:" .. (a:sub(1, 2) == "0x" and a or "0x" .. a), workspace = "special:minimized", follow = false })) end
end)
