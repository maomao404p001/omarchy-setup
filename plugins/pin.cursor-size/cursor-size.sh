#!/usr/bin/env bash
set -euo pipefail

size_file="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/breeze-cursor-size"
if [[ ${1-} == get ]]; then
  cat -- "$size_file"
  exit
fi

size=${1-}
[[ "$size" =~ ^[1-9][0-9]{1,2}$ ]] || exit 2
(( size >= 32 && size <= 300 && size % 4 == 0 )) || exit 2

exec 9>>"$size_file.lock"
flock 9
theme_dir="${XDG_DATA_HOME:-$HOME/.local/share}/icons/Breeze-Snow-HD/cursors"
python "$(dirname -- "${BASH_SOURCE[0]}")/resize-cursors.py" "$theme_dir" "$size"
previous=$(cat -- "$size_file")
staged=$(mktemp "$size_file.XXXXXX")
trap 'rm -f -- "$staged"' EXIT
printf '%s\n' "$size" > "$staged"

apply_hyprland() {
  [[ $(hyprctl setcursor Breeze-Snow-HD "$1") == ok ]]
}

if ! apply_hyprland "$size"; then
  exit 1
fi
if ! gsettings set org.gnome.desktop.interface cursor-size "$size" ||
   ! mv -f -- "$staged" "$size_file"; then
  apply_hyprland "$previous"
  gsettings set org.gnome.desktop.interface cursor-size "$previous"
  exit 1
fi

printf '%s\n' "$size"
