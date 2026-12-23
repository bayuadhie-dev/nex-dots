-- Snap: Windows-style snapping for the floating desktop.
--
--   * Drag a window against a screen edge: left/right = half, corners = quarter,
--     top = fill. A preview shows where it will land; letting go snaps it.
--   * Drag a snapped window away and it gets its old size back.
--   * SUPER + arrows behave like Windows (Win + arrows).
--   * Quickshell draws everything you see (preview, Snap Layouts, Snap Assist);
--     this file does the detection and the moving. The two talk through a small
--     state file in $XDG_RUNTIME_DIR, and Quickshell calls back through
--     `hyprctl eval 'NEX_SNAP.…'`.

local M = {}
NEX_SNAP = M

local STATE   = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nex-snap.json"

local TASKBAR = 94   -- space the taskbar keeps at the bottom (Ink.reserve)
local GAP     = 10   -- gap to the screen edges
local INNER   = 8    -- gap between snapped windows
local EDGE    = 3    -- how close to an edge the cursor has to get
local CORNER  = 140  -- how far along an edge counts as a corner
local BAR     = 36   -- hyprbars title bar height

-- Same apps nex-bars.lua leaves without a title bar
local NOBAR = {
    "^chromium$", "^brave%-browser$", "^firefox$", "^zen$", "^org%.gnome%.", "^code$", "^Code$",
    "^codium$", "^VSCodium$", "^discord$", "^vesktop$", "^equibop$", "^legcord$", "^spotify$",
    "^obsidian$", "^dev%.zed%.Zed$", "^com%.mitchellh%.ghostty$", "^Windsurf$", "^kiro$", "^Kiro$",
    "^thorium%-browser$", "^microsoft%-edge$", "^vivaldi%-stable$", "^opera$",
}

M.zones = {
    left  = { 0, 0, 0.5, 1 },     right = { 0.5, 0, 1, 1 },   max = { 0, 0, 1, 1 },
    tl    = { 0, 0, 0.5, 0.5 },   tr    = { 0.5, 0, 1, 0.5 },
    bl    = { 0, 0.5, 0.5, 1 },   br    = { 0.5, 0.5, 1, 1 },
}
-- What Snap Assist offers to fill after a snap
M.rest = {
    left = { "right" }, right = { "left" },
    tl = { "tr", "bl", "br" }, tr = { "tl", "bl", "br" },
    bl = { "tl", "tr", "br" }, br = { "tl", "tr", "bl" },
}

M.snapped = {}   -- address -> { w, h, x, y (before snapping), zone }

-- ── helpers ──────────────────────────────────────────────────────────────

local function encode(v)
    local t = type(v)
    if t == "number" then return tostring(math.floor(v * 1000 + 0.5) / 1000) end
    if t == "boolean" then return v and "true" or "false" end
    if t == "string" then return '"' .. v:gsub('\\', '\\\\'):gsub('"', '\\"') .. '"' end
    if t ~= "table" then return "null" end
    if #v > 0 then
        local out = {}
        for _, x in ipairs(v) do out[#out + 1] = encode(x) end
        return "[" .. table.concat(out, ",") .. "]"
    end
    local out = {}
    for k, x in pairs(v) do out[#out + 1] = '"' .. tostring(k) .. '":' .. encode(x) end
    return "{" .. table.concat(out, ",") .. "}"
end

M.seq = 0
local function writeState(t)
    M.seq = M.seq + 1
    t.seq = M.seq
    local f = io.open(STATE, "w")
    if f then f:write(encode(t)); f:close() end
end

local function hasBar(w)
    if not (hl.plugin and hl.plugin.hyprbars) then return false end
    local c = w.class or ""
    if c == "" then return false end
    for _, p in ipairs(NOBAR) do
        if c:match(p) then return false end
    end
    return true
end

local function monitorDims(m)
    local s = m.scale or 1
    return m.width / s, m.height / s
end

local function monitorAt(x, y)
    local ms = hl.get_monitors()
    for _, m in ipairs(ms) do
        local mw, mh = monitorDims(m)
        if x >= m.x and x < m.x + mw and y >= m.y and y < m.y + mh then return m, mw, mh end
    end
    local m = ms[1]
    return m, monitorDims(m)
end

local function monitorNamed(name)
    for _, m in ipairs(hl.get_monitors()) do
        if m.name == name then return m, monitorDims(m) end
    end
    return monitorAt(0, 0)
end

-- Usable area: the monitor minus what the shell reserves (notch on top, taskbar
-- below; both already include their own margins), minus the gaps
local function area(m, mw, mh)
    local top, bottom = 0, TASKBAR
    local ok, r = pcall(function() return m.reserved end)
    if ok and r then
        top = tonumber(r.top) or 0
        bottom = tonumber(r.bottom) or TASKBAR
    end
    local y = m.y + (top > 0 and top + 4 or GAP)
    return { x = m.x + GAP, y = y, w = mw - GAP * 2, h = m.y + mh - bottom - y }
end

local function rectFor(frac, A)
    local x0 = A.x + frac[1] * A.w + (frac[1] > 0 and INNER / 2 or 0)
    local x1 = A.x + frac[3] * A.w - (frac[3] < 1 and INNER / 2 or 0)
    local y0 = A.y + frac[2] * A.h + (frac[2] > 0 and INNER / 2 or 0)
    local y1 = A.y + frac[4] * A.h - (frac[4] < 1 and INNER / 2 or 0)
    return { x = math.floor(x0), y = math.floor(y0), w = math.floor(x1 - x0), h = math.floor(y1 - y0) }
end

local function windowByAddress(addr)
    for _, w in ipairs(hl.get_windows()) do
        if w.address == addr then return w end
    end
    return nil
end

local function sel(w) return "address:" .. w.address end

-- ── snapping ─────────────────────────────────────────────────────────────

-- Put window w into the fractional rectangle frac of monitor m
function M.place(w, frac, zone, m, mw, mh)
    local s = M.snapped[w.address]
    if not s then
        s = { w = w.size.x, h = w.size.y, x = w.at.x, y = w.at.y }
        M.snapped[w.address] = s
    end
    s.zone = zone
    local r   = rectFor(frac, area(m, mw, mh))
    local off = hasBar(w) and BAR or 0
    if not w.floating then hl.dispatch(hl.dsp.window.float({ action = "enable", window = sel(w) })) end
    hl.dispatch(hl.dsp.window.resize({ x = r.w, y = r.h - off, window = sel(w) }))
    hl.dispatch(hl.dsp.window.move({ x = r.x, y = r.y + off, window = sel(w) }))
end

-- Give a snapped window its old size back. With a cursor, keep the window under it
-- at the same relative spot (dragging away from a snap, like Windows).
function M.restore(w, cursor)
    local s = M.snapped[w.address]
    if not s then return end
    M.snapped[w.address] = nil
    hl.dispatch(hl.dsp.window.resize({ x = s.w, y = s.h, window = sel(w) }))
    if cursor then
        local ratio = (cursor.x - w.at.x) / math.max(1, w.size.x)
        hl.dispatch(hl.dsp.window.move({ x = math.floor(cursor.x - ratio * s.w), y = w.at.y, window = sel(w) }))
    else
        hl.dispatch(hl.dsp.window.move({ x = s.x, y = s.y, window = sel(w) }))
    end
end

-- After a snap: tell Quickshell which zones are still free, for Snap Assist
function M.assist(w, zone, m, mw, mh, zonesOverride)
    local rest = zonesOverride or M.rest[zone]
    if not rest or #rest == 0 then
        writeState({ phase = "idle" })
        return
    end
    local A, zones = area(m, mw, mh), {}
    for _, z in ipairs(rest) do
        local frac = type(z) == "table" and z or M.zones[z]
        local r = rectFor(frac, A)
        zones[#zones + 1] = {
            name = type(z) == "table" and table.concat(z, ",") or z,
            x = r.x - m.x, y = r.y - m.y, w = r.w, h = r.h,
            f0 = frac[1], f1 = frac[2], f2 = frac[3], f3 = frac[4],
        }
    end
    writeState({
        phase = "assist", monitor = m.name, snapped = w.address,
        workspace = (w.workspace and w.workspace.name) or "", zones = zones,
    })
end

-- Called by Quickshell (Snap Layouts / Snap Assist):
--   NEX_SNAP.snapTo("0x…", x0, y0, x1, y1, "monitor", assistNext)
function M.snapTo(addr, x0, y0, x1, y1, monitorName, rest)
    local w = windowByAddress(addr)
    if not w then return end
    local m, mw, mh
    if monitorName and monitorName ~= "" then m, mw, mh = monitorNamed(monitorName)
    else m, mw, mh = monitorNamed(w.monitor and w.monitor.name or "") end
    hl.dispatch(hl.dsp.focus({ window = sel(w) }))
    M.place(w, { x0, y0, x1, y1 }, x0 .. "," .. y0 .. "," .. x1 .. "," .. y1, m, mw, mh)
    if rest then M.assist(w, nil, m, mw, mh, rest) end
end

-- ── dragging ─────────────────────────────────────────────────────────────

local drag, timer = nil, nil

local function edgeZone(c)
    local m, mw, mh = monitorAt(c.x, c.y)
    local lx, ly = c.x - m.x, c.y - m.y
    local bottom = mh - TASKBAR
    local zone
    if lx <= EDGE then
        zone = (ly < CORNER and "tl") or (ly > bottom - CORNER and "bl") or "left"
    elseif lx >= mw - 1 - EDGE then
        zone = (ly < CORNER and "tr") or (ly > bottom - CORNER and "br") or "right"
    elseif ly <= EDGE then
        zone = (lx < CORNER and "tl") or (lx > mw - CORNER and "tr") or "max"
    end
    return zone, m, mw, mh
end

local function tick()
    if not drag then return end
    local w = hl.get_active_window()
    if not w or not w.floating or w.fullscreen ~= 0 then return end
    if drag.addr ~= w.address then
        drag.addr, drag.ax, drag.ay, drag.moving = w.address, w.at.x, w.at.y, false
        return
    end
    local c = hl.get_cursor_pos()
    if not drag.moving then
        if math.abs(w.at.x - drag.ax) + math.abs(w.at.y - drag.ay) <= 2 then return end
        drag.moving = true
        if M.snapped[w.address] then M.restore(w, c) end
    end
    local zone, m, mw, mh = edgeZone(c)
    if zone ~= drag.zone then
        drag.zone = zone
        if zone then
            local r = rectFor(M.zones[zone], area(m, mw, mh))
            writeState({
                phase = "preview", zone = zone, monitor = m.name,
                x = r.x - m.x, y = r.y - m.y, w = r.w, h = r.h,
                cx = c.x - m.x, cy = c.y - m.y,
            })
        else
            writeState({ phase = "idle" })
        end
    end
end

function M.press()
    drag = { addr = nil }
    if timer then timer:set_enabled(true)
    else timer = hl.timer(tick, { timeout = 16, type = "repeat" }) end
end

function M.release()
    if timer then timer:set_enabled(false) end
    local d = drag
    drag = nil
    if not d or not d.moving then return end
    if d.zone then
        local w = windowByAddress(d.addr)
        if w then
            local _, m, mw, mh = edgeZone(hl.get_cursor_pos())
            M.place(w, M.zones[d.zone], d.zone, m, mw, mh)
            M.assist(w, d.zone, m, mw, mh)
            return
        end
    end
    writeState({ phase = "idle" })
end

-- ── keyboard: SUPER + arrows, the Windows way ───────────────────────────

local KEYMAP = {
    left  = { none = "left", left = "left", right = "restore", max = "left",
              tl = "tl", bl = "bl", tr = "tl", br = "bl" },
    right = { none = "right", right = "right", left = "restore", max = "right",
              tr = "tr", br = "br", tl = "tr", bl = "br" },
    up    = { none = "max", max = "max", left = "tl", right = "tr",
              bl = "left", br = "right", tl = "tl", tr = "tr" },
    down  = { none = "minimize", max = "restore", left = "bl", right = "br",
              tl = "left", tr = "right", bl = "minimize", br = "minimize" },
}

function M.key(dir)
    local w = hl.get_active_window()
    if not w or w.fullscreen ~= 0 then return end
    local s = M.snapped[w.address]
    local cur = "none"
    if s and s.zone and M.zones[s.zone] then cur = s.zone end
    local nextZone = KEYMAP[dir][cur]
    if not nextZone then return end
    if nextZone == "restore" then
        M.restore(w)
        writeState({ phase = "idle" })
    elseif nextZone == "minimize" then
        hl.dispatch(hl.dsp.window.move({ window = sel(w), workspace = "special:minimized", follow = false }))
    else
        local m, mw, mh = monitorNamed(w.monitor and w.monitor.name or "")
        M.place(w, M.zones[nextZone], nextZone, m, mw, mh)
        if nextZone ~= cur and (nextZone == "left" or nextZone == "right") then
            M.assist(w, nextZone, m, mw, mh)
        else
            writeState({ phase = "idle" })
        end
    end
end

-- ── new windows must be seen ─────────────────────────────────────────────
-- Terminals and Chrome open tiled, and tiles always lie below floating windows, which is
-- what snapped ones are. A new window that would end up mostly behind them takes the free
-- half or quarter of the screen instead. With none free, the snapped windows move up to
-- make room (up to six), and take the room back when it closes. Beyond that it opens on top.

local OPEN_W, OPEN_H = 1100, 680

local function overlaps(r, b)
    return r.x < b.x + b.w and b.x < r.x + r.w and r.y < b.y + b.h and b.y < r.y + r.h
end

-- share of r (0..1) hidden behind the boxes, sampled on a 12 x 12 grid
local function covered(r, boxes)
    local hit = 0
    for i = 0, 143 do
        local px = r.x + ((i % 12) + 0.5) / 12 * r.w
        local py = r.y + (math.floor(i / 12) + 0.5) / 12 * r.h
        for _, b in ipairs(boxes) do
            if px >= b.x and px < b.x + b.w and py >= b.y and py < b.y + b.h then hit = hit + 1; break end
        end
    end
    return hit / 144
end

-- where n windows go; in this order, so that going from n to n + 1 moves as few as possible
local T = 1 / 3
local SLOTS = {
    [2] = { { 0, 0, 0.5, 1 }, { 0.5, 0, 1, 1 } },
    [3] = { { 0, 0, 0.5, 1 }, { 0.5, 0, 1, 0.5 }, { 0.5, 0.5, 1, 1 } },
    [4] = { { 0, 0, 0.5, 0.5 }, { 0.5, 0, 1, 0.5 }, { 0.5, 0.5, 1, 1 }, { 0, 0.5, 0.5, 1 } },
    [5] = { { 0, 0, T, 0.5 }, { 2 * T, 0, 1, 0.5 }, { 0.5, 0.5, 1, 1 }, { 0, 0.5, 0.5, 1 }, { T, 0, 2 * T, 0.5 } },
    [6] = { { 0, 0, T, 0.5 }, { 2 * T, 0, 1, 0.5 }, { 2 * T, 0.5, 1, 1 }, { 0, 0.5, T, 1 }, { T, 0, 2 * T, 0.5 }, { T, 0.5, 2 * T, 1 } },
}
local EDGES = { 0, 0.25, T, 0.5, 2 * T, 0.75, 1 }

-- The part of the screen a window fills, if it sits like a snapped one. Read from where it
-- is, not from M.snapped: that list is empty again after every config reload.
local function fracOf(w, A)
    local bar = hasBar(w) and BAR or 0
    local raw = {
        { w.at.x - A.x, A.w, 1 }, { w.at.y - bar - A.y, A.h, 1 },
        { w.at.x + w.size.x - A.x, A.w, -1 }, { w.at.y + w.size.y - A.y, A.h, -1 },
    }
    local out = {}
    for i, v in ipairs(raw) do
        for _, e in ipairs(EDGES) do
            local inner = (e > 0 and e < 1) and v[3] * INNER / 2 or 0
            if math.abs(v[1] - inner - e * v[2]) <= 10 then out[i] = e end
        end
        if not out[i] then return nil end
    end
    if out[3] <= out[1] or out[4] <= out[2] then return nil end
    return out
end

local function same(a, b)
    for i = 1, 4 do if math.abs(a[i] - b[i]) > 0.01 then return false end end
    return true
end

local function put(w, f, m, mw, mh)
    local name = table.concat(f, ",")
    for z, zf in pairs(M.zones) do if same(zf, f) then name = z end end
    if not M.snapped[w.address] then
        local A = area(m, mw, mh)
        local ow, oh = math.min(OPEN_W, A.w), math.min(OPEN_H, A.h - BAR)
        M.snapped[w.address] = {      -- the size it gets when dragged away
            w = ow, h = oh, x = math.floor(A.x + (A.w - ow) / 2), y = math.floor(A.y + BAR + (A.h - BAR - oh) / 2),
        }
    end
    M.place(w, f, name, m, mw, mh)
end

-- Spread the windows ({ w, frac }) over the slots for n, each to the nearest one.
-- Returns address -> frac, and the slot left over (if n is one more than the windows)
local function spread(list, n, m, mw, mh)
    local slots, pairsBy, given, taken = SLOTS[n], {}, {}, {}
    for i, e in ipairs(list) do
        for k, s in ipairs(slots) do
            local dx = (e.frac[1] + e.frac[3] - s[1] - s[3]) / 2
            local dy = (e.frac[2] + e.frac[4] - s[2] - s[4]) / 2
            pairsBy[#pairsBy + 1] = { d = math.floor((dx * dx + dy * dy) * 1000), i = i, k = k }
        end
    end
    table.sort(pairsBy, function(a, b)
        if a.d ~= b.d then return a.d < b.d end
        if a.k ~= b.k then return a.k < b.k end
        return a.i < b.i
    end)
    for _, p in ipairs(pairsBy) do
        local e = list[p.i]
        if not given[e.w.address] and not taken[p.k] then
            given[e.w.address], taken[p.k] = slots[p.k], true
            if not same(e.frac, slots[p.k]) then put(e.w, slots[p.k], m, mw, mh) end
        end
    end
    for k, s in ipairs(slots) do if not taken[k] then return given, s end end
    return given, nil
end

M.groups = {}   -- workspace id -> { now = { address -> frac }, was = { address -> frac }, monitor }

-- One of a group closed: the others take its room, or go back to how they were
function M.regroup(addr)
    for id, g in pairs(M.groups) do
        if g.now[addr] then
            g.now[addr] = nil
            local m, mw, mh = monitorNamed(g.monitor)
            local A, list, original = area(m, mw, mh), {}, true
            for _, w in ipairs(hl.get_windows()) do
                local f = g.now[w.address]
                if f and w.address ~= addr and w.workspace and w.workspace.id == id then
                    local cur = w.floating and w.fullscreen == 0 and fracOf(w, A)
                    -- moved by hand since: the arrangement is the user's now
                    if not cur or not same(cur, f) then M.groups[id] = nil; return end
                    list[#list + 1] = { w = w, frac = cur }
                    if not g.was[w.address] then original = false end
                end
            end
            local count = 0
            for _ in pairs(g.was) do count = count + 1 end
            if original and #list == count then
                for _, e in ipairs(list) do put(e.w, g.was[e.w.address], m, mw, mh) end
                M.groups[id] = nil
            elseif #list >= 2 then
                g.now = spread(list, #list, m, mw, mh)
            else
                M.groups[id] = nil
            end
            return
        end
    end
end

function M.surface(addr)
    local w = windowByAddress(addr)
    if not w or w.floating or w.fullscreen ~= 0 or not w.workspace or not w.monitor then return end
    local boxes = {}
    for _, o in ipairs(hl.get_windows()) do
        if o.address ~= addr and o.floating and o.workspace and o.workspace.id == w.workspace.id then
            local bar = hasBar(o) and BAR or 0
            boxes[#boxes + 1] = { x = o.at.x, y = o.at.y - bar, w = o.size.x, h = o.size.y + bar, win = o }
        end
    end
    if covered({ x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }, boxes) < 0.5 then return end

    local m, mw, mh = monitorNamed(w.monitor.name)
    local A = area(m, mw, mh)
    local ow, oh = math.min(OPEN_W, A.w), math.min(OPEN_H, A.h - BAR)
    local x = math.floor(A.x + (A.w - ow) / 2)
    local y = math.floor(A.y + BAR + (A.h - BAR - oh) / 2)

    for _, z in ipairs({ "right", "left", "tr", "br", "tl", "bl" }) do
        local r, free = rectFor(M.zones[z], A), true
        for _, b in ipairs(boxes) do
            if overlaps(r, b) then free = false; break end
        end
        if free then
            put(w, M.zones[z], m, mw, mh)
            local g = M.groups[w.workspace.id]
            if g then g.now[addr] = M.zones[z] end
            return
        end
    end

    -- no room: the snapped windows make some
    local list = {}
    for _, b in ipairs(boxes) do
        local f = b.win.fullscreen == 0 and fracOf(b.win, A)
        if f then list[#list + 1] = { w = b.win, frac = f } end
    end
    if #list > 0 and SLOTS[#list + 1] then
        local id = w.workspace.id
        local g = M.groups[id]
        for _, e in ipairs(list) do
            if g and not (g.now[e.w.address] and same(g.now[e.w.address], e.frac)) then g = nil end
        end
        if not g then
            g = { was = {}, monitor = m.name }
            for _, e in ipairs(list) do g.was[e.w.address] = e.frac end
        end
        local given, slot = spread(list, #list + 1, m, mw, mh)
        put(w, slot, m, mw, mh)
        given[addr] = slot
        g.now = given
        M.groups[id] = g
        return
    end

    -- each next one a step lower right, so none hides another completely
    local step, moved = 34, true
    while moved and x + ow + step <= A.x + A.w and y + oh + step <= A.y + A.h do
        moved = false
        for _, o in ipairs(hl.get_windows()) do
            if o.address ~= addr and o.floating and math.abs(o.at.x - x) < 12 and math.abs(o.at.y - y) < 12 then
                x, y, moved = x + step, y + step, true
                break
            end
        end
    end
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = sel(w) }))
    hl.dispatch(hl.dsp.window.resize({ x = ow, y = oh, window = sel(w) }))
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = sel(w) }))
end

hl.on("window.open", function(w)
    local ok, a = pcall(function() return w.address end)
    -- a moment later: by then the layout has given it its place
    if ok and a then hl.timer(function() M.surface(a) end, { timeout = 40, type = "oneshot" }) end
end)

-- Forget windows that are gone
hl.on("window.close", function(w)
    local ok, a = pcall(function() return w.address end)
    if not ok or not a then return end
    M.snapped[a] = nil
    hl.timer(function() M.regroup(a) end, { timeout = 40, type = "oneshot" })
end)

-- ── binds ────────────────────────────────────────────────────────────────

hl.bind("mouse:272", function() M.press() end,   { non_consuming = true, ignore_mods = true })
hl.bind("mouse:272", function() M.release() end, { non_consuming = true, ignore_mods = true, release = true })

local mod = "SUPER"
hl.bind(mod .. " + left",  function() M.key("left") end)
hl.bind(mod .. " + right", function() M.key("right") end)
hl.bind(mod .. " + up",    function() M.key("up") end)
hl.bind(mod .. " + down",  function() M.key("down") end)
hl.bind(mod .. " + Z",     hl.dsp.exec_cmd("qs -c nex ipc call snap layouts"))

writeState({ phase = "idle" })
