-- The cats (cats/ in ~/Projects/omarchy-setup): a pixel cat that lives on the
-- desktop, and a screensaver in which a cat plays with a wind-up mouse. The
-- screensaver replaces Omarchy's own, which install.sh switches off.
local home = os.getenv("HOME")
o.launch_on_start("quickshell --no-duplicate --path " .. home .. "/.local/share/desktop-cat/shell.qml")
o.launch_on_start("quickshell --no-duplicate --path " .. home .. "/.local/share/cat-screensaver/shell.qml")
