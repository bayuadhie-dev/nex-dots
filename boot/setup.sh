#!/bin/sh
# From the power button to the desktop in dots. Needs root, and shows from the next start on.
#   sudo boot/setup.sh login     the login screen (greetd)
#   sudo boot/setup.sh splash    the picture while starting (Plymouth); makes the boot image again
#   sudo boot/setup.sh menu      the boot menu (GRUB, next to systemd-boot): tried once at the next start
#   sudo boot/setup.sh menu keep     and from then on always
#   sudo boot/setup.sh remove    all of it back to what you had
# If something goes wrong: Ctrl+Alt+F3 is a text login. For the splash, add plymouth.enable=0 to the kernel's line in the boot menu.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
root=${NEX_ROOT:-}                                       # another root, to try this script without touching the system
[ -n "$root" ] || [ "$(id -u)" = 0 ] || { echo "Run it with sudo: sudo $0 ${1:-login}"; exit 1; }
state=$root/var/lib/nex-dots; login=$root/usr/share/nex-login; theme=$root/usr/share/plymouth/themes/nex
greetd=$root/etc/greetd/config.toml; dm=$root/etc/systemd/system/display-manager.service
umask 022

image() {
    if command -v reinstall-kernels >/dev/null; then reinstall-kernels
    elif command -v mkinitcpio >/dev/null; then
        grep -Eq '^HOOKS=.*plymouth' "$root/etc/mkinitcpio.conf" || echo "Put plymouth in HOOKS in /etc/mkinitcpio.conf (after udev or systemd), then run mkinitcpio -P again."
        mkinitcpio -P
    elif command -v dracut >/dev/null; then dracut --regenerate-all --force
    else echo "Make your boot image again to see the change."; fi
}

# with both the splash and the login screen here, the ball stays on the screen between them
units=$root/etc/systemd/system
hold() {
    [ -e "$state/login" ] && [ -e "$state/splash" ] || return 0
    mkdir -p "$units/plymouth-quit.service.d" "$units/plymouth-quit-wait.service.d"
    printf '[Service]\nExecStart=\nExecStart=-/usr/share/nex-login/hold.sh\n' >"$units/plymouth-quit.service.d/nex.conf"
    printf '[Unit]\nAfter=plymouth-quit.service\n[Service]\nExecStart=\nExecStart=/usr/bin/true\n' >"$units/plymouth-quit-wait.service.d/nex.conf"
    printf '[Unit]\nDescription=Close the splash once the login screen is there\nAfter=greetd.service\n[Service]\nType=exec\nExecStart=/usr/share/nex-login/release.sh\n[Install]\nWantedBy=graphical.target\n' >"$units/nex-splash-end.service"
    systemctl daemon-reload
    systemctl enable nex-splash-end.service
}
unhold() {
    [ -e "$units/nex-splash-end.service" ] || return 0
    systemctl disable nex-splash-end.service
    rm "$units/nex-splash-end.service" "$units/plymouth-quit.service.d/nex.conf" "$units/plymouth-quit-wait.service.d/nex.conf"
    rmdir --ignore-fail-on-non-empty "$units/plymouth-quit.service.d" "$units/plymouth-quit-wait.service.d"
    systemctl daemon-reload
}
number() { efibootmgr | sed -n 's/^Boot\([0-9A-F]\{4\}\)[* ] nex\t.*/\1/p' | head -1; }      # of our entry in the firmware
order() { efibootmgr | sed -n 's/^BootOrder: //p'; }

case "${1:-}" in
login)
    for c in qs Hyprland; do command -v $c >/dev/null || { echo "Missing: $c. Run install.sh first."; exit 1; }; done
    command -v greetd >/dev/null || pacman -S --needed greetd
    id greeter >/dev/null
    mkdir -p "$state" "$login" "$root/etc/greetd" "$root/var/cache/nex-login"
    install -m 644 "$here"/login/*.qml "$here"/login/*.qsb "$here"/login/*.lua "$here"/login/Doto* "$login/"
    install -m 755 "$here"/login/*.sh "$login/"
    [ -n "$root" ] || chown greeter: /var/cache/nex-login
    # the keyboard you type your password on
    get() { sed -n "s/^$1=//p" "$root/etc/vconsole.conf" 2>/dev/null | tr -d "\"'" | tail -1; }
    layout=${NEX_LAYOUT:-$(get XKBLAYOUT)}; variant=${NEX_VARIANT:-$(get XKBVARIANT)}
    case "$layout$variant" in *[!a-zA-Z0-9,_-]*) echo "Odd keyboard layout: $layout $variant"; exit 1;; esac
    sed -i "s/kb_layout = \"us\", kb_variant = \"\"/kb_layout = \"${layout:-us}\", kb_variant = \"$variant\"/" "$login/hyprland.lua"
    # as the user who will run it: Hyprland refuses root
    tmp=$(mktemp -d); as=
    if [ "$(id -u)" = 0 ]; then chown greeter: "$tmp"; as="runuser -u greeter --"; fi
    bad=$(cd / && $as env HOME="$tmp" XDG_RUNTIME_DIR="$tmp" Hyprland --verify-config -c "$login/hyprland.lua" 2>&1 | tail -1) || true
    rm -r "$tmp"
    [ "$bad" = "config ok" ] || { echo "Hyprland doesn't accept the login screen's config: $bad. Nothing was switched."; exit 1; }
    if ! [ -e "$state/login" ]; then                     # what was there, once
        [ ! -e "$greetd" ] || cp -a "$greetd" "$state/greetd.toml"
        if [ -L "$dm" ]; then basename "$(readlink "$dm")"; else echo none; fi >"$state/login"
    fi
    printf '# written by nex-dots, boot/setup.sh\n[terminal]\nvt = 1\n\n[default_session]\ncommand = "/usr/share/nex-login/start.sh"\nuser = "greeter"\n' >"$greetd"
    was=$(cat "$state/login")
    [ "$was" = none ] || [ "$was" = greetd.service ] || systemctl disable "$was"
    systemctl enable greetd.service
    hold
    echo "The login screen is set, with the keyboard layout ${layout:-us}${variant:+ ($variant)}. Another one: sudo NEX_LAYOUT=de $0 login"
    echo "You see it at the next start."
    ;;
splash)
    command -v plymouth-set-default-theme >/dev/null || pacman -S --needed plymouth
    [ -e "$here/splash/ball-0.png" ] || { echo "The pictures are missing: python3 $here/splash/make.py"; exit 1; }
    mkdir -p "$state" "$theme"
    install -m 644 "$here"/splash/*.png "$here"/splash/nex.script "$here"/splash/nex.plymouth "$theme/"
    [ -e "$state/splash" ] || plymouth-set-default-theme >"$state/splash"
    plymouth-set-default-theme nex
    hold
    image
    grep -qw splash "$root/proc/cmdline" 2>/dev/null || echo "The kernel's line has no 'splash' yet. Add 'quiet splash' to it in your boot loader's settings."
    echo "You see it at the next start."
    ;;
menu)
    case "${2:-}" in ""|keep) ;; *) echo "Not known: menu $2. It is: $0 menu, or $0 menu keep"; exit 1;; esac
    esp=${NEX_ESP:-$(bootctl -p)}
    if [ "${2:-}" = keep ]; then
        n=$(number); [ -n "$n" ] && [ -e "$state/menu" ] || { echo "First try it: sudo $0 menu"; exit 1; }
        efibootmgr -q -o "$n,$(cat "$state/menu")"
        echo "The menu now comes at every start. systemd-boot is still there, in the firmware's boot menu."
        exit
    fi
    [ -d /sys/firmware/efi ] || { echo "This needs UEFI."; exit 1; }
    ls "$esp"/loader/entries/*.conf >/dev/null 2>&1 || { echo "No systemd-boot entries in $esp/loader/entries. This menu reads those; for a GRUB you already have, use boot/menu as its theme."; exit 1; }
    case "$(bootctl status 2>/dev/null)" in *"Secure Boot: enabled"*) echo "Secure Boot is on and would refuse this GRUB. Nothing was changed."; exit 1;; esac
    for p in grub efibootmgr; do pacman -T $p >/dev/null || pacman -S --needed $p; done
    grub-script-check "$here/menu/grub.cfg"
    mkdir -p "$state"
    [ -e "$state/menu" ] || order >"$state/menu"
    grub-install --target=x86_64-efi --efi-directory="$esp" --boot-directory="$esp/nex" --bootloader-id=nex --no-nvram
    mkdir -p "$esp/nex/grub/nex"
    install -m 644 "$here/menu/grub.cfg" "$esp/nex/grub/"
    rm -f "$esp"/nex/grub/nex/*
    install -m 644 "$here"/menu/theme.txt "$here"/menu/pill_*.png "$here"/menu/line_*.png "$here"/menu/tick.png "$here"/menu/none.png "$here"/menu/*.pf2 "$esp/nex/grub/nex/"
    # the backdrop drawn for this screen, or the nearest: the built-in screen, else the first one that is on
    screen=$(for c in /sys/class/drm/card*-eDP-* /sys/class/drm/card*-*; do
        [ "$(cat "$c/status" 2>/dev/null)" = connected ] && sed -n '1s/^\([0-9]*x[0-9]*\).*/\1/p' "$c/modes"; done | head -1)
    tall=${screen#*x}
    [ -z "$screen" ] || sed -i "s/^set gfxmode=auto/set gfxmode=$screen,auto/" "$esp/nex/grub/grub.cfg"
    back=$(for f in "$here"/menu/back-*.png; do h=${f##*-}; h=${h%.png}; d=$((h - ${tall:-1080})); echo "${d#-} $f"; done | sort -n | head -1 | cut -d' ' -f2-)
    install -m 644 "$back" "$esp/nex/grub/nex/back.png"
    [ -s "$esp/EFI/nex/grubx64.efi" ] || { echo "GRUB was not written. Nothing was switched."; exit 1; }
    if [ -z "$(number)" ]; then
        dev=$(basename "$(findmnt -no SOURCE "$esp")")
        efibootmgr -q -C -d "/dev/$(lsblk -no PKNAME "/dev/$dev")" -p "$(cat "/sys/class/block/$dev/partition")" -L nex -l '\EFI\nex\grubx64.efi'
    fi
    efibootmgr -q -n "$(number)"
    echo "The next start uses the new menu, once. If it fails, restart: you are back with systemd-boot."
    echo "To keep it: sudo $0 menu keep"
    ;;
remove)
    unhold
    if [ -e "$state/menu" ]; then
        esp=${NEX_ESP:-$(bootctl -p)}
        n=$(number); [ -z "$n" ] || efibootmgr -q -b "$n" -B
        efibootmgr -q -o "$(cat "$state/menu")"
        rm -rf "$esp/EFI/nex" "$esp/nex"; rm "$state/menu"
        echo "The boot menu is systemd-boot again."
    fi
    if [ -e "$state/login" ]; then
        was=$(cat "$state/login")
        if [ -e "$state/greetd.toml" ]; then cp -a "$state/greetd.toml" "$greetd"; else rm -f "$greetd"; fi
        if [ "$was" != greetd.service ]; then systemctl disable greetd.service; [ "$was" = none ] || systemctl enable "$was"; fi
        rm -r "$login" "$state/login"; rm -f "$state/greetd.toml"
        echo "The login screen is what it was: $was"
    fi
    if [ -e "$state/splash" ]; then
        plymouth-set-default-theme "$(cat "$state/splash")"
        rm -r "$theme" "$state/splash"
        image
    fi
    ;;
*) sed -n '2,8p' "$0" | cut -c3-; exit 1;;
esac
