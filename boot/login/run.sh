#!/bin/sh
# inside the small Hyprland: the login screen, and then out
export XDG_CACHE_HOME=/var/cache/nex-login QT_NO_XDG_DESKTOP_PORTAL=1
[ -w "$XDG_CACHE_HOME" ] || export XDG_CACHE_HOME="${XDG_RUNTIME_DIR:-/tmp}/nex-login-cache"
qs -p /usr/share/nex-login >"${XDG_RUNTIME_DIR:-/tmp}/nex-login.log" 2>&1 && : >"$NEX_LOGIN_OK"
hyprctl dispatch 'hl.dsp.exit()'
