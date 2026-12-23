#!/bin/sh
# Title bars with – □ × (hyprbars, with our patch). A plugin fits one exact Hyprland, so run this again after an update.
set -e
here=$(cd "$(dirname "$0")" && pwd)
version=$(hyprctl version -j | jq -r .version)
out="${XDG_DATA_HOME:-$HOME/.local/share}/nex-dots"
work=$(mktemp -d)
git clone -q https://github.com/hyprwm/hyprland-plugins "$work/src"
cd "$work/src"
# hyprpm.toml pairs Hyprland commits with plugin commits; without a match, the newest is tried
commit=$(hyprctl version -j | jq -r .commit)
pin=$(sed -nE "s/.*\"$commit\", *\"([0-9a-f]+)\".*/\1/p" hyprpm.toml | head -1)
[ -z "$pin" ] || git checkout -q "$pin"
git apply "$here/hyprbars-nex.patch"
make -C hyprbars all
mkdir -p "$out"
cp hyprbars/hyprbars.so "$out/hyprbars-$version.so"
echo "Built for Hyprland $version. It loads at the next login, or now with: $here/load.sh"
echo "The sources are still in $work"
