-- What starts with the session. Your own go in ~/.config/nex-dots/user.lua.
hl.on("hyprland.start", function()
    for _, cmd in ipairs({
        -- Without this Qt waits for the desktop portal, which is still starting at login: up to half a minute of empty screen
        "env QT_NO_XDG_DESKTOP_PORTAL=1 qs -c nex",
        "hypridle",
        "wl-paste --type text --watch cliphist store",
        "wl-paste --type image --watch cliphist store",
        -- the title bars, once the config is through (titlebars/build.sh)
        "sh -c 'sleep 3; exec \"$(dirname \"$(readlink -f \"${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua\")\")/../titlebars/load.sh\"'",
        "/usr/lib/mate-polkit/polkit-mate-authentication-agent-1",
    }) do hl.exec_cmd(cmd) end
end)
hl.env("XCURSOR_SIZE", "24")
