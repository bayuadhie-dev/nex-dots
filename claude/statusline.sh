#!/usr/bin/env bash
# Claude Code statusline for nex-dots.
#
# Renders a compact status line, and — because this is the only place Claude
# Code hands out real quota numbers — caches them to
# ~/.cache/nex-dots/claude-usage.json so the bar's notch can show true usage
# instead of guessing from token prices.
set -uo pipefail

IN=$(cat)
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/nex-dots"
mkdir -p "$CACHE_DIR"
command -v jq >/dev/null 2>&1 || { printf 'claude'; exit 0; }

# Publish the bits the notch needs (atomic write: the reader watches this file).
#
# Every session's status line writes this one file, and each reports the
# rate limits *it* last saw. An idle session therefore overwrites a current
# reading with its own stale, lower one — which made the notch's ring jump
# between values as whichever session drew last won.
#
# Within a window the quota only climbs, so the highest reading seen for
# the current window is the true one. A new window (resets_at moves) starts
# the comparison over.
PREV="$CACHE_DIR/claude-usage.json"

# Read the previous cache defensively. A half-written file used to poison
# every later run for good: jq refuses to parse it, the && chain below never
# reaches the mv, and the cache stays frozen at whatever it held when it
# broke. Validate it here and fall back to an empty object, so one bad write
# costs a single reading instead of every reading from then on.
PREV_JSON=$(jq -ec . "$PREV" 2>/dev/null) || PREV_JSON='{}'

# Every session writes this cache, so the scratch file has to be per-process.
# Sharing one name let two status lines write the same file at once and
# publish the interleaved result — which is exactly how it broke.
TMP="$CACHE_DIR/claude-usage.$$.tmp"

printf '%s' "$IN" | jq -c --argjson prev "$PREV_JSON" '
    ($prev // {}) as $p
    | (.rate_limits.five_hour.resets_at // null) as $r5
    | (.rate_limits.seven_day.resets_at // null) as $r7
    | (.rate_limits.five_hour.used_percentage // null) as $h5
    | (.rate_limits.seven_day.used_percentage // null) as $d7
    | {
        five_hour:
            (if ($p.five_hour_resets == $r5) and (($p.five_hour // -1) > ($h5 // -1))
             then $p.five_hour else $h5 end),
        five_hour_resets: $r5,
        seven_day:
            (if ($p.seven_day_resets == $r7) and (($p.seven_day // -1) > ($d7 // -1))
             then $p.seven_day else $d7 end),
        seven_day_resets: $r7,
        context:          (.context_window.used_percentage // null),
        cost:             (.cost.total_cost_usd // null),
        model:            (.model.display_name // null),
        updated:          now
    }' > "$TMP" 2>/dev/null \
    && mv -f "$TMP" "$PREV"
rm -f "$TMP" 2>/dev/null

j() { printf '%s' "$IN" | jq -r "$1 // empty" 2>/dev/null; }

MODEL=$(j '.model.display_name')
DIR=$(j '.workspace.current_dir')
[ -n "$DIR" ] && DIR=$(basename "$DIR")
BRANCH=$(git -C "$(j '.workspace.current_dir')" branch --show-current 2>/dev/null)
H5=$(j '.rate_limits.five_hour.used_percentage')
D7=$(j '.rate_limits.seven_day.used_percentage')
CTX=$(j '.context_window.used_percentage')
COST=$(j '.cost.total_cost_usd')

DIM=$'\033[38;5;245m'; OFF=$'\033[0m'
SEP="$DIM│$OFF"

# Green under 50%, amber under 80%, red above.
tint() {
    if   [ "${1:-0}" -ge 80 ]; then printf '\033[38;5;174m'
    elif [ "${1:-0}" -ge 50 ]; then printf '\033[38;5;179m'
    else printf '\033[38;5;108m'; fi
}

OUT=""
[ -n "$MODEL" ]  && OUT+="$(printf '\033[38;5;140m%s\033[0m' "$MODEL")"
[ -n "$DIR" ]    && OUT+=" $SEP $(printf '\033[38;5;111m%s\033[0m' "$DIR")"
[ -n "$BRANCH" ] && OUT+=" $(printf '\033[38;5;108m⎇ %s\033[0m' "$BRANCH")"

if [ -n "$H5" ] || [ -n "$D7" ]; then
    OUT+=" $SEP "
    [ -n "$H5" ] && OUT+="$(tint "$H5")$(printf '5h %s%%' "$H5")$OFF"
    [ -n "$H5" ] && [ -n "$D7" ] && OUT+="$DIM·$OFF"
    [ -n "$D7" ] && OUT+="$(tint "$D7")$(printf '7d %s%%' "$D7")$OFF"
fi

[ -n "$CTX" ]  && OUT+=" $SEP $(tint "$CTX")$(printf 'ctx %s%%' "$CTX")$OFF"
[ -n "$COST" ] && OUT+=" $SEP $(printf '\033[38;5;179m$%.2f\033[0m' "$COST")"

printf '%s' "$OUT"
