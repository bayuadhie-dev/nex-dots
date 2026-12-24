# nex-dots, linked into ~/.config/fish/conf.d by terminal/setup.py
status is-interactive; or exit
set -gx STARSHIP_CONFIG (path dirname (path dirname (path resolve (status filename))))/starship.toml
set -gx BAT_THEME ansi
set -gx FZF_DEFAULT_OPTS "$FZF_DEFAULT_OPTS --color=16,fg:-1,bg:-1,hl:1,fg+:15,bg+:-1,hl+:1,pointer:15,marker:1,prompt:15,info:8,border:8,spinner:15 --pointer=● --marker=● --prompt='● ' --separator=·"
set -g fish_color_normal normal
set -g fish_color_command brwhite --bold
set -g fish_color_keyword brwhite --bold
set -g fish_color_param white
set -g fish_color_option white
set -g fish_color_quote cyan --italics
set -g fish_color_redirection yellow
set -g fish_color_end yellow
set -g fish_color_operator yellow
set -g fish_color_escape yellow
set -g fish_color_comment brblack --italics
set -g fish_color_error red
set -g fish_color_autosuggestion brblack
set -g fish_color_selection --reverse
set -g fish_color_search_match --reverse
set -g fish_pager_color_completion white
set -g fish_pager_color_description brblack
set -g fish_pager_color_prefix brwhite --bold
set -g fish_pager_color_progress brblack
set -g fish_pager_color_selected_background --reverse
# config.fish comes after this file; if it didn't start starship, do it before the first prompt
function __nex_prompt --on-event fish_prompt
    functions -e __nex_prompt
    # another rice's config.fish may have painted over kitty's colours; back to the theme
    test "$TERM" = xterm-kitty; and printf '\e]104\a\e]110\a\e]111\a\e]112\a'
    set -q STARSHIP_SHELL; or not type -q starship; or starship init fish | source
end
