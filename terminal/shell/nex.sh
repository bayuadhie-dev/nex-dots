# nex-dots for bash and zsh, sourced from your rc file by terminal/setup.py
case $- in *i*) ;; *) return ;; esac
if [ -n "$ZSH_VERSION" ]; then __nex=${(%):-%x}; else __nex=${BASH_SOURCE[0]}; fi
export STARSHIP_CONFIG="$(dirname "$(dirname "$(readlink -f "$__nex")")")/starship.toml"
export BAT_THEME=ansi
export FZF_DEFAULT_OPTS="$FZF_DEFAULT_OPTS --color=16,fg:-1,bg:-1,hl:1,fg+:15,bg+:-1,hl+:1,pointer:15,marker:1,prompt:15,info:8,border:8,spinner:15 --pointer=● --marker=● --prompt='● ' --separator=·"
if [ -z "$STARSHIP_SHELL" ] || [ "$STARSHIP_SHELL" != "${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}" ]; then
    command -v starship >/dev/null && eval "$(starship init "${ZSH_VERSION:+zsh}${BASH_VERSION:+bash}")"
fi
unset __nex
