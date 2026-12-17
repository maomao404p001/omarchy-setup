#!/bin/bash
# Bar control for the desktop cat (~/.local/share/desktop-cat).
#   cat.sh status | show | hide | summon | trip | sleep | pet | feed | saver | coat <ginger|tuxedo|white|calico>
# saver starts the cat screensaver (~/.local/share/cat-screensaver) now.
#   cat.sh theme <auto|plain|christmas|newyear|lantern|dragonboat|midautumn|halloween|valentine>
#                                     the screensaver's theme; auto follows the holidays by date
#   cat.sh rest <off|30|60|120|180>   the screen-time break reminder (the giant cat), in minutes;
#                                     2 hours unless set
# Prints "on" or "off", the coat, the reminder, the theme and how full / happy it is
# ("on calico rest-120 theme-auto stats-70-60"; stats-x-x when it is hidden) after every action.
# Both are kept in ~/.config/omarchy/cat.json, which the cats read live.
QML="$HOME/.local/share/desktop-cat/shell.qml"
running() { pgrep -f -- "--path $QML" >/dev/null; }
ipc() { quickshell -p "$QML" ipc call cat "$@" >/dev/null 2>&1; }
COATFILE="$HOME/.config/omarchy/cat.json"
coat() { sed -n 's/.*"coat"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$COATFILE" 2>/dev/null | head -1 | grep -E '^(ginger|tuxedo|white|calico)$' || echo ginger; }
rest() {   # off, or the minutes (120 unless set)
  grep -qE '"restReminder"[[:space:]]*:[[:space:]]*false' "$COATFILE" 2>/dev/null && { echo off; return; }
  sed -n 's/.*"restMinutes"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' "$COATFILE" 2>/dev/null | head -1 | grep -E '^(30|60|120|180)$' || echo 120
}
THEMES="auto|plain|christmas|newyear|lantern|dragonboat|midautumn|halloween|valentine"
theme() { sed -n 's/.*"saverTheme"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$COATFILE" 2>/dev/null | head -1 | grep -E "^($THEMES)\$" || echo auto; }
save() {   # save <coat> <off|minutes> [<theme>]
  mkdir -p "$(dirname "$COATFILE")"
  local r=true m=$2; [[ $2 == off ]] && { r=false; m=$(rest_minutes); }
  printf '{\n  "coat": "%s",\n  "restReminder": %s,\n  "restMinutes": %s,\n  "saverTheme": "%s"\n}\n' "$1" "$r" "$m" "${3:-$(theme)}" > "$COATFILE.tmp" && mv "$COATFILE.tmp" "$COATFILE"
}
rest_minutes() { sed -n 's/.*"restMinutes"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' "$COATFILE" 2>/dev/null | head -1 | grep -E '^(30|60|120|180)$' || echo 120; }

case "${1:-status}" in
  status) ;;
  show)
    if ! running; then
      hyprctl eval "hl.exec_cmd(\"quickshell --no-duplicate --path $QML\")" >/dev/null 2>&1 \
        || setsid -f quickshell --no-duplicate --path "$QML" >/dev/null 2>&1
      for _ in $(seq 30); do running && break; sleep 0.1; done
    fi ;;
  hide) pkill -f -- "--path $QML"; for _ in $(seq 30); do running || break; sleep 0.1; done ;;
  summon) running && ipc summon ;;
  trip)   running && ipc trip ;;
  sleep)  running && ipc mode sleep ;;
  pet)    running && ipc pet ;;
  feed)   running && ipc feed ;;
  coat)
    case "${2:-}" in
      ginger|tuxedo|white|calico) save "$2" "$(rest)" ;;
      *) echo "coat: ginger, tuxedo, white or calico" >&2; exit 2 ;;
    esac ;;
  rest)
    case "${2:-}" in
      on) save "$(coat)" 120 ;;
      off|30|60|120|180) save "$(coat)" "$2" ;;
      *) echo "rest: off, 30, 60, 120 or 180 (minutes)" >&2; exit 2 ;;
    esac ;;
  theme)
    if [[ ${2:-} =~ ^($THEMES)$ ]]; then save "$(coat)" "$(rest)" "$2"
    else echo "theme: ${THEMES//|/, }" >&2; exit 2; fi ;;
  saver)  quickshell -p "$HOME/.local/share/cat-screensaver/shell.qml" ipc call catsaver start >/dev/null 2>&1 ;;
  *) echo "usage: cat.sh status|show|hide|summon|trip|sleep|pet|feed|saver|coat <name>|rest <off|30|60|120|180>|theme <name>" >&2; exit 2 ;;
esac
# how full and how happy it is (0-100), from the running cat
stats() { local s; s=$(running && quickshell -p "$QML" ipc call cat stats 2>/dev/null); [[ $s =~ ^[0-9]+\ [0-9]+$ ]] && echo "${s// /-}" || echo x-x; }
echo "$(running && echo on || echo off) $(coat) rest-$(rest) theme-$(theme) stats-$(stats)"
