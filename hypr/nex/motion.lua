-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/
-- Motion: things arrive with a long, soft deceleration (or a gentle spring
-- when they "pop" into being) and leave quickly with an ease-in, so the screen is
-- never waiting on something that is already going away. Speeds are in 100 ms.

hl.config({ animations = { enabled = true } })

-- Curves
-- used by the shell too
hl.curve("spring",      { type = "bezier", points = { {0.34, 1.22}, {0.64, 1}  } }) -- pop in, a touch of overshoot
hl.curve("settle",        { type = "bezier", points = { {0.22, 1.08}, {0.36, 1}  } }) -- moves/resizes: settles with a hint of bounce
hl.curve("glide",       { type = "bezier", points = { {0.16, 1},   {0.3, 1}    } }) -- long, silky deceleration
hl.curve("leave",         { type = "bezier", points = { {0.5, 0},    {0.75, 0}   } }) -- quick exit

-- Windows: pop in on a spring, shrink away fast, glide when moved or tiled
hl.animation({ leaf = "windowsIn",   enabled = true, speed = 4.2, bezier = "spring", style = "popin 88%" })
hl.animation({ leaf = "windowsOut",  enabled = true, speed = 2.0, bezier = "leave",    style = "popin 92%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 4.4, bezier = "settle" })

-- Fades
hl.animation({ leaf = "fadeIn",      enabled = true, speed = 3.0, bezier = "glide" })
hl.animation({ leaf = "fadeOut",     enabled = true, speed = 2.0, bezier = "leave" })
hl.animation({ leaf = "fadeSwitch",  enabled = true, speed = 3.5, bezier = "glide" })
hl.animation({ leaf = "fadeShadow",  enabled = true, speed = 3.5, bezier = "glide" })
hl.animation({ leaf = "fadeDim",     enabled = true, speed = 3.5, bezier = "glide" })
hl.animation({ leaf = "fadePopupsIn",  enabled = true, speed = 2.2, bezier = "glide" }) -- app menus/tooltips
hl.animation({ leaf = "fadePopupsOut", enabled = true, speed = 1.4, bezier = "leave" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 3.0, bezier = "glide" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.8, bezier = "leave" })

-- Layers (the shell's popups animate themselves: see rules.lua nex-no-anim)
hl.animation({ leaf = "layersIn",    enabled = true, speed = 3.8, bezier = "glide",  style = "slide" })
hl.animation({ leaf = "layersOut",   enabled = true, speed = 2.2, bezier = "leave",    style = "slide" })

-- Desktops: a full, smooth slide like swiping between spaces
hl.animation({ leaf = "workspaces",  enabled = true, speed = 4.6, bezier = "glide",  style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3.6, bezier = "glide", style = "slidefadevert 20%" })

hl.animation({ leaf = "border",      enabled = true, speed = 5, bezier = "glide" })
hl.animation({ leaf = "zoomFactor",  enabled = true, speed = 4, bezier = "glide" })
hl.animation({ leaf = "monitorAdded", enabled = true, speed = 5, bezier = "glide" })
