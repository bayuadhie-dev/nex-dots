-- A desktop per kind of app, tidy without thinking about it.
--
--   Desktop 1  Terminal       every kitty (Claude Code sessions) in a grid ("nexgrid")
--   Desktop 2  Browser        browsers, full size
--   Desktop 3  Chat & Music   messengers and Spotify side by side
--
-- These apps open tiled on their desktop; everything else still floats
-- (rules.lua: nex-float-all). SUPER+G ("grid") sends windows that are
-- already open to their desktop and tiles them.

NEX_DESK = {
    -- window classes (lower case) per desktop
    apps = {
        { classes = { "kitty", "com.mitchellh.ghostty", "foot", "alacritty" },                                           ws = 1 },
        { classes = { "google-chrome", "firefox", "chromium", "zen" },                                   ws = 2 },
        { classes = { "whatsapp", "com.ktechpit.whatsie", "org.telegram.desktop", "spotify" }, ws = 3 },
    },
    names = { [1] = "Terminal", [2] = "Browser", [3] = "Chat & Music" },
}

-- ── grid layout ───────────────────────────────────────────────────────────
-- n windows -> as square a grid as fits the screen; the last row's windows
-- widen to fill it. 1 = full, 2 = halves, 3 = 2 on top + 1 wide below,
-- 4 = 2x2, 5-6 = 3x2, ...
local GAP = 10

hl.layout.register("nexgrid", {
    recalculate = function(ctx)
        local n = #ctx.targets
        if n == 0 then return end
        local a = ctx.area
        local cols = math.ceil(math.sqrt(n * (a.w / a.h) / 1.6))
        if cols < 1 then cols = 1 end
        if cols > n then cols = n end
        local rows = math.ceil(n / cols)
        local cellH = (a.h - GAP * (rows - 1)) / rows
        for i, t in ipairs(ctx.targets) do
            local r = math.floor((i - 1) / cols)
            local inRow = (r == rows - 1) and (n - r * cols) or cols
            local c = (i - 1) - r * cols
            local cellW = (a.w - GAP * (inRow - 1)) / inRow
            t:place({
                x = math.floor(a.x + c * (cellW + GAP)),
                y = math.floor(a.y + r * (cellH + GAP)),
                w = math.floor(cellW),
                h = math.floor(cellH),
            })
        end
    end,
})

-- Lua layouts are referred to as "lua:<name>"
hl.workspace_rule({ workspace = "1", layout = "lua:nexgrid", default_name = "Terminal" })
hl.workspace_rule({ workspace = "2", default_name = "Browser" })
hl.workspace_rule({ workspace = "3", default_name = "Chat & Music" })

-- ── where each app opens ──────────────────────────────────────────────────
local function regexFor(classes)
    local parts = {}
    for _, c in ipairs(classes) do parts[#parts + 1] = (c:gsub("%.", "\\.")) end
    return "(?i)^(" .. table.concat(parts, "|") .. ")$"
end

for i, app in ipairs(NEX_DESK.apps) do
    hl.window_rule({
        name      = "nex-desk-" .. i,
        match     = { class = regexFor(app.classes) },
        tile      = true,
        workspace = tostring(app.ws),
    })
end

-- ── SUPER+G: tidy what is already open ────────────────────────────────────
local function deskFor(class)
    local cls = (class or ""):lower()
    for _, app in ipairs(NEX_DESK.apps) do
        for _, c in ipairs(app.classes) do
            if cls == c then return app.ws end
        end
    end
    return nil
end

-- onlyClass (optional): limit to one window class (used for testing)
function NEX_DESK.arrange(onlyClass)
    for _, w in ipairs(hl.get_windows()) do
        local ws = w.class and deskFor(w.class)
        if onlyClass and w.class ~= onlyClass then ws = nil end
        local cur = w.workspace and w.workspace.name or ""
        if ws and not cur:match("^special:") then
            local sel = "address:" .. w.address
            if w.floating then
                hl.dispatch(hl.dsp.window.float({ action = "disable", window = sel }))
            end
            if cur ~= tostring(ws) then
                hl.dispatch(hl.dsp.window.move({ window = sel, workspace = ws, follow = false }))
            end
        end
    end    -- desktops that existed before the rules keep a bare number as name
    for id, name in pairs(NEX_DESK.names) do
        hl.dispatch(hl.dsp.workspace.rename({ workspace = id, name = name }))
    end
end

-- SUPER+G ("grid")
hl.bind("SUPER + G", function() NEX_DESK.arrange() end)

-- ── Send to Claude (widgets/nex/ClaudeSend.qml) ───────────────────────
local function claudeKey(what)
    return function()
        hl.dispatch(hl.dsp.exec_cmd("qs -c nex ipc call claude " .. what))
    end
end
hl.bind("SUPER + SHIFT + A", claudeKey("screenshot"))
hl.bind("SUPER + SHIFT + X", claudeKey("text"))
hl.bind("SUPER + SHIFT + F", claudeKey("files"))
