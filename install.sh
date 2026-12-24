#!/bin/sh
# nex-dots on Arch. Links into ~/.config; what was there moves aside, nothing is deleted.
#   ./install.sh              packages, links, wallpapers, icons
#   ./install.sh --no-packages
set -e
here=$(cd "$(dirname "$0")" && pwd)
config="${XDG_CONFIG_HOME:-$HOME/.config}"

need="hyprland hypridle quickshell qt6-5compat qt6-multimedia qt6-svg kitty cliphist wl-clipboard grim slurp cava gpu-screen-recorder brightnessctl playerctl
networkmanager bluez bluez-utils wireplumber pipewire-pulse upower power-profiles-daemon libnotify fd jq git zip imagemagick ffmpeg python python-pillow
mate-polkit papirus-icon-theme ttf-material-symbols-variable ttf-jetbrains-mono"
if [ "$1" != "--no-packages" ]; then
    # tuned-ppd and the like already speak for power-profiles-daemon
    missing=$(for p in $need; do pacman -T "$p" || true; done)
    # shellcheck disable=SC2086
    [ -z "$missing" ] || sudo pacman -S --needed $missing
fi

link() {
    if [ "$(readlink -f "$2")" = "$(readlink -f "$1")" ]; then return; fi
    if [ -e "$2" ] || [ -L "$2" ]; then
        aside="$2.before-nex-$(date +%Y%m%d-%H%M%S)"
        mv "$2" "$aside"; echo "your $2 is now $aside"
    fi
    mkdir -p "$(dirname "$2")"
    ln -s "$1" "$2"
}
link "$here/hypr" "$config/hypr"
link "$here/shell" "$config/quickshell/nex"
mkdir -p "$config/nex-dots"

python3 "$here/wallpapers/dotgen.py" "$HOME/Pictures/Wallpapers/nex-dots" >/dev/null
python3 "$here/icons/make-nex-line.py" >/dev/null || echo "The line icons were not made; Papirus is used."

for font in "Space Grotesk" "Doto"; do
    fc-list : family | grep -q "$font" || echo "Font missing: $font. Get it from fonts.google.com and put it in ~/.local/share/fonts."
done
echo "Done. Log out and choose Hyprland; SUPER + / shows every shortcut."
echo "Optional: titlebars/build.sh (– □ × on windows), terminal/setup.py (the terminal in the same look), claude/connect.py (Claude Code in the notch)."
