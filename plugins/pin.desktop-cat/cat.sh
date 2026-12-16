#!/bin/bash
# Bar control for the desktop cat (~/.local/share/desktop-cat).
#   cat.sh status | show | hide | summon | trip | sleep | pet | saver | coat <ginger|tuxedo|white|calico>
# saver starts the cat screensaver (~/.local/share/cat-screensaver) now.
# Prints "on" or "off" and the coat ("on calico") after every action.
# The coat is kept in ~/.config/omarchy/cat.json, which both cats read live.
QML="$HOME/.local/share/desktop-cat/shell.qml"
running() { pgrep -f -- "--path $QML" >/dev/null; }
ipc() { quickshell -p "$QML" ipc call cat "$@" >/dev/null 2>&1; }
COATFILE="$HOME/.config/omarchy/cat.json"
coat() { sed -n 's/.*"coat"[[:space:]]*:[[:space:]]*"\([a-z]*\)".*/\1/p' "$COATFILE" 2>/dev/null | head -1 | grep -E '^(ginger|tuxedo|white|calico)$' || echo ginger; }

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
  coat)
    case "${2:-}" in
      ginger|tuxedo|white|calico)
        mkdir -p "$(dirname "$COATFILE")"
        printf '{\n  "coat": "%s"\n}\n' "$2" > "$COATFILE.tmp" && mv "$COATFILE.tmp" "$COATFILE" ;;
      *) echo "coat: ginger, tuxedo, white or calico" >&2; exit 2 ;;
    esac ;;
  saver)  quickshell -p "$HOME/.local/share/cat-screensaver/shell.qml" ipc call catsaver start >/dev/null 2>&1 ;;
  *) echo "usage: cat.sh status|show|hide|summon|trip|sleep|pet|saver|coat <name>" >&2; exit 2 ;;
esac
echo "$(running && echo on || echo off) $(coat)"
