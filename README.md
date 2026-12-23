# nex-dots

A desktop for Hyprland, drawn in dots. One Quickshell shell, black and white, with a taskbar, a notch and thirteen things you probably haven't seen on a desktop.

![The desktop](media/desktop.webp)

![A walk through Nexus, Metropolis, Atrium, Cosmos and Singularity](media/tour.webp)

## Only here

| | Keys | |
|---|---|---|
| **Nexus** | `SUPER + Space` | The whole system as one live map. Every dot is a real process; turn the clock back to see what was there |
| **Cosmos** | `SUPER + SHIFT + D` | What fills your disk, as a sky |
| **Metropolis** | `SUPER + SHIFT + M` | Running programs as a city |
| **Atrium** | `SUPER + Y` | Your windows in a room, ray traced live |
| **Melt** | `SUPER + K` | The desktop as liquid |
| **Singularity** | `SUPER + H` | A black hole that swallows windows, and gives them back |
| **Strata** | `SUPER + A` | Your desktops as floors of one building |
| **Versus** | `SUPER + D` | The last two things you copied, compared |
| **Beam** | `SUPER + B` | Files to and from a phone on the same network, by QR code |
| **Faders** | `SUPER + U` | A volume fader on every window |
| **Cutout** | `SUPER + O` | Pin a live piece of any window |
| **X-ray** | `SUPER + I` | What is behind each window: process, memory, files |
| **Rewind** | `SUPER + T` | Your day, to scroll back through |

| Nexus | Atrium |
|---|---|
| ![Nexus](media/nexus.webp) | ![Atrium](media/atrium.webp) |
| **Metropolis** | **Cosmos** |
| ![Metropolis](media/metropolis.webp) | ![Cosmos](media/cosmos.webp) |
| **Singularity** | **Strata** |
| ![Singularity](media/singularity.webp) | ![Strata](media/strata.webp) |
| **X-ray** | **Rewind** |
| ![X-ray](media/xray.webp) | ![Rewind](media/rewind.webp) |
| **Notch** | **Lock screen** |
| ![Notch](media/notch.webp) | ![Lock screen](media/lock.webp) |

The **notch** shows music with lyrics, weather, messages you can answer, a pomodoro timer, reminders, screen time, a shelf for files, developer services and Claude Code.
Around it: taskbar, app launcher, quick settings, calendar, notification centre, window snapping, Alt+Tab, task view, clipboard history, screenshots, screen recording, lock screen and a settings window.

`SUPER + /` shows every shortcut. In the first minute after installing (and after a graphics driver update) Atrium and Cosmos may ask you to wait: the driver is still building their shaders. They open by themselves when it is done.

## Install

Made on Arch with Hyprland 0.57 (its config here is Lua, so older versions won't do) and Quickshell 0.3.

    git clone https://github.com/bayuadhie-dev/nex-dots ~/nex-dots
    ~/nex-dots/install.sh

The script installs packages with pacman and links `hypr` and `shell` into `~/.config`. A config you already have is moved aside, not deleted. Keep the folder where it is afterwards.

Fonts: [Space Grotesk](https://fonts.google.com/specimen/Space+Grotesk) and [Doto](https://fonts.google.com/specimen/Doto).

Optional:

- `titlebars/build.sh` puts – □ × on every window. Run it again after each Hyprland update.
- `claude/connect.py` lets the notch follow Claude Code.
- Beam listens on port 47800 (TCP), on the local network and only while it is open. With a firewall, allow that port.

## Make it yours

Most things are in the settings window. For the rest, make these files; git never touches them:

`~/.config/nex-dots/keys.lua`, names as in `hypr/nex/keys.lua`:

    return { terminal = "SUPER + T", rewind = false }

`~/.config/nex-dots/user.lua`, runs last, any Hyprland Lua:

    hl.monitor({ output = "DP-1", mode = "2560x1440@144", position = "0x0", scale = 1 })

## What goes over the network

Weather comes from open-meteo.com and lyrics from lrclib.net, which gets the title and artist. For the weather where you are, ipapi.co is asked for your rough location; set a city in the settings to avoid that. Rewind, screen time and everything Nexus shows stay on your computer.

## Changing the theme

Light and dark also apply to GTK and KDE apps: the shell writes its own `gtk.css`. One you had is kept beside it as `gtk.css.before-nex`.

## Thanks

[Hyprland](https://hyprland.org) and [hyprland-plugins](https://github.com/hyprwm/hyprland-plugins) (`titlebars/hyprbars-nex.patch` changes its hyprbars), [Quickshell](https://quickshell.org), [Material Symbols](https://fonts.google.com/icons), [Papirus](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme), Space Grotesk and Doto.

Made with help from Claude.

## License

[GPL-3.0 or later](LICENSE). `titlebars/hyprbars-nex.patch` changes hyprbars, which is BSD-3-Clause, and stays under that license.
