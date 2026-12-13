#!/bin/bash
input=$(cat)

MODEL=$(echo "$input" | jq -r '.model.display_name')
DIR=$(echo "$input" | jq -r '.workspace.current_dir')
STYLE=$(echo "$input" | jq -r '.output_style.name // empty')

USED=$(echo "$input" | jq -r '((.context_window.total_input_tokens // 0) + (.context_window.total_output_tokens // 0))')
MAX=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')
PCT=$(echo "$input" | jq -r '.context_window.used_percentage // 0' | cut -d. -f1)

# used_percentage is relative to the effective (autocompact) window, not context_window_size.
# The integer pct bounds the window to [used/(pct+.5), used/(pct-.5)]; if exactly one multiple
# of 50k falls in that range it is the window. Otherwise reuse the last unambiguous value.
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/claude-statusline-window"
EFF=$(awk -v u="$USED" -v p="$PCT" 'BEGIN {
  if (p < 1) exit
  lo = u * 100 / (p + 0.5); hi = u * 100 / (p - 0.5)
  for (k = int(lo / 50000); k * 50000 <= hi; k++) if (k * 50000 >= lo && k > 0) { n++; v = k * 50000 }
  if (n == 1) print v }')
if [ -n "$EFF" ]; then
  mkdir -p "${CACHE%/*}" && echo "$EFF" >| "$CACHE"
else
  EFF=$(cat "$CACHE" 2>/dev/null)
fi

BRANCH=""
if git -C "$DIR" rev-parse --git-dir >/dev/null 2>&1; then
  BRANCH=$(git -C "$DIR" branch --show-current 2>/dev/null)
fi

fmt_tokens() {
  awk -v n="$1" 'BEGIN {
    if (n >= 1000000) { v = n / 1000000; suf = "M" }
    else if (n >= 1000) { v = n / 1000; suf = "K" }
    else { printf "%d", n; exit }
    if (v == int(v)) printf "%d%s", v, suf
    else printf "%.1f%s", v, suf
  }'
}

USED_FMT=$(fmt_tokens "$USED")
AC_FMT=""
[ -n "$EFF" ] && [ "$EFF" -gt 0 ] && AC_FMT=$(fmt_tokens "$EFF")

CYAN='\033[36m'
GREEN='\033[32m'
YELLOW='\033[33m'
RED='\033[31m'
RESET='\033[0m'

if [ "$PCT" -ge 90 ]; then
  PCT_COLOR="$RED"
elif [ "$PCT" -ge 70 ]; then
  PCT_COLOR="$YELLOW"
else PCT_COLOR="$GREEN"; fi


OUT="${CYAN}[$MODEL]${RESET} 📁 ${DIR##*/}"
[ -n "$BRANCH" ] && OUT="$OUT | 🌿 $BRANCH"
[ -n "$STYLE" ] && [ "$STYLE" != "default" ] && OUT="$OUT | 🎨 $STYLE"
OUT="$OUT | ${PCT_COLOR}${USED_FMT} (${PCT}%)${RESET}"
[ -n "$AC_FMT" ] && OUT="$OUT ${YELLOW}compact@${AC_FMT}${RESET}"

echo -e "$OUT"
