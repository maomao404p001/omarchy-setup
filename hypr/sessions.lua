-- Super + U: every Claude Code session open, on any workspace, each in its
-- window's colour, to pick one and go to it. The list is the window-titles
-- plugin's.
o.bind("SUPER + U", "Claude 對話清單", "omarchy-shell window-titles sessions")

-- Super + Shift + U: the answer in the focused window has been read. An
-- answer stays unread until this, a click on its label's badge, the list's
-- Ctrl + R, or the next thing said to the session.
o.bind("SUPER + SHIFT + U", "Claude 回覆標為已讀", "omarchy-shell window-titles read")

-- Super + W closes a window, as ever. On a window holding a Claude Code
-- session kept in tmux, closing only the window would leave the session
-- running unseen, so the plugin asks first: Enter ends the session, B closes
-- only the window. Should the helper be missing, the window is closed.
o.rebind("SUPER + W", "Close window", function()
  local window = hl.get_active_window()
  if not window then
    return
  end
  local address = tostring(window.address)
  if not address:match("^0x") then
    address = "0x" .. address
  end
  hl.exec_cmd(string.format(
    [[sh -c '"$HOME/.config/omarchy/plugins/jeffby8.window-titles/helper/sessions" close %s || hyprctl dispatch "hl.dsp.window.close({ window = \"address:%s\" })"']],
    address, address))
end)

-- Room between the bar and the windows' top edges: the plugin's labels sit
-- there, above each window, rather than over its top (a browser's tabs).
hl.config({
  general = {
    gaps_out = { top = 44, right = 10, bottom = 10, left = 10 },
  },
})
