#!/bin/bash
# Bar control for the desktop cat (~/.local/share/desktop-cat).
#   cat.sh status | show | hide | summon | trip | sleep | pet | saver
# saver starts the cat screensaver (~/.local/share/cat-screensaver) now.
# Prints "on" or "off" after every action.
QML="$HOME/.local/share/desktop-cat/shell.qml"
running() { pgrep -f -- "--path $QML" >/dev/null; }
ipc() { quickshell -p "$QML" ipc call cat "$@" >/dev/null 2>&1; }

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
  saver)  quickshell -p "$HOME/.local/share/cat-screensaver/shell.qml" ipc call catsaver start >/dev/null 2>&1 ;;
  *) echo "usage: cat.sh status|show|hide|summon|trip|sleep|pet|saver" >&2; exit 2 ;;
esac
running && echo on || echo off
