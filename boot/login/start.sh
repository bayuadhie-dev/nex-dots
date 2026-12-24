#!/bin/sh
# greetd starts this. If the login screen can't come up you get a plain text login instead.
dir=/usr/share/nex-login; run=${XDG_RUNTIME_DIR:-/tmp}; export NEX_LOGIN_OK="$run/nex-login.ok"
rm -f "$NEX_LOGIN_OK"
# all sixteen console colours dark: no flash of text between this screen and the desktop
for i in 0 1 2 3 4 5 6 7 8 9 A B C D E F; do printf '\033]P%s0a0a0a' $i; done; printf '\033[?25l\033[H\033[2J'
if command -v start-hyprland >/dev/null; then start-hyprland -- -c $dir/hyprland.lua; else Hyprland -c $dir/hyprland.lua; fi >"$run/nex-login-hyprland.log" 2>&1
[ -e "$NEX_LOGIN_OK" ] && exit 0
printf '\033]R\033[?25h\033[H\033[2J'
echo "The nex login screen did not start. The reason is in $run/nex-login*.log. This is a text login; to go back: boot/setup.sh remove"
exec agreety --cmd /bin/bash
