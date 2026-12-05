#!/bin/bash
# Antigravity CLI (agy) status line matching Claude Code's layout and usage bars
# Row 1: user@host Plan · email · Model · effort · ctx% · XP · 5h/7d usage bars
# Row 2: active cycle_mode indicator (auto / accept-edits / plan), matching Claude Code

input=$(cat)

# Extract session and model metadata from agy's stdin JSON payload
PLAN_TIER=$(printf '%s' "$input" | jq -r '.plan_tier // empty' 2>/dev/null)
EMAIL=$(printf '%s' "$input" | jq -r '.email // empty' 2>/dev/null)
MODEL=$(printf '%s' "$input" | jq -r '.model.display_name // .model.id // "?"' 2>/dev/null)
EFFORT=$(printf '%s' "$input" | jq -r '.model.effort // empty | ascii_downcase' 2>/dev/null)
CTX_PCT=$(printf '%s' "$input" | jq -r '.context_window.used_percentage // 0' 2>/dev/null | awk '{printf "%.0f", $1}')
CYCLE_MODE=$(printf '%s' "$input" | jq -r '.cycle_mode // empty | ascii_downcase' 2>/dev/null)

# Strip trailing "(Low|Medium|High|Extra|XHigh|Max)" from display_name when effort
# is rendered separately, avoiding "Gemini 4 Neon (Medium) · medium".
if [ -n "$EFFORT" ]; then
  MODEL=$(printf '%s' "$MODEL" | sed -E 's/ \((Low|Medium|High|Extra|XHigh|Max)\)$//I')
fi

# Extract 5h and 7d/weekly quota usage from agy's .quota map.
# agy reports remaining_fraction (0..1); convert to used percentage (0..100)
# so the progress bars fill up identically to Claude Code's.
IFS='|' read -r FIVE_H WEEK WEEK_RESET_IN FALLBACK_PCT FALLBACK_LABEL < <(
  printf '%s' "$input" | jq -r '
    ((.model.id // .model.display_name // "") | ascii_downcase) as $m
    | (if ($m | contains("claude")) then "claude"
       elif ($m | contains("gpt")) then "gpt"
       else "gemini" end) as $fam
    | ((.quota // {}) | to_entries
       | map(select(((.value.disabled // false) | not) and (.value.remaining_fraction != null)))) as $buckets
    | ([$buckets[] | select((.key | ascii_downcase) | (contains("5h") and contains($fam)))][0]
       // [$buckets[] | select((.key | ascii_downcase) | contains("5h"))][0]) as $b5
    | ([$buckets[] | select((.key | ascii_downcase) | ((contains("weekly") or contains("7d")) and contains($fam)))][0]
       // [$buckets[] | select((.key | ascii_downcase) | (contains("weekly") or contains("7d")))][0]) as $bw
    | (if ($b5 == null and $bw == null and ($buckets | length) > 0) then $buckets[0] else null end) as $bf
    | def used_pct(b):
        if b == null then ""
        else
          (((1 - b.value.remaining_fraction) * 100) + 0.5 | floor)
          | if . < 0 then 0 elif . > 100 then 100 else . end
          | tostring
        end;
      def reset_sec(b):
        if b == null then ""
        elif b.value.reset_in_seconds != null then (b.value.reset_in_seconds | floor | tostring)
        elif b.value.reset_time != null then
          ((b.value.reset_time | sub("\\.[0-9]+Z$"; "Z") | fromdateiso8601) - now | floor | tostring)
        else "" end;
    [
      used_pct($b5),
      used_pct($bw),
      reset_sec($bw),
      used_pct($bf),
      (if $bf != null then $bf.key else "" end)
    ] | join("|")
  ' 2>/dev/null
)

# Colors (Catppuccin Mocha palette, matching claude-code/statusline.sh)
CYAN='\033[38;2;137;180;250m'
GREEN='\033[38;2;166;227;161m'
YELLOW='\033[38;2;249;226;175m'
RED='\033[38;2;243;139;168m'
MAUVE='\033[38;2;203;166;247m'
PURPLE='\033[38;2;160;32;240m'
SCREAM='\033[1m\033[38;2;255;0;0m'
DIM='\033[2m'
RESET='\033[0m'

EFFORT_COLOR=""
case "$EFFORT" in
  low|medium)  EFFORT_COLOR="$GREEN" ;;
  high)        EFFORT_COLOR="$YELLOW" ;;
  xhigh|extra) EFFORT_COLOR="$RED" ;;
  max)         EFFORT_COLOR="$SCREAM" ;;
esac

# Narrow usage bar, identical to Claude Code's statusline.sh
make_bar() {
  local pct=${1%.*}
  local label=$2
  local width=6
  local filled=$(( pct * width / 100 ))
  [ "$filled" -gt "$width" ] && filled=$width
  local empty=$(( width - filled ))
  local bar=""
  for ((i=0; i<filled; i++)); do bar+="━"; done
  for ((i=0; i<empty; i++)); do bar+="─"; done
  printf "${PURPLE}%s${RESET} ${PURPLE}%d%%${RESET} ${DIM}%s${RESET}" "$bar" "$pct" "$label"
}

# Read Code::Stats XP for today from counter file
XP_FILE="/tmp/codestats-xp-today"
TODAY=$(date '+%Y-%m-%d')
SESSION_XP=0
LAST_LANG=""

if [ -f "$XP_FILE" ]; then
  STORED_DATE=$(sed -n '1p' "$XP_FILE")
  if [ "$STORED_DATE" = "$TODAY" ]; then
    SESSION_XP=$(sed -n '2p' "$XP_FILE")
    LAST_LANG=$(sed -n '3p' "$XP_FILE")
  fi
fi

# Machine chip with deterministic CRC32-derived 24-bit colour.
# Fall back to uname -n because Arch does not always ship hostname (inetutils).
HOST_NAME=$(hostname -s 2>/dev/null) || HOST_NAME=$(uname -n 2>/dev/null) || HOST_NAME="$HOSTNAME"
HOST_NAME="${HOST_NAME%%.*}"
USER_NAME=$(id -un 2>/dev/null) || USER_NAME="$USER"
HOST_TAG=""
if [ -n "$HOST_NAME" ]; then
  HOST_HASH=$(printf '%s' "$HOST_NAME" | cksum | cut -d' ' -f1)
  HOST_SGR=$(awk -v hash="${HOST_HASH:-0}" '
    function hue2rgb(p, q, t) {
      if (t < 0) t += 1
      if (t > 1) t -= 1
      if (t < 1 / 6) return p + (q - p) * 6 * t
      if (t < 1 / 2) return q
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6
      return p
    }
    BEGIN {
      h = (hash % 65536) / 65536
      s = 0.45 + 0.35 * ((int(hash / 65536) % 256) / 256)
      l = 0.30 + 0.22 * ((int(hash / 16777216) % 256) / 256)
      q = (l < 0.5) ? l * (1 + s) : l + s - l * s
      p = 2 * l - q
      r = int(hue2rgb(p, q, h + 1 / 3) * 255 + 0.5)
      g = int(hue2rgb(p, q, h) * 255 + 0.5)
      b = int(hue2rgb(p, q, h - 1 / 3) * 255 + 0.5)
      lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255
      fg = (lum > 0.5) ? "38;2;17;17;27" : "38;2;255;255;255"
      printf "48;2;%d;%d;%d;%s", r, g, b, fg
    }
  ')
  HOST_TAG="\033[${HOST_SGR}m ${USER_NAME}@${HOST_NAME} ${RESET}"
fi

# Build output line
LINE=""
[ -n "$HOST_TAG" ] && LINE="${HOST_TAG} "
if [ -n "$PLAN_TIER" ]; then
  LINE="${LINE}${MAUVE}${PLAN_TIER}${RESET} ${DIM}\xC2\xB7${RESET} "
fi
if [ -n "$EMAIL" ]; then
  LINE="${LINE}${DIM}${EMAIL}${RESET} ${DIM}\xC2\xB7${RESET} "
fi
LINE="${LINE}${CYAN}${MODEL}${RESET}"

if [ -n "$EFFORT" ]; then
  LINE="${LINE} ${DIM}\xC2\xB7${RESET} ${EFFORT_COLOR}${EFFORT}${RESET}"
fi

# Context %
LINE="${LINE} ${DIM}\xC2\xB7${RESET} \033[38;2;171;179;241m${CTX_PCT:-0}%${RESET}"

# XP with last gain
LAST_XP=""
[ -f /tmp/codestats-last-xp ] && LAST_XP=$(cat /tmp/codestats-last-xp 2>/dev/null)

if [ "$SESSION_XP" -gt 0 ]; then
  XP_PART="${YELLOW}XP: ${SESSION_XP}${RESET}"
  [ -n "$LAST_XP" ] && [ "$LAST_XP" -gt 0 ] 2>/dev/null && XP_PART="${XP_PART} ${YELLOW}+${LAST_XP}${RESET}"
  [[ "$LAST_LANG" == */* ]] && LAST_LANG=""
  [ -n "$LAST_LANG" ] && XP_PART="${XP_PART} ${DIM}(${LAST_LANG})${RESET}"
  LINE="${LINE} ${DIM}\xC2\xB7${RESET} ${XP_PART}"
fi

# Usage progress bars inline on the first row
if [ -n "$FIVE_H" ] || [ -n "$WEEK" ] || [ -n "$FALLBACK_PCT" ]; then
  USAGE_BARS=""
  [ -n "$FIVE_H" ] && USAGE_BARS="$(make_bar "$FIVE_H" "5h")"
  if [ -n "$WEEK" ]; then
    [ -n "$USAGE_BARS" ] && USAGE_BARS="${USAGE_BARS}  "
    USAGE_BARS="${USAGE_BARS}$(make_bar "$WEEK" "7d")"
    # Hours until the weekly window resets, rounded up so it never reads 0h early.
    if [ -n "$WEEK_RESET_IN" ]; then
      RH=$(( (WEEK_RESET_IN + 3599) / 3600 ))
      [ "$RH" -lt 0 ] && RH=0
      USAGE_BARS="${USAGE_BARS} ${DIM}reset in ${RH}h${RESET}"
    fi
  elif [ -z "$FIVE_H" ] && [ -n "$FALLBACK_PCT" ]; then
    USAGE_BARS="$(make_bar "$FALLBACK_PCT" "$FALLBACK_LABEL")"
  fi
  LINE="${LINE}  ${USAGE_BARS}"
fi

printf '%b\n' "$LINE"

# Mode indicator on row 2, matching Claude Code's bottom mode bar
MODE_LINE=""
case "$CYCLE_MODE" in
  auto)         MODE_LINE="${YELLOW}\xE2\x8F\xB5\xE2\x8F\xB5 auto mode on${RESET} ${DIM}(shift+tab to cycle)${RESET}" ;;
  accept-edits) MODE_LINE="${MAUVE}\xE2\x8F\xB5\xE2\x8F\xB5 accept edits on${RESET} ${DIM}(shift+tab to cycle)${RESET}" ;;
  plan)         MODE_LINE="${GREEN}\xE2\x8F\xB8 plan mode on${RESET} ${DIM}(shift+tab to cycle)${RESET}" ;;
esac
if [ -n "$MODE_LINE" ]; then
  printf '%b\n' "$MODE_LINE"
fi
