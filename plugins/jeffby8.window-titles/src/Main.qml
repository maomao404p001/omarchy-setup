import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "TitlesModel.js" as TitlesModel
import "Unread.js" as Unread

// A label on the top edge of every window on show, with the window's title.
// Hyprland draws no title bars and the terminal has no tabs, so a window is
// otherwise told from its neighbours only by what is in it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // Turned off and on with `omarchy-shell window-titles toggle`.
  property bool titlesShown: true

  // Every window on a workspace some monitor shows, by address.
  readonly property var windows: {
    var shownWorkspaces = {}
    var monitors = Hyprland.monitors.values
    for (var m = 0; m < monitors.length; m++) {
      if (monitors[m].activeWorkspace) shownWorkspaces[monitors[m].activeWorkspace.id] = true
    }
    var found = {}
    // Each workspace's windows, to number them as they lie: left to right,
    // then top to bottom. One scrolled off the screen still counts.
    var rows = {}
    var floats = {}
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      var ipc = toplevel.lastIpcObject
      if (!toplevel.workspace || !shownWorkspaces[toplevel.workspace.id]) continue
      // Hyprland's lists arrive as Qt lists, which Array.isArray does not know.
      if (!ipc || !ipc.at || !ipc.size || !(ipc.at.length >= 2) || !(ipc.size.length >= 2)) continue
      var address = String(toplevel.address || "")
      var title = String(toplevel.title || "")
      var place = { x: Number(ipc.at[0]), y: Number(ipc.at[1]), width: Number(ipc.size[0]), height: Number(ipc.size[1]) }
      if (!address || !(place.width > 0 && place.height > 0)) continue
      // The screen the window's workspace is on. A window scrolled off the
      // side of its workspace lies, by its place alone, over the next
      // screen, whose workspace it is not on: by this its label stays home.
      var monitor = toplevel.workspace.monitor
      found[address] = {
        monitor: monitor ? String(monitor.name || "") : "",
        monitorX: monitor ? Number(monitor.x) || 0 : 0,
        title: root.names[address] || TitlesModel.clean(title),
        busy: root.busyAt(address, title),
        focused: !!toplevel.activated,
        hue: root.hueOf(root.slots[address]),
        index: 1,
        total: 1,
        done: Unread.atOf(root.unread, root.sessionOf(address), address) > 0,
        floating: !!ipc.floating,
        pinned: TitlesModel.hasTag(ipc.tags, "pinned-left"),
        covered: false,
        x: place.x, y: place.y, width: place.width, height: place.height
      }
      // A floating window lies over the tiled ones rather than among them: it
      // is not numbered with them, and what it hides has no label.
      var workspace = toplevel.workspace.id
      if (found[address].floating) {
        if (!floats[workspace]) floats[workspace] = []
        floats[workspace].push(address)
        found[address].total = 0
        continue
      }
      if (!rows[workspace]) rows[workspace] = []
      rows[workspace].push(address)
    }
    for (var id in rows) {
      var row = rows[id]
      row.sort(function(left, right) {
        var a = found[left], b = found[right]
        if (a.x !== b.x) return a.x - b.x
        if (a.y !== b.y) return a.y - b.y
        return left < right ? -1 : 1
      })
      var over = floats[id] || []
      for (var n = 0; n < row.length; n++) {
        var tile = found[row[n]]
        tile.index = n + 1
        tile.total = row.length
        var centerX = tile.x + tile.width / 2
        var centerY = tile.y + tile.height / 2
        for (var f = 0; f < over.length; f++) {
          var top = found[over[f]]
          var under = centerX >= top.x && centerX <= top.x + top.width && centerY >= top.y && centerY <= top.y + top.height
          // Scrolled off past a window pinned to the left edge: its label
          // would be drawn at that edge, on the pinned window's own.
          // That edge is the window's own screen's, not the desktop's.
          var behind = centerX < top.x && top.x - top.monitorX < 40
          if (under || behind) tile.covered = true
        }
      }
    }
    return found
  }

  // Each window keeps a colour of its own for as long as it lives: the slot
  // it was given when first seen, the lowest one free, so the few windows
  // open at once are as far apart in colour as can be.
  property var slots: ({})

  // Slots step round the colour wheel by the golden angle, which keeps any
  // run of them well apart.
  function hueOf(slot) {
    return slot === undefined ? 0.55 : ((slot * 137.508 + 200) % 360) / 360
  }

  function syncSlots() {
    var toplevels = Hyprland.toplevels.values
    var next = {}
    var taken = {}
    var changed = false
    for (var i = 0; i < toplevels.length; i++) {
      var address = String(toplevels[i].address || "")
      if (address && root.slots[address] !== undefined) {
        next[address] = root.slots[address]
        taken[next[address]] = true
      }
    }
    for (var j = 0; j < toplevels.length; j++) {
      var fresh = String(toplevels[j].address || "")
      if (!fresh || next[fresh] !== undefined) continue
      var slot = 0
      while (taken[slot]) slot++
      next[fresh] = slot
      taken[slot] = true
      changed = true
    }
    if (changed || Object.keys(next).length !== Object.keys(root.slots).length) root.slots = next
    root.paintBorders()
  }

  // The focused window's border takes the window's own colour, so the glow
  // round the window in use matches the label under it. Each window is told
  // once; Hyprland keeps the colour for as long as the window lives.
  property var painted: ({})
  function borderHex(slot) {
    var tint = Qt.hsla(root.hueOf(slot), 0.7, 0.66, 1)
    function pair(part) {
      var text = Math.round(Math.max(0, Math.min(1, part)) * 255).toString(16)
      return text.length < 2 ? "0" + text : text
    }
    return pair(tint.r) + pair(tint.g) + pair(tint.b)
  }
  function paintBorders() {
    var next = {}
    for (var address in root.slots) {
      var hex = root.borderHex(root.slots[address])
      next[address] = hex
      if (root.painted[address] === hex) continue
      if (!/^(0x)?[0-9a-fA-F]+$/.test(address)) continue
      var target = address.indexOf("0x") === 0 ? address : "0x" + address
      Quickshell.execDetached(["hyprctl", "dispatch",
        "hl.dsp.window.set_prop({window='address:" + target + "', prop='active_border_color', value='rgb(" + hex + ")'})"])
    }
    root.painted = next
  }

  Connections {
    target: Hyprland.toplevels
    function onValuesChanged() { root.syncSlots() }
  }

  // Which answers have not been read (Unread.js). Every turn that ends
  // leaves its session unread, with a window or without, looked at or not:
  // it is read when marked so (the list's Ctrl + R and button, a click on a
  // label's badge, Super + Shift + U) or when the next thing is said to it.
  // The list, the labels and the bar all go by this. Kept in a file, so a
  // shell started again knows them still. Session to when its turn ended, so
  // the list can set the answers waiting in the order they came.
  property var unread: ({})
  // Session to when it was first seen at work.
  property var working: ({})
  // A turn shorter than this is not worth a notification.
  readonly property int worthTelling: 8000
  // The helper has said which sessions there are: until then none is missed.
  property bool knownRead: false
  FileView {
    id: unreadFile
    path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy-setup/session-unread.json"
    printErrors: false
    onLoaded: {
      try {
        var kept = JSON.parse(text())
        if (!kept || typeof kept !== "object") return
        // What has ended since the shell started stands over what was kept.
        var next = {}
        for (var key in kept) if (Number(kept[key]) > 0) next[key] = Number(kept[key])
        for (var fresh in root.unread) next[fresh] = root.unread[fresh]
        root.unread = next
      } catch (error) {}
    }
  }
  // Every session the helper knows to be alive, with a window or without. A
  // window closed on a session kept in tmux is gone from the windows at
  // once, and the session is listed as in the background only at the next
  // reading: by this it is not missed in between.
  function knownSessions() {
    var found = []
    var open = root.known.open || {}
    for (var key in open) if (open[key] && open[key].id) found.push({ id: String(open[key].id), address: "" })
    var closed = root.known.closed || []
    for (var i = 0; i < closed.length; i++) if (closed[i].id && (closed[i].alive || closed[i].asleep)) found.push({ id: String(closed[i].id), address: "" })
    return found
  }
  function setUnread(next) {
    if (JSON.stringify(next) === JSON.stringify(root.unread)) return
    root.unread = next
    unreadFile.setText(JSON.stringify(next) + "\n")
    if (root.sessionsShown) root.takeSessions()
  }
  function markRead(session) {
    if (!session) return
    root.setUnread(Unread.without(root.unread, { id: String(session.id || ""), address: String(session.address || "") }))
  }
  // A window's session, by the window's address with 0x or without.
  function markWindowRead(address) {
    var plain = String(address || "").replace(/^0x/, "")
    if (plain === "") return
    root.markRead({ id: root.sessionOf(plain), address: plain })
  }
  function markFocusedRead() {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].activated) { root.markWindowRead(String(toplevels[i].address || "")); return true }
    }
    return false
  }

  // Whether the session in a window is at work or waiting. A session says so
  // with a mark in its window's title; one running in the background, shown
  // through `claude attach`, leaves the title alone, and is asked through the
  // record Claude Code keeps of it instead.
  property var recordStates: ({})
  // The list, while it is up, follows a session starting or finishing at once.
  // A session starting or stopping work: what it said is read at once, not
  // at the next round, for whoever is looking on.
  onRecordStatesChanged: if (root.sessionsShown) { root.takeSessions(); readSoon.restart() }
  function stateOf(address) {
    var entry = root.entryOf(address)
    return entry && entry.record ? (root.recordStates[entry.record] || "") : ""
  }
  function busyAt(address, title) {
    return TitlesModel.isBusy(title) || root.stateOf(address) === "busy"
  }
  function idleAt(address, title) {
    return TitlesModel.isIdle(title) || root.stateOf(address) === "idle"
  }

  // The records to watch: kept the same list while the same sessions are
  // open, so a watcher lives as long as its session's window.
  property var records: []
  onKnownChanged: {
    var open = root.known.open || {}
    var next = []
    for (var key in open) {
      var record = String(open[key].record || "")
      if (/^\/[^\n]*\/sessions\/\d+\.json$/.test(record) && next.indexOf(record) < 0) next.push(record)
    }
    next.sort()
    if (next.join("\n") !== root.records.join("\n")) root.records = next
  }

  Variants {
    id: recordWatchers
    model: root.records

    delegate: Component {
      FileView {
        id: record
        required property var modelData

        path: modelData
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
          var state = ""
          try { state = JSON.parse(text()).status === "busy" ? "busy" : "idle" } catch (error) {}
          if (root.recordStates[record.path] === state) return
          var next = Object.assign({}, root.recordStates)
          next[record.path] = state
          root.recordStates = next
        }
      }
    }
  }

  // Whether a session is the one looked at now: with the list up, the one
  // chosen in it; otherwise the window in use. A turn that ends on it is
  // read already (Unread.js).
  function lookedAt(one) {
    if (!root.sessionsShown || (root.sessionsWindowed && !root.sessionsInUse)) return !!one.focused
    var chosen = sessionsLoader.item ? sessionsLoader.item.session : null
    if (!chosen || chosen.closed) return false
    return (!!one.id && String(chosen.id || "") === String(one.id)) || (!!one.address && String(chosen.address || "") === String(one.address))
  }
  function watchSessions() {
    var open = root.readSessions().filter(function(one) { return !one.closed })
    var next = Unread.step(root.working, root.unread, open, Date.now(), root.lookedAt)
    // A notification only for a window not being looked at, after a turn
    // long enough to have been turned away from.
    for (var i = 0; i < next.came.length; i++) {
      var one = next.came[i].one
      if (one.address && !one.focused && next.came[i].worked >= root.worthTelling) root.tell(one.address, one.title, one.workspace || 0)
    }
    var stillWorking = next.working
    root.working = stillWorking
    root.setUnread(root.knownRead ? Unread.prune(next.unread, open.concat(root.knownSessions())) : next.unread)
    // Several at work at once, and now the last of them has stopped: said
    // once, whichever window is looked at, so the round can be gone over.
    var atWork = Object.keys(stillWorking).length
    if (atWork > 0) root.mostAtWork = Math.max(root.mostAtWork, atWork)
    else {
      if (root.mostAtWork >= 2 && !root.sessionsShown)
        Quickshell.execDetached(["omarchy-notification-send", "-g", "\u2713", "\u5168\u90e8\u8dd1\u5b8c\u4e86",
          "\u525b\u624d\u540c\u6642\u5728\u8dd1\u7684 " + root.mostAtWork + " \u500b\u5c0d\u8a71\u90fd\u505c\u4e86\u3002Super + U \u770b\u7d50\u679c\u3002"])
      root.mostAtWork = 0
    }
  }
  property int mostAtWork: 0

  function tell(address, title, workspace) {
    if (!/^(0x)?[0-9a-fA-F]+$/.test(address)) return
    var target = address.indexOf("0x") === 0 ? address : "0x" + address
    Quickshell.execDetached(["omarchy-notification-send", "-g", "\u2713",
      "Claude \u505a\u5b8c\u4e86", title + (workspace > 0 ? "  \u00b7  \u5de5\u4f5c\u5340 " + workspace : ""),
      "--exec", "hyprctl", "dispatch", "hl.dsp.focus({ window = 'address:" + target + "' })"])
  }

  Timer {
    interval: 1000; running: true; repeat: true
    onTriggered: {
      // A record replaced rather than rewritten can slip past its watcher.
      var watchers = recordWatchers.instances
      for (var i = 0; i < watchers.length; i++) watchers[i].reload()
      root.watchSessions()
    }
  }

  // The list of every session, opened with `omarchy-shell window-titles
  // sessions`. Read afresh each time it opens.
  // What Claude Code's own files say, read by the helper: which session each
  // window holds, the names given by hand, and the sessions closed lately.
  // { open: { address: { id, name } }, closed: [ { id, title, name, cwd, ago } ] }
  property var known: ({ open: ({}), closed: [] })
  readonly property string helper: Qt.resolvedUrl("../helper/sessions").toString().replace("file://", "")
  // Open the list once the helper has answered.
  property bool showWhenRead: false

  // A window's name given by hand, kept by its session so it outlasts the
  // window. Before the helper has matched a window to its session, by address.
  property var unmatched: ({})
  readonly property var names: {
    var found = {}
    for (var address in root.unmatched) found[address] = root.unmatched[address]
    var open = root.known.open || {}
    for (var key in open) {
      var plain = key.indexOf("0x") === 0 ? key.slice(2) : key
      if (open[key].name) { found[key] = open[key].name; found[plain] = open[key].name }
    }
    return found
  }

  function sessionOf(address) {
    var open = root.known.open || {}
    var entry = open[address] || open["0x" + address]
    return entry ? entry.id : ""
  }

  function rename(session, name) {
    if (session.id) {
      Quickshell.execDetached([root.helper, "name", session.id, name])
    } else if (session.address) {
      var next = {}
      for (var key in root.unmatched) next[key] = root.unmatched[key]
      if (name) next[session.address] = name
      else delete next[session.address]
      root.unmatched = next
    }
    readSoon.restart()
  }

  Process {
    id: lister
    command: [root.helper, "list"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var parsed = JSON.parse(text)
          if (parsed && parsed.open && parsed.closed) { root.known = parsed; root.knownRead = true }
        } catch (error) {}
        if (root.sessionsShown || root.showWhenRead) root.takeSessions()
        if (root.showWhenRead) { root.showWhenRead = false; root.sessionsShown = true }
      }
    }
  }
  function readKnown() { if (!lister.running) lister.running = true }
  Timer { id: readSoon; interval: 250; onTriggered: root.readKnown() }
  // While the list is open it is kept up to date.
  // Not while something is being typed there: reading them is work enough
  // on a slow machine to be felt in the typing.
  // The session on show at work in a window of its own: its answer comes
  // on record a piece at a time, and is read for each second.
  Timer { id: readOften; interval: sessionsLoader.item && sessionsLoader.item.quick ? 1000 : 3000; running: root.sessionsShown; repeat: true; onTriggered: root.readKnown() }
  // A session started in a window is known a little after the window opens.
  Timer { interval: 20000; running: true; repeat: true; onTriggered: root.readKnown() }

  property bool sessionsShown: false
  // The list is a window of the workspace's own (Ctrl + K, Up, in it): it
  // stays up while other windows are gone to, and is looked at only while
  // it is the window in use.
  readonly property bool sessionsWindowed: !!sessionsLoader.item && sessionsLoader.item.windowed
  readonly property bool sessionsInUse: !!sessionsLoader.item && sessionsLoader.item.inUse
  property var sessionList: []
  // Read again and found the same, the list is left as it is: taken anew it
  // would have every row and the answer on show laid out again, every few
  // seconds, under whoever is typing.
  property string sessionsAsRead: ""
  // For the bar: how many have finished and not been read, how many are at work.
  readonly property var tally: {
    var read = root.readSessions()
    var finished = 0, working = 0
    for (var i = 0; i < read.length; i++) {
      if (read[i].closed) continue
      if (read[i].busy) working++
      else if (read[i].done) finished++
    }
    return { finished: finished, working: working }
  }
  function takeSessions() {
    var read = root.readSessions()
    var asRead = JSON.stringify(read)
    if (asRead === root.sessionsAsRead) return
    root.sessionsAsRead = asRead
    root.sessionList = read
  }

  function entryOf(address) {
    var open = root.known.open || {}
    return open[address] || open["0x" + address] || null
  }
  function shortFolder(folder) {
    var home = Quickshell.env("HOME") || ""
    folder = String(folder || "")
    return home && folder.indexOf(home) === 0 ? "~" + folder.slice(home.length) : folder
  }
  // An open session's folder and how long it has been open.
  function detailOf(address) {
    var entry = root.entryOf(address)
    if (!entry) return ""
    var text = entry.cwd ? "  ·  " + root.shortFolder(entry.cwd) : ""
    if (entry.age > 0) text += "  ·  開了 " + root.agoText(entry.age).replace(" 前", "").replace("前", "")
    return text
  }
  // The tmux session a window's session is kept in, if it is.
  function tmuxOf(address) {
    var entry = root.entryOf(address)
    return entry && entry.tmux ? String(entry.tmux) : ""
  }
  function staleOf(address) {
    var entry = root.entryOf(address)
    return !!(entry && entry.stale)
  }
  function replyOf(address) {
    var entry = root.entryOf(address)
    return entry && entry.reply ? String(entry.reply) : ""
  }
  function lastOf(address) {
    var entry = root.entryOf(address)
    return entry && entry.last ? String(entry.last).replace(/\s+/g, " ") : ""
  }

  function agoText(seconds) {
    if (seconds < 3600) return Math.max(1, Math.round(seconds / 60)) + " 分鐘前"
    if (seconds < 86400) return Math.round(seconds / 3600) + " 小時前"
    return Math.round(seconds / 86400) + " 天前"
  }

  // The sessions open, by workspace, then the ones closed lately, newest
  // first. The list sets them in its own order, as an inbox does.
  function readSessions() {
    var toplevels = Hyprland.toplevels.values
    var found = []
    var gone = root.gone
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      var address = String(toplevel.address || "")
      var title = String(toplevel.title || "")
      var busy = root.busyAt(address, title)
      // A session is known by the mark it puts in its window's title, or by
      // the helper having found one there: a window attached to a session in
      // the background carries no mark.
      if (!address || !(busy || TitlesModel.isIdle(title) || root.sessionOf(address))) continue
      if (gone[address] || gone[root.sessionOf(address)]) continue
      var workspace = toplevel.workspace ? toplevel.workspace.id : 0
      if (!(workspace > 0)) continue
      found.push({
        closed: false,
        address: address,
        id: root.sessionOf(address),
        title: root.names[address] || TitlesModel.clean(title),
        named: !!root.names[address],
        where: "工作區 " + workspace + root.detailOf(address),
        last: root.lastOf(address),
        reply: root.replyOf(address),
        stale: root.staleOf(address),
        tmux: root.tmuxOf(address),
        workspace: workspace,
        busy: busy,
        done: Unread.atOf(root.unread, root.sessionOf(address), address) > 0,
        doneAt: Unread.atOf(root.unread, root.sessionOf(address), address),
        hue: root.hueOf(root.slots[address]),
        focused: !!toplevel.activated
      })
    }
    found.sort(function(a, b) { return a.workspace - b.workspace || (a.address < b.address ? -1 : 1) })
    var closed = root.known.closed || []
    for (var c = 0; c < closed.length; c++) {
      var past = closed[c]
      if (gone[past.id] && (past.alive || past.asleep)) continue
      var folder = root.shortFolder(past.cwd)
      // One kept in tmux whose window has gone is still running: it is said
      // things to all the same, and going to it opens a window on it.
      if (past.alive) {
        var pane = String(past.pane || "")
        found.push({
          closed: false,
          kept: true,
          address: "",
          tmux: String(past.tmux || ""),
          id: past.id,
          // One on another machine (bin/far) is said so, ahead of its
          // folder there; it has no folder here to branch off in.
          machine: String(past.machine || ""),
          cwd: past.machine ? "" : String(past.cwd || ""),
          title: past.name || past.title,
          named: !!past.name,
          where: past.machine ? past.machine + "  ·  " + String(past.cwd || "").replace(/^\/home\/[^\/]+/, "~") : folder + "  ·  沒有視窗，在背景",
          last: String(past.last || ""),
          reply: String(past.reply || ""),
          stale: !!past.stale,
          busy: TitlesModel.isBusy(pane) || String(past.status || "") === "busy",
          done: Unread.atOf(root.unread, past.id, "") > 0,
          doneAt: Unread.atOf(root.unread, past.id, ""),
          hue: 0,
          focused: false
        })
        continue
      }
      // One put to rest for want of memory is a session like any other
      // here: said something, it starts again where it was.
      if (past.asleep) {
        found.push({
          closed: false,
          kept: true,
          asleep: true,
          address: "",
          tmux: "",
          id: past.id,
          cwd: String(past.cwd || ""),
          title: past.name || past.title,
          named: !!past.name,
          where: folder + "  ·  沒有視窗，在背景",
          last: String(past.last || ""),
          reply: String(past.reply || ""),
          stale: !!past.stale,
          busy: false,
          done: Unread.atOf(root.unread, past.id, "") > 0,
          doneAt: Unread.atOf(root.unread, past.id, ""),
          hue: 0,
          focused: false
        })
        continue
      }
      found.push({
        closed: true,
        address: "",
        id: past.id,
        cwd: String(past.cwd || ""),
        title: past.name || past.title,
        named: !!past.name,
        where: folder + "  ·  " + root.agoText(Number(past.ago) || 0),
        last: past.name ? String(past.title || "") : "",
        busy: false,
        done: false,
        hue: 0,
        focused: false
      })
    }
    return found
  }

  // Says something to an open session, as if typed in its window and Enter
  // pressed. The list stays up but lets go of the keyboard meanwhile: the
  // helper needs the session's window to hold it for a moment.
  property var toSay: null
  property bool yielding: false
  property real yieldedAt: 0
  onYieldingChanged: if (!yielding) yieldedAt = Date.now()
  function say(session, text) {
    if (session.closed || !text) return
    // Answering it is having read it.
    root.markRead(session)
    // One at rest is started again with it.
    if (session.asleep) {
      Quickshell.execDetached([root.helper, "wake", session.id, text])
      startedRead.count = 0
      startedRead.restart()
      return
    }
    // One in tmux is handed the text there, and the list keeps the keyboard.
    if (session.tmux) {
      root.toSay = { address: "-", text: text, tmux: session.tmux }
      sayNow.restart()
      return
    }
    if (!/^(0x)?[0-9a-fA-F]+$/.test(session.address)) return
    root.toSay = { address: session.address.indexOf("0x") === 0 ? session.address : "0x" + session.address, text: text, tmux: "" }
    root.yielding = true
    sayNow.restart()
  }
  Timer {
    id: sayNow
    interval: 120
    onTriggered: {
      if (!root.toSay || sender.running) return
      sender.command = [root.helper, "send", root.toSay.address, root.toSay.text, root.toSay.tmux || ""]
      root.toSay = null
      sender.running = true
      saidIt.restart()
    }
  }
  // The keyboard comes back to the list as soon as the helper is done, and
  // the session is read again for what it makes of what was said.
  Process {
    id: sender
    onExited: { saidIt.stop(); root.yielding = false; readAfterSaid.restart() }
  }
  // Should the helper hang.
  Timer { id: saidIt; interval: 4000; onTriggered: root.yielding = false }
  Timer { id: readAfterSaid; interval: 700; onTriggered: root.readKnown() }

  // Closes an open session's window. The session is saved as it goes, and
  // turns up among the closed ones.
  // Its answer was marked read in the list.
  function looked(session) { root.markRead(session) }

  // Starts a session from the list. With something to ask, it runs in tmux
  // with no window and is asked that at once: it turns up in the list a few
  // seconds on, once Claude Code has made its record. With nothing to ask,
  // a terminal window is opened on a new one.
  function startSession(text) {
    if (!text && !root.sessionsWindowed) root.sessionsShown = false
    Quickshell.execDetached([root.helper, "new", text])
    startedRead.count = 0
    startedRead.restart()
  }
  // Starts a session that begins with all of another's conversation (Ctrl +
  // K, F in the list), the other left as it is. As above: asked something,
  // it runs with no window; with nothing to ask, in a window of its own.
  function forkSession(from, name, text) {
    if (!from || !from.id) return
    if (!text && !root.sessionsWindowed) root.sessionsShown = false
    Quickshell.execDetached([root.helper, "fork", from.id, from.cwd, name, text])
    startedRead.count = 0
    startedRead.restart()
  }
  Timer {
    id: startedRead
    property int count: 0
    interval: 1500
    repeat: true
    onTriggered: { root.readKnown(); if (++count >= 6) stop() }
  }

  // Memory is given back by itself, as a phone does it: when it is short,
  // the session longest left alone, with no window and nothing running, is
  // put to rest (helper/sessions reap). It stays in the list.
  Timer { interval: 60000; running: true; repeat: true; onTriggered: Quickshell.execDetached([root.helper, "reap"]) }

  // A session closed from the list leaves it at once: ending it and reading
  // the sessions again takes a second or two, and the row would sit there
  // meanwhile as if nothing had been done. By window and by session, until
  // long enough after for the sessions to have been read without it.
  property var gone: ({})
  function leave(session) {
    var next = Object.assign({}, root.gone)
    if (session.address) next[session.address] = true
    if (session.id) next[session.id] = true
    root.gone = next
    root.takeSessions()
    forgetGone.restart()
  }
  Timer { id: forgetGone; interval: 8000; onTriggered: root.gone = ({}) }

  function closeSession(session) {
    // One running in the background with no window and no tmux (claude
    // --bg) is stopped, its conversation kept. Without this it was only
    // hidden for a few seconds and came back, nothing having been done.
    if (session.kept && !session.tmux && !session.asleep) {
      if (!/^[0-9a-f-]{36}$/.test(String(session.id || ""))) return
      root.leave(session)
      Quickshell.execDetached([root.helper, "stop", session.id])
      afterClose.restart()
      return
    }
    if (!session.closed) root.leave(session)
    if (session.asleep) {
      Quickshell.execDetached([root.helper, "forget", session.id])
      afterClose.restart()
      return
    }
    // One kept in tmux would go on without its window: closing it from here
    // means ending it, and its window goes with it.
    if (session.tmux) {
      Quickshell.execDetached([root.helper, "end", session.tmux])
      afterClose.restart()
      return
    }
    if (session.closed || !/^(0x)?[0-9a-fA-F]+$/.test(session.address)) return
    var target = session.address.indexOf("0x") === 0 ? session.address : "0x" + session.address
    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.close({ window = 'address:" + target + "' })"])
    afterClose.restart()
  }
  Timer { id: afterClose; interval: 900; onTriggered: root.readKnown() }

  // Goes to an open session's window, or opens a closed one again in a
  // terminal of its own.
  function goToSession(session) {
    if (session.closed || session.kept) {
      if (!root.sessionsWindowed) root.sessionsShown = false
      Quickshell.execDetached([root.helper, "resume", session.id, session.cwd, session.tmux || ""])
      return
    }
    root.goTo(session.address)
  }

  function goTo(address) {
    if (!root.sessionsWindowed) root.sessionsShown = false
    if (!/^(0x)?[0-9a-fA-F]+$/.test(address)) return
    var target = address.indexOf("0x") === 0 ? address : "0x" + address
    Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = 'address:" + target + "' })"])
  }

  // Made once, a little after the shell starts, and from then on only shown
  // and hidden: making it takes near half a second, which was felt on every
  // opening.
  property bool sessionsMade: false

  // A label's letters are as large as the terminal's, as the font panel
  // (Super + Y) keeps them in foot's config, and never smaller than the
  // shell's own small text. The terminal's sizes are points at 96 to the inch.
  property real terminalPoints: 0
  readonly property int labelSize: Math.max(Style.font.bodySmall, Math.min(30, Math.round(terminalPoints * 96 / 72)))
  FileView {
    id: terminalFont
    path: Quickshell.env("HOME") + "/.config/foot/foot.ini"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var found = /^font=[^\n]*?:size=([0-9.]+)/m.exec(text())
      var points = found ? parseFloat(found[1]) : 0
      root.terminalPoints = points >= 6 && points <= 30 ? points : 0
    }
  }

  // The reading font, as the font panel (Super + Y) keeps it.
  property string readingFamily: "Noto Sans CJK TC"
  property int readingSize: 14
  FileView {
    id: readingFont
    path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy-setup/reading-font.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var kept = JSON.parse(text())
        if (kept.family) root.readingFamily = String(kept.family)
        if (kept.size >= 11 && kept.size <= 30) root.readingSize = Math.round(kept.size)
      } catch (error) {}
    }
  }
  // The window Super + W was pressed on, while it is asked whether its
  // session is to end: { address, tmux, title, busy }.
  property var closing: null
  LazyLoader {
    active: !!root.closing

    ConfirmClose {
      asked: root.closing
      onEnded: function(asked) {
        root.closing = null
        Quickshell.execDetached([root.helper, "end", asked.tmux])
        afterClose.restart()
      }
      onHidden: function(asked) {
        root.closing = null
        // The address comes over IPC: checked before it goes into a dispatch.
        if (!/^0x[0-9a-fA-F]+$/.test(String(asked.address || ""))) return
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.window.close({ window = 'address:" + asked.address + "' })"])
        afterClose.restart()
      }
      onDismissed: root.closing = null
    }
  }

  Timer { interval: 4000; running: true; onTriggered: root.sessionsMade = true }
  onSessionsShownChanged: if (sessionsShown) sessionsMade = true

  LazyLoader {
    id: sessionsLoader
    active: root.sessionsMade

    SessionsPanel {
      service: root
      shownNow: root.sessionsShown
      sessions: root.sessionList
      helper: root.helper
      yielding: root.yielding
      onPicked: function(session) { root.goToSession(session) }
      onRenamed: function(session, name) { root.rename(session, name) }
      onStarted: function(text) { root.startSession(text) }
      onForked: function(from, name, text) { root.forkSession(from, name, text) }
      onCloseAsked: function(session) { root.closeSession(session) }
      onSaid: function(session, text) { root.say(session, text) }
      onSeen: function(session) { root.looked(session) }
      onTyped: if (readOften.running) readOften.restart()
      onReadAsked: readSoon.restart()
      readingFamily: root.readingFamily
      readingSize: root.readingSize
      onPlaced: function(x, y, width, height, tint) {
        if (width > 0) Quickshell.execDetached(["omarchy-shell", "scroll-arrows", "aim", String(x), String(y), String(width), String(height), String(tint).slice(0, 7)])
        else Quickshell.execDetached(["omarchy-shell", "scroll-arrows", "release"])
      }
      onDismissed: { root.sessionsShown = false; root.yielding = false }
    }
  }

  // Kept the same list while the same windows are on show, so a title or a
  // focus change redraws a label rather than making it anew.
  property var addresses: []
  function syncAddresses() {
    var next = Object.keys(root.windows).sort()
    if (next.join(" ") !== root.addresses.join(" ")) root.addresses = next
  }
  onWindowsChanged: { root.syncAddresses(); root.watchPlaces() }

  // Where a window lies is only learned by asking, so ask when one may have
  // come, gone, or moved, and again once the layout has settled.
  readonly property var placeEvents: ["openwindow", "closewindow", "movewindowv2", "changefloatingmode", "workspacev2", "focusedmonv2", "fullscreen", "activespecialv2", "configreloaded"]

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      // Going to another workspace (Super + 1, 2 …) with the list up puts it
      // away: it was over the workspace left. Not when the list itself went
      // there and back, to say something to a session in a window there.
      if ((name === "workspace" || name === "workspacev2") && root.sessionsShown && !root.sessionsWindowed
          && !root.yielding && Date.now() - root.yieldedAt > 800) {
        root.sessionsShown = false
      }
      if (root.placeEvents.indexOf(name) < 0) return
      askSoon.restart()
      askSettled.restart()
    }
  }

  // A window on the move has its label put away until it stops: the label
  // cannot keep up with it, and would only jitter behind. A window dragged
  // with the mouse says nothing while it moves, so look now and then too.
  property var placesSeen: ({})
  property var moving: ({})
  function watchPlaces() {
    var next = {}
    var stirred = {}
    var any = false
    for (var address in root.windows) {
      var w = root.windows[address]
      next[address] = w.x + "," + w.y + "," + w.width + "," + w.height
      if (root.placesSeen[address] !== undefined && root.placesSeen[address] !== next[address]) {
        stirred[address] = true
        any = true
      }
    }
    root.placesSeen = next
    if (!any) return
    var still = Object.assign({}, root.moving)
    for (var a in stirred) still[a] = true
    root.moving = still
    stillFor.restart()
  }
  function isMoving(address) { return !!root.moving[address] }
  Timer { id: stillFor; interval: 500; onTriggered: root.moving = ({}) }
  Timer {
    interval: 200
    running: root.titlesShown
    repeat: true
    onTriggered: Hyprland.refreshToplevels()
  }

  Timer { id: askSoon; interval: 60; onTriggered: Hyprland.refreshToplevels() }
  Timer { id: askSettled; interval: 450; onTriggered: Hyprland.refreshToplevels() }

  Component.onCompleted: {
    root.readKnown()
    root.syncSlots()
    root.syncAddresses()
    Hyprland.refreshToplevels()
  }

  ShellIpc {
    target: "window-titles"
    function toggle(): string { root.titlesShown = !root.titlesShown; return root.titlesShown ? "shown" : "hidden" }
    function show(): string { root.titlesShown = true; return "shown" }
    function hide(): string { root.titlesShown = false; return "hidden" }
    function refresh(): string { Hyprland.refreshToplevels(); return "ok" }
    // Super + Shift + U: the answer in the focused window has been read.
    function read(): string { return root.markFocusedRead() ? "read" : "none" }
    // For trying it without the keyboard: a window's address; and what is unread.
    function readWindow(address: string): string { root.markWindowRead(address); return "ok" }
    function unreadState(): string { return JSON.stringify(root.unread) }
    function sessions(): string {
      // As a window somewhere else, it is gone to; in use, it is put away.
      if (root.sessionsShown && root.sessionsWindowed && !root.sessionsInUse) {
        Quickshell.execDetached(["bash", "-c", "address=$(hyprctl clients -j | jq -r 'first(.[] | select(.title == \"Claude 對話清單\") | .address) // empty'); [[ $address =~ ^0x[0-9a-f]+$ ]] && hyprctl dispatch \"hl.dsp.focus({ window = \\\"address:$address\\\" })\""])
        return "focused"
      }
      if (root.sessionsShown) { root.sessionsShown = false; return "hidden" }
      // Shown at once from what was last read, which is seconds old at most,
      // and read again behind it: the helper takes near a second. Only the
      // first time, with nothing read yet, does the list wait for it.
      if (root.known && root.known.open) {
        root.takeSessions()
        root.sessionsShown = true
      } else {
        root.showWhenRead = true
      }
      root.readKnown()
      return "shown"
    }
    // For trying a name without the keyboard: address, then the name.
    function rename(address: string, name: string): string { root.rename({ address: address, id: root.sessionOf(address) }, name); return "ok" }
    // For trying it without the keyboard: a window's address, then the text.
    function say(address: string, text: string): string { root.say({ closed: false, address: address, tmux: root.tmuxOf(address) }, text); return "ok" }
    // Super + W on a window holding a session kept in tmux (helper/sessions
    // close): asks whether the session is to end.
    function confirmClose(address: string, tmux: string): string {
      var title = ""
      var toplevels = Hyprland.toplevels.values
      for (var i = 0; i < toplevels.length; i++) {
        var at = String(toplevels[i].address || "")
        if (at === address || "0x" + at === address) { title = String(toplevels[i].title || ""); break }
      }
      root.closing = { address: address, tmux: tmux, title: root.names[address.replace(/^0x/, "")] || root.names[address] || TitlesModel.clean(title), busy: root.busyAt(address.replace(/^0x/, ""), title) || root.busyAt(address, title) }
      return "asked"
    }
    // For trying it without the keyboard: what is being asked, and backing out.
    function closingState(): string { return JSON.stringify(root.closing) }
    function closingCancel(): string { root.closing = null; return "ok" }
    // Whether the list is on show: its window is always up, so nothing else tells.
    function sessionsShown(): string { return root.sessionsShown ? "true" : "false" }
    // What the session on show is seen to be writing, as JSON: to tell from
    // outside whether its words are being read off its screen.
    function writing(): string {
      if (!root.sessionsShown || !sessionsLoader.item) return "{}"
      var item = sessionsLoader.item
      return JSON.stringify({ key: item.chosenKey, wanted: item.liveWanted, quick: item.quick, live: item.liveText.length, writing: item.writing, typed: item.typedSoFar, following: item.following })
    }
    // For Big Type (Super + Z) over the list: what it would type into, as
    // JSON, or {} with the list put away; and the text it then hands over,
    // into the line, sent as well when send is "1".
    function zone(): string {
      if (!root.sessionsShown || !sessionsLoader.item) return "{}"
      return JSON.stringify(sessionsLoader.item.zone())
    }
    function put(text: string, send: string): string {
      if (!root.sessionsShown || !sessionsLoader.item) return "hidden"
      sessionsLoader.item.take(text, send === "1")
      return "ok"
    }
    // What the list holds typed and not sent, and said and not yet answered,
    // as JSON; with a session's key, that session's are dropped first.
    function drafts(drop: string): string {
      if (!sessionsLoader.item) return "{}"
      return sessionsLoader.item.heldLines(drop)
    }
    function known(): string { return JSON.stringify(root.known) }
    function sessionsState(): string { return JSON.stringify(root.readSessions()) }
    function recordsState(): string { return JSON.stringify(root.recordStates) }
    // The font panel has changed the terminal's size: read it again, should
    // the watch on the file have missed it.
    function labelFont(): string { terminalFont.reload(); return String(root.labelSize) }
    // For looking into a label that is missing or misplaced.
    function state(): string { return JSON.stringify({ addresses: root.addresses, windows: root.windows, toplevels: Hyprland.toplevels.values.length }) }
  }

  Variants {
    model: root.addresses

    delegate: Component {
      TitleLabel {
        required property var modelData

        service: root
        address: modelData
      }
    }
  }
}
