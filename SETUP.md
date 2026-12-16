# Setting this up on a machine, for Claude

This file is written for Claude Code. The owner will say something like "read SETUP.md and set this
machine up": do all of it, in order, without asking him to tune anything by hand. Ask only where a
step says to. He reads Traditional Chinese: report to him in 繁體中文.

## 0. Is this the right kind of machine

Everything here except the Chrome extension is for **Omarchy** (Hyprland with the Omarchy shell).

```bash
command -v omarchy && omarchy version && hyprctl version | head -n1
```

If `omarchy` is missing, stop. On Windows or macOS only `chrome/cambridge-clean/` is of use: tell
him to load it in Chrome (step 6) and that the rest does not apply. Do not try to port the plugins.

## 1. Get the repo and run the installer

```bash
[ -d ~/Projects/omarchy-setup ] || git clone https://github.com/maomao404p001/omarchy-setup.git ~/Projects/omarchy-setup
cd ~/Projects/omarchy-setup && git pull --ff-only && ./install.sh
```

`install.sh` is safe to run again. It links each plugin into `~/.config/omarchy/plugins/`, links
`hypr/*.lua` into `~/.config/hypr/` and loads them from `hyprland.lua`, copies each plugin's
`defaults.json` to `~/.config/omarchy/<name>.json` where there is none, links `chrome/` to
`~/.config/omarchy/chrome`, and adds the Dictionary launcher entry. Read what it prints: every line
that starts with `for ` or `missing ` is something for the steps below.

If it stops on `missing gcc` (or `wayland-scanner`, `pkg-config`), that needs step 2 first.

## 2. Packages

These need `sudo`, so **ask him once**, with the whole list, before installing. Leave out what is
already there (`pacman -Q <name>`).

```bash
sudo pacman -S --needed base-devel wayland jq wtype wl-clipboard showmethekey gum python power-profiles-daemon
```

| Package | What stops working without it |
|---|---|
| `base-devel`, `wayland` | the installer itself (it builds a small helper) |
| `jq`, `wtype`, `wl-clipboard` | Super + Z, the big input box; Super + Shift + D |
| `showmethekey` | Super + Shift + K, the keycaps |
| `python`, `gum`, `power-profiles-daemon` | Coolant, the temperature on the bar |

Then run `./install.sh` again.

## 3. Things the installer only hints at: do them

**The big input box opens in Chinese only if Fcitx shares its state between windows.** Skip this if
the machine has no Fcitx (`command -v fcitx5-remote`) or the line is already there.

```bash
conf=~/.config/fcitx5/config
grep -q '^ShareInputState=All' "$conf" || {
  cp "$conf" "$conf.bak.$(date +%Y%m%d-%H%M%S)"
  systemctl --user stop omarchy-fcitx5.service
  if grep -q '^ShareInputState=' "$conf"; then sed -i 's/^ShareInputState=.*/ShareInputState=All/' "$conf"
  else sed -i '/^\[Behavior\]/a ShareInputState=All' "$conf"; fi
  systemctl --user start omarchy-fcitx5.service
}
grep '^ShareInputState' "$conf"
```

Fcitx rewrites its config when it stops, which is why it is stopped first. If the service has
another name on this machine (`systemctl --user list-units '*fcitx*'`), use that one.

**The bar layout.** The installer leaves an existing `~/.config/omarchy/shell.json` alone. This
repo's layout is the one he uses, so take it, keeping the old one beside it:

```bash
cfg=~/.config/omarchy/shell.json
cmp -s shell.json "$cfg" || { cp "$cfg" "$cfg.bak.$(date +%Y%m%d-%H%M%S)"; cp shell.json "$cfg"; }
```

The layout names widgets that may not exist on this machine (`omarchy.mv7plus` is for one
microphone, `superwhisper.panel` for an app). After copying, list what is missing and take those
entries out of this machine's `shell.json` (not the repo's):

```bash
jq -r '.. | objects | .id? // empty' ~/.config/omarchy/shell.json | sort -u | while read -r id; do
  omarchy plugin list | grep -q "^$id " || echo "not on this machine: $id"
done
```

## 4. Fit it to this machine

Values in the repo suit the laptop it was made on (1366x768, a 2014 dual-core). Set these for the
machine in front of you. None of them go into the repo.

**The dictionary window.** Take the screen's height from `hyprctl -j monitors` (the focused one).
If it is more than 800, write `~/.config/hypr/dict-local.lua` with a width of about 1000 and a
height of the screen's height minus 70, capped at 1100, then `hyprctl reload`:

```lua
return { size = { 1000, 1010 } }
```

**Coolant's limit.** `~/.config/omarchy/coolant.json` has `tempLimit` (°C, default 80). Read the
idle temperature a few times over a minute:

```bash
for z in /sys/class/thermal/thermal_zone*; do echo "$(cat $z/type) $(( $(cat $z/temp) / 1000 ))"; done
```

Leave 80 unless the machine idles above 65, in which case set `tempLimit` to idle + 20 (never over
95). The file is read live. Say what you chose and why.

**Big type.** `~/.config/omarchy/bigtype.json` has `fontSize` (52). On a screen taller than 1200
set it to 72.

Leave everything else as it comes.

## 5. Reload, and check that it took

```bash
hyprctl reload && hyprctl configerrors
omarchy restart shell
sleep 6
omarchy plugin list | grep jeffby8
omarchy menu keybindings --print | grep -E '^SUPER \+ (Z|N|U|Y) |^SUPER SHIFT \+ (D|H|K|V) '
for p in plugins/*/; do omarchy plugin validate "$p" || echo "INVALID $p"; done
journalctl --user --since "-30s" --no-pager | grep -iE 'jeffby8.*(error|TypeError|ReferenceError)'
```

`hyprctl configerrors` should print nothing, every `jeffby8.*` plugin should say `enabled`, the
keybindings line should list eight shortcuts (the descriptions come in the system's language), and
the journal line should print nothing. Then look at the bar: take a screenshot of the top of the screen
(`grim -g "0,0 <width>x34" /tmp/bar.png`) and read it. The workspace in use should show as a
coloured tab, and the temperature should be at the right.

Do **not** press his shortcuts for him to test them (no `wtype`, no summoning the big input box):
a box that takes the keyboard while he is typing swallows what he types. Ask him to try them.

## 6. What only he can do

Tell him these, as a short list, at the end:

1. **Chrome extension.** Chrome does not allow loading it from the command line. In
   `chrome://extensions`: turn on Developer mode, Load unpacked, pick
   `~/.config/omarchy/chrome/cambridge-clean`. After any later `git pull` that changes it, press
   its reload button there.
2. **Keycaps** ask for his password each time they are turned on (Super + Shift + K), and a shell
   restart turns them off.
3. Try: Super + Z, Super + Shift + D, Super + N, Super + Shift + H, and a click on the temperature.

## 7. Report

One short message: what was installed, what you set for this machine in step 4 and why, anything
that failed with the exact error, and the list from step 6. If a step was skipped, say which.

## Things that will trip you up

- **Plugin QML is cached.** A change to a `.qml` file shows only after `omarchy restart shell`.
  Scripts and the `.json` settings are read live.
- **Never edit under `/usr/share/omarchy/`.** To change a built-in widget, `omarchy plugin clone`.
- **The plugins are links into this repo**, so an edit under `~/.config/omarchy/plugins/jeffby8.*`
  is an edit to the repo. Machine-only values belong in `~/.config/omarchy/*.json` and
  `~/.config/hypr/dict-local.lua`.
- **Another Claude session may be working in this repo.** Commit only your own files, by path.
- Commit messages are `<type>: <description>`, with no attribution lines.
