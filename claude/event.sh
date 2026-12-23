#!/bin/sh
# Tells the notch what Claude Code is doing.
#
# The transcript cannot tell "a tool is running" apart from "a permission
# prompt is waiting" — both leave a dangling tool_use. Hooks can, because
# Claude Code fires a distinct event for each. One script, called with the
# event name, so settings.json stays readable.
#
# Must never block and never fail: a hook that errors interrupts the turn.

event=${1:-unknown}
dir="${XDG_CACHE_HOME:-$HOME/.cache}/nex-dots"
mkdir -p "$dir" 2>/dev/null

# Drain stdin first — jq reading a pipe directly can stall if the payload
# is empty, and some events send nothing useful.
payload=$(cat 2>/dev/null)
tool=$(printf '%s' "$payload" | jq -r '.tool_name // ""' 2>/dev/null | head -1)
case "$tool" in *[!A-Za-z0-9_-]*) tool="" ;; esac

tmp="$dir/claude-event.$$"
printf '{"at":%s,"event":"%s","tool":"%s"}\n' \
    "$(date +%s)" "$event" "${tool:-}" > "$tmp" 2>/dev/null \
    && mv -f "$tmp" "$dir/claude-event.json" 2>/dev/null

rm -f "$tmp" 2>/dev/null
exit 0
