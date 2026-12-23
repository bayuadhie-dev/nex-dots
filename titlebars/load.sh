#!/bin/sh
# Loaded from outside the config: a plugin loaded while the config is being read stalls Hyprland.
so="${XDG_DATA_HOME:-$HOME/.local/share}/nex-dots/hyprbars-$(hyprctl version -j | jq -r .version).so"
[ -f "$so" ] || exit 0
hyprctl plugin list | grep -q hyprbars && exit 0
hyprctl plugin load "$so" && sleep 1 && hyprctl reload
