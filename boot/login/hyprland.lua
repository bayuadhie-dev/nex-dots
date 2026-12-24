-- The stage for the login screen: nothing but a dark screen, a keyboard and a pointer
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })
hl.config({
    misc = { disable_hyprland_logo = true, disable_splash_rendering = true, force_default_wallpaper = 0, background_color = "rgb(0a0a0a)" },
    animations = { enabled = false },
    input = { kb_layout = "us", kb_variant = "", numlock_by_default = true },     -- setup.sh fills in yours
})
hl.on("hyprland.start", function() hl.exec_cmd("/usr/share/nex-login/run.sh") end)
