#!/usr/bin/env python3
"""The terminal in nex-dots' look: kitty, prompt, fastfetch, btop, cava, Neovim, fzf, bat.

    python3 terminal/setup.py             put it in
    python3 terminal/setup.py --remove    take it out again, and put back what was there

Your own files stay: kitty.conf and the shell's rc get one marked block, btop and cava one line
(the old one is remembered), and a file that has to make room moves aside.
"""
import json, os, re, shutil, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config"
DATA = os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share"
STATE = (os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state") + "/nex-dots/terminal.json"
BEGIN, END = "# >>> nex-dots terminal >>>", "# <<< nex-dots terminal <<<"
BLOCK = re.compile(r"\n?" + re.escape(BEGIN) + r".*?" + re.escape(END) + r"\n?", re.S)


def read(path):
    try:
        with open(path) as f: return f.read()
    except FileNotFoundError:
        return None


def write(path, text):
    """Through a link, if it is one: dotfiles are often linked."""
    path = os.path.realpath(path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    mode = os.stat(path).st_mode & 0o777 if os.path.exists(path) else None
    with open(path + ".nex-tmp", "w") as f: f.write(text)
    if mode is not None: os.chmod(path + ".nex-tmp", mode)
    os.replace(path + ".nex-tmp", path)


def save(done):
    write(STATE, json.dumps(done, indent=1))


def link(done, src, dst):
    if os.path.realpath(dst) == os.path.realpath(src): return
    aside = None
    if os.path.lexists(dst):
        aside = dst + ".before-nex-" + time.strftime("%Y%m%d-%H%M%S")
        os.rename(dst, aside)
        print(f"your {dst} is now {aside}")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    os.symlink(src, dst)
    done["links"][dst] = [src, aside or done["links"].get(dst, [0, None])[1]]
    save(done)


def block(done, path, text):
    old = read(path)
    new = BLOCK.sub("\n", old or "").rstrip("\n")
    write(path, (new + "\n\n" if new else "") + f"{BEGIN}\n{text}\n{END}\n")
    done["blocks"].setdefault(path, old is not None)
    save(done)


def line(done, path, pattern, new, section=None):
    """Sets one `key = value` line; remembers the old one."""
    old = read(path)
    found = re.search(pattern, old or "", re.M)
    if found and found[0] == new: return
    if found: text = old[:found.start()] + new + old[found.end():]
    elif section and old and section in old: text = old.replace(section, section + "\n" + new, 1)
    else: text = (old or "") + (f"{section}\n" if section else "") + new + "\n"
    write(path, text)
    done["lines"].setdefault(path, [new, found[0] if found else None, old is not None])
    save(done)


def running(name):
    subprocess.run(["pkill", "-USR2" if name != "kitty" else "-USR1", "-u", str(os.getuid()), "-x", name])


def install():
    done = json.loads(read(STATE) or '{"links": {}, "blocks": {}, "lines": {}}')
    have = lambda p: shutil.which(p) is not None
    if have("kitty"):
        k = CONFIG + "/kitty"
        link(done, HERE + "/kitty", k + "/nex")
        link(done, HERE + "/kitty/tab_bar.py", k + "/tab_bar.py")
        for mode, name in (("dark", "dark"), ("no-preference", "dark"), ("light", "light")):
            link(done, f"{HERE}/kitty/{name}.conf", f"{k}/{mode}-theme.auto.conf")
        block(done, k + "/kitty.conf", "include nex/nex.conf")
        running("kitty")
    if have("fastfetch"):
        link(done, HERE + "/sphere.txt", CONFIG + "/fastfetch/nex-sphere.txt")
        link(done, HERE + "/fastfetch.jsonc", CONFIG + "/fastfetch/config.jsonc")
    if have("btop"):
        dark = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"], capture_output=True, text=True).stdout.strip() != "'prefer-light'"
        # the shell points nex.theme at the other one when you change the mode (theme/Look.qml)
        for mode in ("dark", "light"): link(done, f"{HERE}/btop/nex-{mode}.theme", f"{CONFIG}/btop/themes/nex-{mode}.theme")
        t = CONFIG + "/btop/themes/nex.theme"
        if os.path.islink(t): os.unlink(t)
        os.symlink(f"nex-{'dark' if dark else 'light'}.theme", t)
        done["links"][t] = [os.readlink(t), None]
        line(done, CONFIG + "/btop/btop.conf", r"^color_theme *=.*$", 'color_theme = "nex"')
        running("btop")
    if have("cava"):
        link(done, HERE + "/cava", CONFIG + "/cava/themes/nex")
        line(done, CONFIG + "/cava/config", r"^theme *=.*$", "theme = 'nex'", "[color]")
        running("cava")
    if have("nvim"):
        link(done, HERE + "/nvim/nex.lua", DATA + "/nvim/site/colors/nex.lua")
        link(done, HERE + "/nvim/start.lua", DATA + "/nvim/site/plugin/nex.lua")
    if not have("starship"): print("The prompt needs starship: sudo pacman -S starship")
    if have("fish"): link(done, HERE + "/shell/nex.fish", CONFIG + "/fish/conf.d/nex.fish")
    for name, rc in (("bash", HOME + "/.bashrc"), ("zsh", (os.environ.get("ZDOTDIR") or HOME) + "/.zshrc")):
        if have(name) and (os.path.exists(rc) or os.environ.get("SHELL", "").endswith("/" + name)):
            block(done, rc, f'[ -r "{HERE}/shell/nex.sh" ] && . "{HERE}/shell/nex.sh"')
    print("Done. New terminals have it; `fastfetch` shows the sphere. To undo: python3 terminal/setup.py --remove")


def remove():
    done = json.loads(read(STATE) or "null")
    if not done: return print("Nothing to take out.")
    for dst, (src, aside) in done["links"].items():
        if os.path.islink(dst) and os.readlink(dst) in (src, "nex-dark.theme", "nex-light.theme"): os.unlink(dst)
        if aside and os.path.lexists(aside) and not os.path.lexists(dst): os.rename(aside, dst)
    for path, was in done["blocks"].items():
        text = read(path)
        if text is None: continue
        text = BLOCK.sub("\n", text).rstrip("\n")
        if text or was: write(path, text + "\n" if text else "")
        else: os.unlink(path)
    for path, (new, old, was) in done["lines"].items():
        text = read(path)
        if text is None: continue
        if not was and path.endswith("/cava/config"): os.unlink(path)
        else:
            text = text.replace(new, old, 1) if old else text.replace(new + "\n", "", 1)
            if text or was: write(path, text)
            else: os.unlink(path)
    os.unlink(STATE)
    for name in ("kitty", "btop", "cava"): running(name)
    print("Taken out; your own settings are back.")


remove() if "--remove" in sys.argv[1:] else install()
