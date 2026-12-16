#!/bin/bash
# Puts this repo's Omarchy customizations in place on this machine: links each
# plugin into ~/.config/omarchy/plugins, builds what needs building, enables
# the plugins, and installs shell.json (the bar layout) if there is none yet.
# Safe to run again after a pull.
set -euo pipefail

repo="$(cd "$(dirname "$0")" && pwd)"
config="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
mkdir -p "$config/plugins"

for tool in gcc wayland-scanner pkg-config; do
  command -v "$tool" >/dev/null || { echo "missing $tool: sudo pacman -S --needed base-devel wayland" >&2; exit 1; }
done

for plugin in "$repo"/plugins/*/; do
  id="$(basename "$plugin")"
  target="$config/plugins/$id"
  if [[ -e $target && ! -L $target ]]; then
    backup="$target.backup-$(date +%Y%m%d-%H%M%S)"
    echo "$id: keeping the existing folder as $backup"
    mv "$target" "$backup"
  fi
  ln -sfn "${plugin%/}" "$target"
  [[ -x $plugin/helper/build.sh ]] && "$plugin/helper/build.sh"
  # A plugin's look is tuned in ~/.config/omarchy/<name>.json, read live;
  # start it from the plugin's defaults.json where there is none yet.
  settings="$config/${id#*.}.json"
  [[ -f $plugin/defaults.json && ! -e $settings ]] && cp "$plugin/defaults.json" "$settings"
  omarchy plugin validate "${plugin%/}"
  omarchy plugin enable "$id" || echo "$id: enable it by hand with: omarchy plugin enable $id"
done

# Hyprland additions: each file in hypr/ is linked beside the user's own and
# loaded from the end of hyprland.lua.
hypr="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
for module in "$repo"/hypr/*.lua; do
  name="$(basename "$module" .lua)"
  ln -sfn "$module" "$hypr/$name.lua"
  grep -q "require(\"hypr.$name\")" "$hypr/hyprland.lua" || printf '\n-- From ~/Projects/omarchy-setup.\nrequire("hypr.%s")\n' "$name" >> "$hypr/hyprland.lua"
done
# Omarchy's own hooks: a low battery, and a look over all this after an update.
for hook in "$repo"/hooks/*; do
  omarchy hook install "$(basename "$hook")" "$hook" >/dev/null || echo "hook not installed: $(basename "$hook")"
done

# What hypr/screens.lua runs when a monitor comes or goes.
mkdir -p "$HOME/.local/bin"
ln -sfn "$repo/bin/screen-profile" "$HOME/.local/bin/screen-profile"
# Claude Code sessions on my other machines, from this one (bin/far).
ln -sfn "$repo/bin/far" "$HOME/.local/bin/far"
hyprctl reload >/dev/null 2>&1 || true

# The cats: the desktop cat and the cat screensaver live in ~/.local/share
# (hypr/cats.lua starts them); the screensaver stands in for Omarchy's own.
mkdir -p "$HOME/.local/share"
for cat in "$repo"/cats/*/; do
  name="$(basename "$cat")"
  target="$HOME/.local/share/$name"
  if [[ -e $target && ! -L $target ]]; then
    echo "$name: keeping the existing folder as $target.backup-$(date +%Y%m%d-%H%M%S)"
    mv "$target" "$target.backup-$(date +%Y%m%d-%H%M%S)"
  fi
  ln -sfn "${cat%/}" "$target"
done
omarchy-toggle screensaver-off on
# The cats' settings: coat, break reminder, screensaver theme; the bar's cat card changes them.
[[ -e $config/cat.json ]] || printf '{\n  "coat": "ginger",\n  "restReminder": true,\n  "restMinutes": 120,\n  "saverTheme": "auto"\n}\n' > "$config/cat.json"

# Chrome additions: the dictionary lookup and the extension it shows through.
ln -sfn "$repo/chrome" "$config/chrome"
mkdir -p "$HOME/.local/share/applications"
ln -sfn "$repo/chrome/Dictionary.desktop" "$HOME/.local/share/applications/Dictionary.desktop"
echo "for Super + Shift + D (dictionary) without ads: in chrome://extensions turn on Developer mode, Load unpacked, pick $config/chrome/cambridge-clean"
command -v showmethekey-cli >/dev/null || echo "for Super + Shift + K (keycaps): sudo pacman -S showmethekey"
for tool in jq wtype wl-copy fcitx5-remote; do
  command -v "$tool" >/dev/null || echo "for Super + Z (big type): missing $tool"
done
grep -q '^ShareInputState=All' "${XDG_CONFIG_HOME:-$HOME/.config}/fcitx5/config" 2>/dev/null \
  || echo "for Super + Z (big type) to open in Chinese: stop Fcitx, add ShareInputState=All under [Behavior] in ~/.config/fcitx5/config, start it again"

# Coding agents run in a slice of their own that yields the CPU to the apps
# being used, and new shells start claude in it.
mkdir -p "$HOME/.config/systemd/user"
ln -sfn "$repo/systemd/app-agents.slice" "$HOME/.config/systemd/user/app-agents.slice"
systemctl --user daemon-reload || true
grep -q "agents-low-priority.sh" "$HOME/.bashrc" || printf '\n# Claude Code yields the CPU to what is being used (from %s).\n[[ -r %s/bash/agents-low-priority.sh ]] && source %s/bash/agents-low-priority.sh\n' "$repo" "$repo" "$repo" >> "$HOME/.bashrc"

if [[ ! -e $config/shell.json ]]; then
  cp "$repo/shell.json" "$config/shell.json"
  echo "installed shell.json"
elif ! cmp -s "$repo/shell.json" "$config/shell.json"; then
  echo "shell.json here differs from the repo's; left alone. To take the repo's: cp '$repo/shell.json' '$config/shell.json'"
fi

echo "done"
