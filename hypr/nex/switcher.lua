-- Alt+Tab window switcher (widgets/nex/Switcher.qml) and the
-- Task View (widgets/nex/TaskView.qml, on SUPER+Tab via kbOverview).
-- The Alt release commits the choice; it only calls the shell while switching,
-- so ordinary Alt presses cost nothing.

local QS = "qs -c nex ipc call switcher "
local switching = false

local function run(cmd)
    hl.dispatch(hl.dsp.exec_cmd(cmd))
end

hl.bind("ALT + Tab", function()
    switching = true
    run(QS .. "next")
end)

hl.bind("ALT + SHIFT + Tab", function()
    switching = true
    run(QS .. "prev")
end)

local function commit()
    if not switching then return end
    switching = false
    run(QS .. "commit")
end

-- By the time Alt is released the ALT modifier is already gone, so the
-- release is bound with no modifier (and with SHIFT, for Alt+Shift+Tab).
-- non_consuming: Alt still reaches apps as usual.
hl.bind("ALT_L", commit, { release = true, non_consuming = true })
hl.bind("SHIFT + ALT_L", commit, { release = true, non_consuming = true })
hl.bind("ALT + ALT_L", commit, { release = true, non_consuming = true })
