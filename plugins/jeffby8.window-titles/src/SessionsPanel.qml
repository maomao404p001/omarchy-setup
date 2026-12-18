import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "Markdown.js" as Markdown
import "Live.js" as Live

// Every Claude Code session, as an inbox. On the left the sessions, each in
// the colour its window's label has, a row set out as a chat list's is (a
// face, the name, and under it how its answer begins) and the rows in the
// order mail is: the answers not yet
// read on top, then the ones sent off and at work, then the ones read and
// waiting to be answered, then the ones closed lately. Opening it is reading
// what has come in, top to bottom; an answer stays unread until it is marked
// read (Ctrl + R) or answered. On the right the chosen one: what was last
// asked of it and what it answered, and under that a line to type the next
// thing to say, as in the session itself.
//
// The keyboard stays in that line. Up and Down choose a session. Enter sends
// what is typed, or with nothing typed goes to the session. Ctrl + K brings
// up the rest: naming the session, closing its window, turning the order
// over, and showing the sessions closed lately, which Enter opens again.
// Escape leaves.
PanelWindow {
  id: panel

  property var service: null
  // { closed, address, id, title, named, where, last, reply, busy, done, doneAt, hue, focused }
  property var sessions: []
  property int chosen: 0
  // The list is made once and its window stays up from then on, seen through
  // and taking neither clicks nor keys while not on show: putting a window
  // up took near half a second on every opening. Each showing starts afresh.
  property bool shownNow: false
  Region { id: nowhere }
  mask: shownNow && !windowed ? null : nowhere
  onShownNowChanged: {
    Qt.callLater(place)
    if (!shownNow) { keep(); return }
    naming = false
    starting = false
    more = false
    sure = ""
    withClosed = false
    arrange()
    field.text = ""
    // The row chosen is known once the order just settled has been taken in.
    Qt.callLater(function() { if (field.text === "") recall(session) })
    field.forceActiveFocus()
    unsettled = true
    settled.restart()
    view.settle()
  }
  // The keyboard is let go for a moment while something said is put into a
  // session's window, which has to hold it to take the paste.
  property bool yielding: false

  signal picked(var session)
  signal dismissed()
  signal renamed(var session, string name)
  // A new session is asked for: with what to ask it first, or with nothing.
  signal started(string text)
  signal forked(var from, string name, string text)
  signal said(var session, string text)
  signal closeAsked(var session)
  // The chosen session's answer has been on show long enough to be read.
  signal seen(var session)
  // Where on the desktop what the session says is shown, and in what colour:
  // for the scroll arrows to stand there. A width of 0 lets them go.
  signal placed(int x, int y, int width, int height, color tint)
  function place() {
    // A window is put where the compositor will: the arrows keep to the panel.
    if (!shownNow || windowed) { placed(0, 0, 0, 0, tint); return }
    // Both corners as drawn: the panel is scaled (zoom), so the view's own
    // width and height are not what it takes up on the desktop.
    var corner = view.mapToItem(null, 0, 0)
    var far = view.mapToItem(null, view.width, view.height)
    var left = panel.screen ? panel.screen.x : 0
    var top = panel.screen ? panel.screen.y : 0
    placed(Math.round(left + corner.x), Math.round(top + corner.y), Math.round(far.x - corner.x), Math.round(far.y - corner.y), tint)
  }
  onTintChanged: if (shownNow) Qt.callLater(place)
  onZoomChanged: if (shownNow) Qt.callLater(place)

  // The closed ones are left out until asked for, unless nothing is open.
  property bool withClosed: false
  readonly property var listed: {
    var open = sessions.filter(function(one) { return !one.closed })
    return withClosed || open.length === 0 ? sessions : open
  }

  // The inbox's order. Each session falls in one of four trays, and the
  // trays are set answers first, or turned over to put the ones at work
  // first (Ctrl + K, S).
  property bool answersFirst: true
  readonly property var trays: answersFirst ? ["new", "working", "read", "closed", "draft"] : ["working", "new", "read", "closed", "draft"]
  function keyOf(one) { return one.address || one.id }
  readonly property var trayNames: ({ "new": "沒讀的", "working": "在跑", "read": "讀過的", "closed": "已關閉", "draft": "新對話" })
  function trayAt(index) {
    var one = shown[index]
    return one ? settledTray[keyOf(one)] || trayOf(one) : ""
  }
  // The tray's name and count, for the first row of each tray; "" for the rest.
  function headOf(index) {
    var tray = trayAt(index)
    if (tray === "" || tray === "draft" || (index > 0 && trayAt(index - 1) === tray)) return ""
    var count = 0
    for (var i = 0; i < shown.length; i++) if (trayAt(i) === tray) count++
    return trayNames[tray] + "　" + count
  }
  // When each session was last seen doing something: at work, with an answer
  // unread, or its window the one in use. Those read are in that order, the
  // latest first, so the ones just used are the ones at hand.
  property var touched: ({})
  function trayOf(one) {
    return one.draft ? "draft" : one.closed ? "closed" : one.busy ? "working" : one.done ? "new" : "read"
  }

  // The order is settled when the list is brought up and held while it is
  // up: a session finishing, or an answer being read, changes its lamp but
  // not its place, so nothing moves from under the row being looked at.
  // Session key to its place, and to the tray it was in then.
  property var order: []
  property var settledTray: ({})
  function arrange() {
    // Asked for before the list has been worked out, as the panel is made.
    if (!listed) return
    var rows = listed.map(function(one, index) { return { one: one, index: index, tray: trayOf(one) } })
    var trayOrder = trays
    var seenAt = Object.assign({}, touched)
    for (var t = 0; t < listed.length; t++) {
      if (!listed[t].closed && (listed[t].focused || listed[t].busy || listed[t].done)) seenAt[keyOf(listed[t])] = Date.now()
    }
    touched = seenAt
    rows.sort(function(a, b) {
      var byTray = trayOrder.indexOf(a.tray) - trayOrder.indexOf(b.tray)
      if (byTray) return byTray
      // Answers in the order they came, the longest waiting first.
      if (a.tray === "new" && a.one.doneAt !== b.one.doneAt) return (a.one.doneAt || 0) - (b.one.doneAt || 0)
      // The session come from is known already: last in its tray.
      if (!!a.one.focused !== !!b.one.focused) return a.one.focused ? 1 : -1
      if (a.tray === "read") {
        var byUse = (seenAt[keyOf(b.one)] || 0) - (seenAt[keyOf(a.one)] || 0)
        if (byUse) return byUse
      }
      return a.index - b.index
    })
    var tray = {}
    for (var i = 0; i < rows.length; i++) tray[keyOf(rows[i].one)] = rows[i].tray
    settledTray = tray
    order = rows.map(function(row) { return keyOf(row.one) })
    chosen = 0
  }
  // The one thing that moves a row while the list is up: a session starting
  // or finishing its work, so that the ones at work stay together. Only those rows change tray; the rest keep
  // theirs and their order, and the row chosen stays the one chosen.
  // Not while the list is being gone through: a row moving as Down is
  // pressed puts the next press somewhere unexpected. It waits for the keys
  // to stop.
  property real keyAt: 0
  Timer { id: resettleLater; interval: 2600; onTriggered: panel.resettle() }
  function resettle() {
    if (!order.length) return
    if (Date.now() - keyAt < 2500) { resettleLater.restart(); return }
    var moved = false
    var tray = {}
    for (var i = 0; i < shown.length; i++) {
      var one = shown[i]
      var key = keyOf(one)
      var was = settledTray[key] || trayOf(one)
      var is = one.closed ? was : (was === "working") !== !!one.busy ? trayOf(one) : was
      if (is !== was) moved = true
      tray[key] = is
    }
    if (!moved) return
    var held = session ? keyOf(session) : ""
    var trayOrder = trays
    var rows = shown.map(function(one, index) { return { key: keyOf(one), index: index, tray: tray[keyOf(one)] } })
    rows.sort(function(a, b) { return trayOrder.indexOf(a.tray) - trayOrder.indexOf(b.tray) || a.index - b.index })
    settledTray = tray
    order = rows.map(function(row) { return row.key })
    for (var k = 0; k < order.length; k++) if (order[k] === held) { chosen = k; break }
  }

  // A session come since goes to the foot, in the tray it is in now.
  readonly property var shown: {
    var byKey = {}
    for (var i = 0; i < listed.length; i++) byKey[keyOf(listed[i])] = listed[i]
    var out = []
    var placed = {}
    for (var k = 0; k < order.length; k++) {
      if (byKey[order[k]] && !placed[order[k]]) { out.push(byKey[order[k]]); placed[order[k]] = true }
    }
    for (var j = 0; j < listed.length; j++) {
      if (!placed[keyOf(listed[j])]) out.push(listed[j])
    }
    // A session being started from here has its row at once, at the foot,
    // where the session itself turns up a few seconds on.
    if (starting || launching) {
      out.push({ draft: true, closed: false, kept: true, tmux: "", id: "draft", address: "", cwd: "",
                 title: forkOf ? forkName : launching ? draftText : "新對話", named: false, where: launching ? "啟動中…" : "還沒開始",
                 last: launching ? draftText : "", reply: "", busy: launching, done: false, hue: 0, focused: false })
    }
    return out
  }
  // Background tidying started from the Coolant card: { id, label, state, note }.
  property var tidyJobs: []
  FileView {
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/coolant/jobs.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (error) {}
      panel.tidyJobs = parsed && Array.isArray(parsed.jobs) ? parsed.jobs.slice(-8) : []
    }
    onLoadFailed: panel.tidyJobs = []
  }
  function tidyActiveJob(job) { return !!job && (job.state === "queued" || job.state === "waiting" || job.state === "running") }
  readonly property bool tidyActive: tidyJobs.some(tidyActiveJob)
  readonly property string tidyText: {
    // The ones at work; else the last that finished, while it is recent.
    var at = tidyJobs.filter(tidyActiveJob)
    var shown = at.length ? at : tidyJobs.slice(-1)
    if (!shown.length) return ""
    return "\u{F00E2} 背景優化　" + shown.slice(0, 3).map(function(job) {
      var name = String(job.label || job.id || "").slice(0, 20)
      var how = job.state === "waiting" ? "等它停下來" : job.state === "done" ? "完成" : job.state === "failed" ? "沒做成" : "進行中"
      return name + "（" + how + "）"
    }).join("、") + (shown.length > 3 ? " 等 " + shown.length + " 項" : "")
  }
  readonly property int newCount: sessions.filter(function(one) { return trayOf(one) === "new" }).length
  readonly property int workingCount: sessions.filter(function(one) { return trayOf(one) === "working" }).length

  // Nerd Font glyphs: an inbox, a paper plane.
  readonly property string glyphInbox: "\u{F0687}"
  readonly property string glyphSent: "\u{F048A}"
  readonly property int closedCount: sessions.length - sessions.filter(function(one) { return !one.closed }).length
  readonly property int at: shown.length ? Math.min(Math.max(chosen, 0), shown.length - 1) : -1
  readonly property var session: at >= 0 ? shown[at] : null
  // Ctrl + K was pressed: the next key is one of the rarer things to do.
  property bool more: false
  readonly property color tint: !session || session.closed || session.kept ? Util.alpha(Commons.Color.foreground, 0.62) : Qt.hsla(session.hue, 0.7, 0.66, 1)

  // The line is taking a name for the session rather than something to say.
  property bool naming: false
  // Ctrl + N: a new session has a row of its own, chosen, and the line takes
  // the first thing to ask it. Once asked, the row stands for the session
  // until it turns up, when it is chosen in the row's place.
  property bool starting: false
  property bool launching: false
  property string draftText: ""
  property int chosenBefore: 0
  property var keysBefore: null
  // Ctrl + K, F: the new session is to begin with all of this one's
  // conversation, and go its own way from there: { id, cwd, title }.
  property var forkOf: null
  readonly property string forkName: forkOf ? String(forkOf.title || "對話").slice(0, 76) + " ⑂" : ""
  function fork() {
    if (launching || !session || session.draft || !/^[0-9a-f-]{36}$/.test(String(session.id || "")) || !session.cwd) return
    var from = { id: String(session.id), cwd: String(session.cwd), title: String(session.title || "") }
    if (starting) undraft()
    draft()
    forkOf = from
  }
  function draft() {
    if (launching) return
    if (starting) { undraft(); return }
    forkOf = null
    naming = false
    sure = ""
    field.text = ""
    chosenBefore = chosen
    starting = true
    chosen = shown.length - 1
  }
  function undraft() {
    if (!starting) return
    starting = false
    forkOf = null
    field.text = ""
    chosen = Math.min(chosenBefore, Math.max(0, shown.length - 1))
  }
  // Should the session never turn up, the row does not stay for ever.
  Timer { id: launchTimeout; interval: 30000; onTriggered: { panel.launching = false; panel.keysBefore = null; panel.forkOf = null } }
  // The session Ctrl + X was pressed on while at work: once more closes it.
  property string sure: ""
  // What was said from here, by window: { text, reply, last, ran }, with the
  // answer and the record of what was last asked as they stood then. It
  // stays on show under the old answer until a new answer is in: the
  // session's own record of what it was asked is only written later, and
  // until then nothing else would show what was said.
  property var sent: ({})
  onSessionsChanged: {
    // Brought up before the sessions were read: settle the order now.
    if (shownNow && order.length === 0 && sessions.length) arrange()
    // What is worked out from the sessions (the rows listed and shown) may
    // not have caught up with them yet as this runs: so the sessions
    // themselves are looked through, and the rows only once they have.
    else if (shownNow) Qt.callLater(resettle)
    if (keysBefore) {
      for (var n = 0; n < sessions.length; n++) {
        if (sessions[n].closed || keysBefore[keyOf(sessions[n])]) continue
        var come = keyOf(sessions[n])
        var onDraft = !!session && !!session.draft
        // What it was asked goes on showing as said and not yet answered:
        // the session's own record has neither that nor an answer yet.
        // Unless its record already has what was said: then the record
        // itself shows it, answered or not, and nothing need stand in.
        if (String(sessions[n].last || "").trim() !== draftText.trim()) {
          var carried = {}
          for (var held in sent) carried[held] = sent[held]
          carried[come] = { text: draftText, reply: String(sessions[n].reply || ""), last: String(sessions[n].last || ""), ran: false, at: Date.now() }
          sent = carried
        }
        sentAt = Date.now()
        now = sentAt
        keysBefore = null
        launching = false
        forkOf = null
        launchTimeout.stop()
        // Chosen in the row's place, unless another was gone to meanwhile.
        if (onDraft) Qt.callLater(function() {
          for (var m = 0; m < shown.length; m++) if (keyOf(shown[m]) === come) { chosen = m; break }
        })
        break
      }
    }
    var next = {}
    var changed = false
    for (var key in sent) next[key] = sent[key]
    for (var i = 0; i < sessions.length; i++) {
      var one = sessions[i]
      var entry = next[one.address || one.id]
      if (!entry || one.closed) continue
      var answered = String(one.reply || "") !== entry.reply
      var recorded = String(one.last || "") !== entry.last
      // Its record now has what was said, where it had something else
      // before: the record shows it from here on, with its answer or without.
      var caught = String(one.last || "").trim() === entry.text.trim() && entry.last.trim() !== entry.text.trim()
      if (caught) {
        delete next[one.address || one.id]
        changed = true
      } else if (one.busy && !entry.ran) {
        next[one.address || one.id] = { text: entry.text, reply: entry.reply, last: entry.last, ran: true, at: entry.at || 0 }
        changed = true
      } else if ((answered && recorded) || (entry.ran && !one.busy)) {
        // Answered and on record, or its turn over: nothing left to stand in for.
        delete next[one.address || one.id]
        changed = true
      }
    }
    if (changed) sent = next
  }
  property real sentAt: 0
  property real now: 0
  readonly property var pending: session && !session.closed ? (sent[session.address || session.id] || null) : null
  // What was said and not yet answered: shown under the old answer.
  readonly property string waiting: pending && String(session.reply || "") === pending.reply ? pending.text : ""
  // What the answer on show was asked: what was said from here, until the
  // session's record has caught up with it.
  readonly property string askedText: !session ? "" : pending && waiting === "" && String(session.last || "") === pending.last ? pending.text : String(session.last || "")
  // The answer on show is to something asked before: what was last asked,
  // from here or in the session's own window, has no words in answer yet.
  // Then it reads as a chat does: the old answer, and under it what was asked.
  readonly property bool stale: !!session && !session.closed && (!!session.stale || waiting !== "")
  readonly property string askedBelow: waiting !== "" ? waiting : stale ? askedText : ""
  // Said and not yet taken up: on its way. Then taken up: at work.
  readonly property bool onItsWay: waiting !== "" && !pending.ran && !lost
  readonly property bool atWork: !!session && !session.closed && !onItsWay && !lost && (!!session.busy || waiting !== "")
  // Not taken up by the session this long after: it likely never arrived.
  readonly property bool lost: waiting !== "" && !pending.ran && now - (pending.at || sentAt) > 20000

  // What a session says is set for reading, not as a terminal: a text face
  // at a size to read from where one sits, lines apart, and no wider than is
  // comfortable to follow back to the start of the next. Code keeps its
  // fixed-width face, so it lines up.
  // Both are chosen in the font panel (Super + Y).
  // The chosen session's answer in three: its opening paragraph, a question
  // it ends on, and what lies between. Only plain paragraphs are taken off
  // the ends: a heading, a list, a table or code stays where it is.
  readonly property var pieces: {
    var reply = session && !session.closed && session.reply ? String(session.reply) : ""
    var found = { lead: "", body: reply, asks: "" }
    if (reply === "") return found
    var paragraphs = reply.trim().split(/\n[ \t]*\n/)
    var plain = function(text) { return !/^\s*(#|[-*+] |\d+[.)] |\||```|~~~|>|    )/.test(text) && text.indexOf("\n|") < 0 }
    if (paragraphs.length > 1) {
      var last = paragraphs[paragraphs.length - 1]
      var before = paragraphs.slice(0, -1).join("\n\n")
      var fences = (before.match(/^\s*(```|~~~)/gm) || []).length
      if (plain(last) && last.length <= 240 && /[？?]\s*$/.test(last) && fences % 2 === 0) {
        found.asks = last
        paragraphs.pop()
      }
    }
    if (plain(paragraphs[0]) && paragraphs[0].length <= 240) found.lead = paragraphs.shift()
    found.body = paragraphs.join("\n\n")
    return found
  }

  // As text, so that an answer read again and found the same is not set
  // again in the view, which would lay it out and lose what is marked.
  readonly property var typedPieces: Live.typed(pieces, typedSoFar)
  readonly property string leadHtml: rich(typedPieces.lead, blend(Commons.Color.foreground, Commons.Color.foreground, 0))
  readonly property string bodyHtml: rich(typedPieces.body, wordsColor)
  readonly property string asksHtml: rich(typedPieces.asks, blend(tint, tint, 0))

  // An answer that comes in while it is looked at is typed out, quickly, and
  // not set down whole: how many of its characters are out so far, below
  // zero once all are. Never longer than a second and a half, however long
  // the answer; and not at all for one just watched being written.
  property int typedSoFar: -1
  property int typedInAll: 0
  Timer {
    interval: 33; repeat: true; running: panel.typedSoFar >= 0
    onTriggered: {
      var next = panel.typedSoFar + Math.max(6, Math.ceil(panel.typedInAll / 45))
      panel.typedSoFar = next >= panel.typedInAll ? -1 : next
    }
  }

  // What the chosen session is writing right now. Its record has an answer
  // only once the answer is whole, so until then the words are read off its
  // screen, which only a session kept in tmux lets be read (helper/sessions
  // live, Live.js). They stand under what is on show, as the terminal has
  // them, until the record has the answer and it is set as any other.
  property string liveText: ""
  property string liveOf: ""
  property real liveAt: 0
  readonly property bool liveWanted: shownNow && !!session && !session.closed && !!session.tmux && (!!session.busy || waiting !== "")
  readonly property string writing: liveText !== "" && liveOf === chosenKey && !!session && !session.closed && !Live.same(liveText, session.reply) ? liveText : ""
  // The view goes down with the words while its end is in view, and is
  // left where it is once scrolled away from there.
  property bool following: false
  onWritingChanged: {
    if (writing === "") { following = false; return }
    liveAt = Date.now()
    // Asked before the words are laid out: where the view was left.
    following = liveStarted || view.contentHeight - view.contentY - view.height < Style.space(48)
    liveStarted = false
  }
  property bool liveStarted: false
  function takeLive(whose, text) {
    if (whose !== chosenKey) return
    var cut = text.indexOf("\n")
    var found = cut < 0 ? "" : Live.writing(text.slice(cut + 1), Number(text.slice(0, cut)) || 0)
    if (found === "") {
      // Its words have given way to a tool: they are whole, and on record.
      if (liveText !== "" && liveOf === chosenKey && !liveAsked) { liveAsked = true; readAsked() }
      return
    }
    liveAsked = false
    if (liveText === "" || liveOf !== chosenKey) liveStarted = true
    liveOf = chosenKey
    liveText = found
    liveGone.restart()
  }
  property bool liveAsked: false
  signal readAsked()
  Process {
    id: liveRead
    property string whose: ""
    stdout: StdioCollector { onStreamFinished: panel.takeLive(liveRead.whose, text) }
  }
  Timer {
    interval: 300; repeat: true; triggeredOnStart: true; running: panel.liveWanted
    onTriggered: {
      if (liveRead.running) return
      liveRead.whose = panel.chosenKey
      liveRead.command = [panel.helper, "live", String(panel.session.tmux)]
      liveRead.running = true
    }
  }
  // Words no longer on the screen and never come on record are let go.
  Timer { id: liveGone; interval: 6000; onTriggered: panel.liveText = "" }
  // A session in a window of its own cannot be read as it writes: while it
  // is at work its record is read more often, each piece as it is whole.
  readonly property bool quick: shownNow && atWork && !!session && !session.tmux
  // What is on show: whose answer, which answer, and whether something said
  // since waits under it. As that changes the view goes to where it is read
  // from; at no other time.
  readonly property string showing: chosenKey + "\n" + stale + "\n" + (session ? String(session.reply || "") : "")
  property bool unsettled: false
  onShowingChanged: {
    // The same session with another answer, and nothing waiting under it:
    // its answer has just come in, which is to be seen by one looking on.
    var reply = session ? String(session.reply || "") : ""
    if (shownNow && chosenKey !== "" && chosenKey === shownKey && reply !== shownReply && reply !== "" && !stale) {
      var watched = liveOf === chosenKey && Date.now() - liveAt < 8000
      typedInAll = pieces.lead.length + pieces.body.length + pieces.asks.length
      typedSoFar = !watched && Style.duration(100) > 0 && typedInAll > 0 ? 0 : -1
      justIn = true
      cameIn.restart()
      arrived.restart()
    }
    else typedSoFar = -1
    shownKey = chosenKey
    shownReply = reply
    unsettled = true
    Qt.callLater(view.settle)
    settled.restart()
  }
  property string shownKey: ""
  property string shownReply: ""
  // Which answers have been read to their end: a session's key to that answer.
  property var readThrough: ({})
  property bool justIn: false
  Timer { id: cameIn; interval: 2500; onTriggered: panel.justIn = false }
  Timer { id: settled; interval: 400; onTriggered: { panel.unsettled = false; if (view.held()) view.toEnd(); else view.note() } }

  property string readingFamily: "Noto Sans CJK TC"
  property int readingSize: 14

  // An answer is coloured as the terminal colours it: the words a little
  // back, so that what is bold stands out; code in the theme's accent;
  // headings in the session's own colour.
  function blend(from, to, share) {
    return String(Qt.rgba(from.r + (to.r - from.r) * share, from.g + (to.g - from.g) * share, from.b + (to.b - from.b) * share, 1))
  }
  function rich(text, wordsColor) {
    if (!text) return ""
    return Markdown.toHtml(text, {
      text: String(wordsColor),
      strong: blend(Commons.Color.foreground, Qt.rgba(1, 1, 1, 1), 0.5),
      code: blend(Commons.Color.accent, Commons.Color.foreground, 0),
      heading: blend(tint, tint, 0),
      faint: blend(Commons.Color.background, Commons.Color.foreground, 0.14),
      mono: Style.font.family,
      leading: 118,
      gap: Math.round(readingSize * 0.5)
    })
  }
  readonly property string wordsColor: blend(Commons.Color.foreground, Commons.Color.background, 0.22)
  readonly property int readingWidth: readingSize * 30

  // The lamps: at work, and answered.
  readonly property color lampWorking: "#f0c64a"
  readonly property color lampDone: "#5fd17a"
  // A row is set out as one in a chat list: a face, the session's name, and
  // under it what it last said.
  readonly property int rowHeight: Style.font.body + Style.font.bodySmall + Style.space(30)
  readonly property int listWidth: Style.space(300)

  // The face is a letter: the first of the name that is one.
  function initial(title) {
    var letters = Array.from(String(title || ""))
    for (var i = 0; i < letters.length; i++) {
      var one = letters[i]
      if (/[0-9]/.test(one) || one.toLowerCase() !== one.toUpperCase() || one.codePointAt(0) >= 0x2E80) return one.toUpperCase()
    }
    return "·"
  }
  // An answer's first line of words, its marks taken off: with the
  // conclusion written first, that line is the conclusion.
  function gist(text) {
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      if (/^\s*(```|~~~)/.test(lines[i]) || /^[\s|:\-]+$/.test(lines[i])) continue
      var line = lines[i].replace(/^\s*(#+|[-*+]|\d+[.)]|>)\s+/, "").replace(/[*_`|]/g, "").trim()
      if (line !== "") return line.slice(0, 160)
    }
    return ""
  }
  function flat(text) { return withMarks(text).replace(/\s+/g, " ").trim().slice(0, 160) }
  // What stands under a session's name: at work, "正在輸入…"; said to and
  // not yet answered, what was said; otherwise how its answer begins.
  function preview(one) {
    if (one.draft) return String(one.where || "")
    if (one.closed) return gist(one.reply) || String(one.where || "") || "已關閉"
    if (one.busy) return "正在輸入…"
    var held = sent[keyOf(one)]
    if (held && String(one.reply || "") === held.reply) return "你：" + flat(held.text)
    if (one.stale && one.last) return "你：" + flat(one.last)
    return gist(one.reply) || (one.last ? "你：" + flat(one.last) : "還沒有回覆")
  }
  // How long ago an answer came, as a chat list says it. The clock moves
  // only while the list is up.
  property real clock: Date.now()
  Timer { interval: 30000; repeat: true; triggeredOnStart: true; running: panel.shownNow; onTriggered: panel.clock = Date.now() }
  function ago(at) {
    if (!at) return ""
    var seconds = Math.max(0, (clock - at) / 1000)
    return seconds < 60 ? "剛剛" : seconds < 3600 ? Math.floor(seconds / 60) + " 分" : seconds < 86400 ? Math.floor(seconds / 3600) + " 時" : Math.floor(seconds / 86400) + " 天"
  }

  // With several at work, two keys go round them without the list being
  // looked through. Tab: to the next one that has finished and not been
  // read, the longest waiting first. Shift +
  // Tab: back to the one come from, and again to return, to go between two.
  property string cameFrom: ""

  // Ctrl + V with a picture on the clipboard: the picture is put in a file
  // and the file's place goes in the line, for the session to look at.
  // With anything else there it is pasted as it always was.
  property string helper: ""
  Process {
    id: clip
    command: [panel.helper, "clip"]
    stdout: StdioCollector {
      onStreamFinished: {
        var place = text.trim()
        if (place === "") { field.paste(); return }
        field.insert(field.cursorPosition, (field.cursorPosition > 0 && !/\s$/.test(field.text.slice(0, field.cursorPosition)) ? " " : "") + panel.picture(place) + " ")
        panel.typed()
      }
    }
  }
  // The file's place is long and says nothing to the one typing: in the line
  // a picture stands as a short mark, [圖1], and the place goes in its stead
  // as the line is sent. What was said is shown with the mark again.
  property var pictures: ({})
  property int pictureCount: 0
  readonly property var pictureMark: /\[圖\d+\]/g
  readonly property var picturePlace: /\S*\/omarchy-setup\/pasted\/[\w.-]+/g
  function picture(place) {
    pictureCount += 1
    var mark = "[圖" + pictureCount + "]"
    var next = Object.assign({}, pictures)
    next[mark] = place
    pictures = next
    return mark
  }
  function withPlaces(text) {
    return String(text || "").replace(pictureMark, function(mark) { return pictures[mark] || mark })
  }
  function withMarks(text) {
    return String(text || "").replace(picturePlace, function(place) {
      for (var mark in pictures) if (pictures[mark] === place) return mark
      return "[圖]"
    })
  }
  // An answer is read when it is said to be, and not by being on show: Ctrl
  // + R, or the button beside the session's name. Saying the next thing to
  // it reads it as well (Main.qml).
  readonly property bool toRead: !!session && !session.closed && !session.busy && !!session.done
  function markRead() { if (toRead) seen(session) }
  // How far down the list the chosen row is: where the row marked goes.
  property real markY: 0

  // What is at work is shown by a slow blink, in two steps and not a fade:
  // a fade has the whole panel drawn sixty times a second for as long as
  // anything is at work, which on a slow machine is felt in the typing.
  property bool beat: true
  Timer { interval: 800; running: panel.shownNow && panel.workingCount > 0; repeat: true; onTriggered: panel.beat = !panel.beat; onRunningChanged: if (!running) panel.beat = true }
  // Something was typed: the sessions need not be read again just now.
  signal typed()

  // What is marked in an answer with the mouse is copied as it is marked,
  // as a terminal does it; marking in one piece lets go of the others.
  property var marked: null
  function selected(piece) {
    if (piece.selectedText === "") return
    var pieces = [leadWords, bodyWords, asksWords]
    for (var i = 0; i < pieces.length; i++) if (pieces[i] !== piece) pieces[i].deselect()
    marked = piece
    copySoon.restart()
  }
  Timer {
    id: copySoon
    interval: 350
    onTriggered: {
      // Paragraphs come apart as U+2029 in what a rich text gives back.
      var text = panel.marked ? panel.marked.selectedText.replace(/[\u2029\u2028]/g, "\n") : ""
      if (text.trim() === "") return
      Quickshell.execDetached(["wl-copy", "--", text])
      copiedNote.restart()
    }
  }
  property bool copied: false
  Timer { id: copiedNote; interval: 1200; onRunningChanged: panel.copied = running }

  // A link in an answer, clicked. One over a code block carries its code,
  // which is copied; an address is opened in the browser, and the list put
  // away so that it is not in front of what opened. Nothing else is acted
  // on: an answer is not to start a program by being clicked.
  function follow(link) {
    var target = String(link)
    if (target.indexOf("copy:") === 0) {
      var code = ""
      try { code = decodeURIComponent(target.slice(5)) } catch (e) { return }
      if (code === "") return
      Quickshell.execDetached(["wl-copy", "--", code])
      copiedNote.restart()
    } else if (/^https?:\/\//.test(target)) {
      Quickshell.execDetached(["xdg-open", target])
      dismissed()
    }
  }

  // What was typed to a session and not sent is kept for it, and is in the
  // line again when the session is come back to.
  property var unsent: ({})
  function keep() {
    if (!session || session.draft || session.closed || naming || starting) return
    var next = {}
    for (var key in unsent) next[key] = unsent[key]
    if (field.text.trim() === "") delete next[keyOf(session)]
    else next[keyOf(session)] = field.text
    unsent = next
  }
  function recall(one) { field.text = one && !one.draft && unsent[keyOf(one)] || "" }
  function forget(one) {
    if (!one || unsent[keyOf(one)] === undefined) return
    var next = {}
    for (var key in unsent) if (key !== keyOf(one)) next[key] = unsent[key]
    unsent = next
  }
  // Both, what was typed and not sent and what was said and not yet
  // answered, are also written to a file, and read back when the list is
  // made: the shell starting again would otherwise lose them, and something
  // said just before it did would be gone with nothing to say so. Read
  // back, what was said and never taken up shows as not having arrived.
  property bool saidRead: false
  FileView {
    id: saidFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/window-titles-said.json"
    printErrors: false
    onLoaded: panel.takeSaid(text())
    onLoadFailed: panel.takeSaid("")
  }
  function takeSaid(raw) {
    if (saidRead) return
    saidRead = true
    var kept = null
    try { kept = JSON.parse(raw) } catch (e) {}
    if (!kept || typeof kept !== "object") return
    var typedBefore = {}
    var saidBefore = {}
    var key
    for (key in kept.unsent || {}) if (typeof kept.unsent[key] === "string") typedBefore[key] = kept.unsent[key].slice(0, 4000)
    for (key in kept.sent || {}) {
      var entry = kept.sent[key]
      if (!entry || typeof entry.text !== "string") continue
      saidBefore[key] = { text: entry.text.slice(0, 4000), reply: String(entry.reply || ""), last: String(entry.last || ""), ran: !!entry.ran, at: Number(entry.at) || 0 }
    }
    // What has been typed or said since the list was made stands.
    for (key in unsent) typedBefore[key] = unsent[key]
    for (key in sent) saidBefore[key] = sent[key]
    unsent = typedBefore
    sent = saidBefore
    now = Date.now()
    if (shownNow && field.text === "") recall(session)
  }
  Timer { id: saveSoon; interval: 400; onTriggered: panel.saveSaid() }
  onUnsentChanged: saveSoon.restart()
  onSentChanged: saveSoon.restart()
  function saveSaid() {
    if (!saidRead) return
    // Only for the sessions there are: one closed takes its lines with it.
    var there = {}
    var any = false
    for (var i = 0; i < sessions.length; i++) if (!sessions[i].closed) { there[keyOf(sessions[i])] = true; any = true }
    var typedNow = {}
    var saidNow = {}
    var key
    for (key in unsent) if (!any || there[key]) typedNow[key] = unsent[key]
    for (key in sent) if (!any || there[key]) saidNow[key] = sent[key]
    saidFile.setText(JSON.stringify({ unsent: typedNow, sent: saidNow }) + "\n")
  }
  // For looking at from outside (omarchy-shell window-titles drafts ""):
  // both as JSON, a session's lines dropped first when its key is given.
  function heldLines(drop) {
    if (drop) {
      var typedLeft = {}
      var saidLeft = {}
      var key
      for (key in unsent) if (key !== drop) typedLeft[key] = unsent[key]
      for (key in sent) if (key !== drop) saidLeft[key] = sent[key]
      unsent = typedLeft
      sent = saidLeft
    }
    return JSON.stringify({ read: saidRead, unsent: unsent, sent: sent })
  }
  // Which session is on show: going to another is felt, in the row marked
  // sliding to it and its words coming up into place.
  readonly property string chosenKey: session ? keyOf(session) : ""
  onChosenKeyChanged: if (shownNow) arrived.restart()
  function goTo(index) {
    if (index < 0 || index === at) return
    if (session) cameFrom = keyOf(session)
    keep()
    chosen = index
    sure = ""
    naming = false
    recall(shown[index])
  }
  function nextFinished() {
    if (starting) return
    var to = -1
    for (var i = 0; i < shown.length; i++) {
      var one = shown[i]
      if (i === at || one.closed || one.draft || !one.done || one.busy) continue
      if (to < 0 || (one.doneAt || 0) < (shown[to].doneAt || 0)) to = i
    }
    if (to < 0) return
    goTo(to)
  }
  function goBack() {
    if (starting || cameFrom === "") return
    for (var i = 0; i < shown.length; i++) if (keyOf(shown[i]) === cameFrom) { goTo(i); return }
  }
  function choose(step) {
    var count = shown.length
    if (!count) return
    if (session) cameFrom = keyOf(session)
    keep()
    var to = (at + step + count) % count
    if (starting) { starting = false; to = Math.min(to, count - 2) }
    chosen = Math.max(0, to)
    sure = ""
    naming = false
    recall(shown[chosen])
  }
  // Closes the chosen session: asked twice if it is at work.
  function closeChosen() {
    if (!session || session.closed) return
    if (session.draft) { undraft(); return }
    if (session.busy && sure !== (session.address || session.id)) {
      sure = session.address || session.id
    } else {
      sure = ""
      closeAsked(session)
    }
  }

  // How solid the panel is: 0.3 lets the windows behind show through, 1 hides
  // them. "panelOpacity" in ~/.config/omarchy/window-titles.json, read live;
  // Ctrl + = and Ctrl + - here change it a step and write it there.
  property var settings: ({})
  readonly property real backOpacity: {
    var v = settings.panelOpacity
    return typeof v === "number" && isFinite(v) ? Math.max(0.3, Math.min(1, v)) : 0.88
  }
  FileView {
    id: settingsFile
    path: Quickshell.env("HOME") + "/.config/omarchy/window-titles.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var parsed = JSON.parse(text())
        if (parsed && typeof parsed === "object") panel.settings = parsed
      } catch (e) {}
    }
  }
  // How large the whole panel is drawn, words and all: 1 is the shell's own
  // size. "panelZoom" in the same file; Ctrl + = and Ctrl + - here.
  readonly property real zoom: {
    var v = settings.panelZoom
    return typeof v === "number" && isFinite(v) ? Math.max(0.8, Math.min(2.2, v)) : 1
  }
  function set(name, value) {
    var next = {}
    for (var key in settings) next[key] = settings[key]
    next[name] = Math.round(value * 100) / 100
    settings = next
    settingsFile.setText(JSON.stringify(next, null, 2) + "\n")
  }
  // Where the panel stands: in the middle; at the left or right edge of the
  // screen, as large as in the middle, with the desktop behind left in view,
  // undimmed; or as a window of its own in the workspace, set out among the
  // others, which leaves the keyboard to whichever window is in use.
  // "panelSide" in the same file (-1 left, 0 middle, 1 right, 2 a window);
  // Ctrl + K then an arrow here.
  readonly property int side: {
    var v = settings.panelSide
    return v === -1 || v === 1 ? v : 0
  }
  readonly property bool docked: side !== 0
  readonly property bool windowed: settings.panelSide === 2
  // As a window: whether it is the one in use.
  readonly property bool inUse: win.backingWindowVisible && card.Window.active
  onSideChanged: if (shownNow) Qt.callLater(place)
  onWindowedChanged: { Qt.callLater(place); if (shownNow) Qt.callLater(function() { field.forceActiveFocus() }) }
  function solid(step) { set("panelOpacity", Math.max(0.3, Math.min(1, backOpacity + step))) }
  function larger(step) { set("panelZoom", Math.max(0.8, Math.min(2.2, zoom + step))) }

  // Dragged by its top strip: how far from where it would stand, kept as
  // "panelX" / "panelY" in the same file. Double-click the strip: back home.
  property real liveX: NaN
  property real liveY: NaN
  readonly property real offX: !isNaN(liveX) ? liveX : typeof settings.panelX === "number" ? settings.panelX : 0
  readonly property real offY: !isNaN(liveY) ? liveY : typeof settings.panelY === "number" ? settings.panelY : 0
  function keepPlace() {
    if (isNaN(liveX)) return
    var next = {}
    for (var key in settings) next[key] = settings[key]
    next.panelX = Math.round(liveX)
    next.panelY = Math.round(liveY)
    settings = next
    settingsFile.setText(JSON.stringify(next, null, 2) + "\n")
    liveX = NaN
    liveY = NaN
  }
  function homePlace() { liveX = 0; liveY = 0; keepPlace() }
  onOffXChanged: if (shownNow) Qt.callLater(place)
  onOffYChanged: if (shownNow) Qt.callLater(place)

  // The pointer moved onto a row goes to it. Only when the pointer itself
  // moves: a row sliding under a pointer left lying there is not that.
  property var hoverAt: null
  function hoverTo(index, x, y) {
    var moved = hoverAt !== null && (hoverAt.x !== x || hoverAt.y !== y)
    hoverAt = { x: x, y: y }
    if (moved && !starting && !naming) goTo(index)
  }

  // Which input method the keys type in, and whether Caps Lock is on: said
  // at the foot of the list, since the line itself cannot show either.
  readonly property var imState: Commons.InputMethodState.state || {}
  readonly property string imCurrent: String(imState.current || "")
  readonly property bool imLatin: imCurrent === "" || imCurrent.indexOf("keyboard-") === 0
  property bool capsOn: false
  Process {
    id: capsAsk
    command: ["sh", "-c", "hyprctl -j devices | jq -r '[.keyboards[] | select(.capsLock)] | length'"]
    stdout: StdioCollector { onStreamFinished: panel.capsOn = parseInt(String(text).trim(), 10) > 0 }
  }
  // Asked when the list comes up and after the key itself, pressed and let
  // go: Caps Lock goes on as the key goes down but off only as it comes up,
  // so asking after the press alone still finds it on. While it is said to
  // be on it is asked again every second, so that it never stays said so by
  // a key that did not come here.
  Timer { id: capsSoon; interval: 120; onTriggered: if (!capsAsk.running) capsAsk.running = true }
  Timer { interval: 1000; repeat: true; running: panel.shownNow && panel.capsOn; onTriggered: if (!capsAsk.running) capsAsk.running = true }
  Connections { target: panel; function onShownNowChanged() { panel.hoverAt = null; if (panel.shownNow) capsSoon.restart() } }

  // Big Type (Super + Z) over the list types into the line here: what it
  // shows as where the text is going, and the text arriving.
  function zone() {
    function two(v) { return ("0" + Math.round(v * 255).toString(16)).slice(-2) }
    var name = session && session.title ? String(session.title) : ""
    return { into: "sessions", title: "對話清單" + (name !== "" ? "：" + name : ""), tint: "#" + two(tint.r) + two(tint.g) + two(tint.b) }
  }
  function take(text, send) {
    field.forceActiveFocus()
    field.insert(field.cursorPosition, String(text).replace(/\s*\n\s*/g, " "))
    typed()
    if (send) enter()
  }

  function enter() {
    var text = naming ? field.text.trim() : withPlaces(field.text.trim())
    if (!session) { dismissed(); return }
    // What seems never to have arrived is said again by Enter alone.
    if (text === "" && lost && !naming && !session.draft) text = pending.text
    if (session.draft) {
      if (launching) return
      field.text = ""
      if (text === "") {
        // Nothing to ask: a window of its own.
        var alone = forkOf
        var aloneName = forkName
        starting = false
        forkOf = null
        if (alone) forked(alone, aloneName, "")
        else started("")
        return
      }
      var before = {}
      for (var b = 0; b < listed.length; b++) before[keyOf(listed[b])] = true
      keysBefore = before
      draftText = text
      launching = true
      starting = false
      launchTimeout.restart()
      sentNow.restart()
      if (forkOf) forked(forkOf, forkName, text)
      else started(text)
    } else if (naming) {
      renamed(session, text)
      naming = false
      field.text = ""
    } else if (session.closed || text === "" || (session.kept && !session.tmux && !session.asleep)) {
      picked(session)
    } else {
      var next = {}
      for (var key in sent) next[key] = sent[key]
      next[session.address || session.id] = { text: text, reply: String(session.reply || ""), last: String(session.last || ""), ran: false, at: Date.now() }
      sent = next
      sentAt = Date.now()
      now = sentAt
      said(session, text)
      forget(session)
      field.text = ""
      sentNow.restart()
    }
  }

  // The desktop is dimmed behind, which also hides the windows there
  // changing places for a moment when something is said.
  // Not when the panel is set to one side: that is to see what is behind.
  color: shownNow && !docked && !windowed ? Qt.rgba(0, 0, 0, 0.55) : "transparent"
  anchors { top: true; bottom: true; left: true; right: true }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !panel.shownNow || panel.yielding || panel.windowed ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
  WlrLayershell.namespace: "window-titles-sessions"

  onYieldingChanged: if (!yielding) { field.text = ""; field.forceActiveFocus() }

  // A click anywhere off the card leaves.
  MouseArea {
    anchors.fill: parent
    enabled: panel.shownNow && !panel.windowed
    onClicked: panel.dismissed()
  }

  // The window the card is in when it is one of the workspace's own
  // (Ctrl + K, Up): an ordinary window, which the compositor sets out with
  // the rest. Closing it puts the list away.
  FloatingWindow {
    id: win
    title: "Claude 對話清單"
    implicitWidth: 1100
    implicitHeight: 800
    color: Commons.Color.background
    onClosed: if (panel.shownNow && panel.windowed) panel.dismissed()
  }
  Binding { target: win; property: "visible"; value: panel.shownNow && panel.windowed }

  Rectangle {
    id: card
    visible: panel.shownNow
    // In the panel over the desktop, or in the window that is the workspace's.
    parent: panel.windowed ? win.contentItem : panel.contentItem
    // Drawn larger from the edge it stands at, so that edge stays put; a
    // window is filled from its corner.
    transformOrigin: panel.windowed ? Item.TopLeft : panel.side < 0 ? Item.Left : panel.side > 0 ? Item.Right : Item.Center
    x: panel.windowed ? 0 : (panel.side < 0 ? Style.space(20) : panel.side > 0 ? parent.width - width - Style.space(20) : Math.round((parent.width - width) / 2))
      + Math.max(-parent.width / 2, Math.min(parent.width / 2, panel.offX))
    y: panel.windowed ? 0 : Math.round((parent.height - height) / 2)
      + Math.max(-parent.height / 2 + Style.space(40), Math.min(parent.height / 2 - Style.space(40), panel.offY))
    // No wider than the list and a column that reads well: a line as long
    // as a phone's, not the screen's. A window is filled.
    scale: panel.zoom
    width: panel.windowed ? parent.width / panel.zoom : Math.min((parent.width - Style.space(40)) / panel.zoom, panel.listWidth + panel.readingWidth + Style.space(64))
    height: panel.windowed ? parent.height / panel.zoom : Math.min((parent.height - Style.space(56)) / panel.zoom, Style.space(700))
    color: Util.alpha(Commons.Color.background, panel.windowed ? 1 : panel.backOpacity)
    border.width: panel.windowed ? 0 : Math.max(1, Style.space(2))
    border.color: Commons.Color.foreground

    MouseArea { anchors.fill: parent; onClicked: field.forceActiveFocus() }

    // The top strip: hold and drag to move the card anywhere.
    MouseArea {
      id: grip
      enabled: !panel.windowed
      width: parent.width
      height: heading.y + heading.height + Style.space(8)
      cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
      property point start: Qt.point(0, 0)
      property real fromX: 0
      property real fromY: 0
      onPressed: function(mouse) {
        start = mapToItem(null, mouse.x, mouse.y)
        fromX = panel.offX
        fromY = panel.offY
        field.forceActiveFocus()
      }
      onPositionChanged: function(mouse) {
        if (!pressed) return
        var at = mapToItem(null, mouse.x, mouse.y)
        panel.liveX = fromX + at.x - start.x
        panel.liveY = fromY + at.y - start.y
      }
      onReleased: panel.keepPlace()
      onDoubleClicked: panel.homePlace()
    }

    Text {
      id: heading
      textFormat: Text.PlainText
      x: Style.space(20)
      y: Style.space(14)
      text: panel.glyphInbox + "  收件匣"
      color: Commons.Color.foreground
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      font.bold: true
    }

    // What is in it, as a mail client counts unread.
    Text {
      textFormat: Text.PlainText
      anchors.left: heading.right
      anchors.leftMargin: Style.space(14)
      anchors.baseline: heading.baseline
      text: !panel.sessions.length ? "空的，沒有開著的 Claude 對話"
        : (panel.newCount ? panel.newCount + " 封新回覆" : "沒有新回覆") + (panel.workingCount ? "　·　" + panel.workingCount + " 個在跑" : "")
      color: panel.newCount ? panel.lampDone : Util.alpha(Commons.Color.foreground, 0.55)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      font.bold: panel.newCount > 0
    }

    // What the Coolant card (the CPU temperature on the bar) has set going
    // in the background: tidying up, at the lowest priority. Read from the
    // jobs file it keeps; a job waiting on a program to stop says so.
    Text {
      id: tidyLine
      textFormat: Text.PlainText
      visible: panel.tidyText !== ""
      anchors.right: parent.right
      anchors.rightMargin: Style.space(20)
      anchors.baseline: heading.baseline
      width: Math.min(implicitWidth, parent.width * 0.45)
      elide: Text.ElideRight
      text: panel.tidyText
      color: panel.tidyActive ? "#f0c64a" : Util.alpha(Commons.Color.foreground, 0.55)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    ListView {
      id: list
      x: Style.space(12)
      y: heading.y + heading.height + Style.space(10)
      width: panel.listWidth
      height: imLine.y - y - Style.space(8)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      model: panel.shown
      // The row marked slides to the one gone to, a tray's name above it
      // left clear.
      highlightFollowsCurrentItem: false
      // Where it is to be is told by the chosen row itself: the list's own
      // idea of which row is current is lost each time the rows are remade.
      property int at: panel.at
      onAtChanged: positionViewAtIndex(at, ListView.Contain)
      onModelChanged: Qt.callLater(function() { list.positionViewAtIndex(list.at, ListView.Contain) })
      highlight: Rectangle {
        y: panel.markY
        width: list.width
        height: panel.rowHeight
        visible: panel.at >= 0
        color: Util.alpha(panel.tint, 0.22)
        Behavior on y { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: Style.duration(110) } }
      }

      delegate: Rectangle {
        id: row

        required property var modelData
        required property int index

        // A closed session has no window, and so no colour.
        readonly property color tint: modelData.closed || modelData.kept ? Util.alpha(Commons.Color.foreground, 0.62) : Qt.hsla(modelData.hue, 0.7, 0.66, 1)
        readonly property bool here: index === panel.at
        readonly property bool working: !modelData.closed && !!modelData.busy
        readonly property bool answered: !modelData.closed && !modelData.busy && !!modelData.done
        readonly property string saying: panel.preview(modelData)

        // The first row of a tray has the tray's name over it, and how many
        // are in it.
        readonly property string head: panel.headOf(index)
        readonly property real headHeight: head !== "" ? Style.font.caption + Style.space(16) : 0

        width: list.width
        height: panel.rowHeight + headHeight
        color: "transparent"
        Binding { target: panel; property: "markY"; value: row.y + row.headHeight; when: row.here }

        Text {
          textFormat: Text.PlainText
          visible: row.head !== ""
          x: Style.space(10)
          y: Style.space(9)
          text: row.head
          color: panel.trayAt(row.index) === "new" ? panel.lampDone : panel.trayAt(row.index) === "working" ? panel.lampWorking : Util.alpha(Commons.Color.foreground, 0.5)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Item {
        id: body
        y: row.headHeight
        width: parent.width
        height: panel.rowHeight

        MouseArea {
          anchors.fill: parent
          onClicked: { panel.goTo(row.index); field.forceActiveFocus() }
          onDoubleClicked: panel.picked(row.modelData)
        }

        // The face: a round in the window's colour, the name's first letter
        // in it.
        Rectangle {
          id: face
          x: Style.space(10)
          anchors.verticalCenter: parent.verticalCenter
          width: panel.rowHeight - Style.space(16)
          height: width
          // What state it is in is told by the face itself, as there is no
          // heading over the rows to say it: a round with a yellow ring
          // beating and three dots at its corner is at work; a green ring and
          // a tick is an answer not yet read; a plain round has been read; a
          // rounded square is in the background; an empty outline is closed.
          radius: row.modelData.kept && !row.modelData.closed ? Style.space(7) : width / 2
          color: row.modelData.closed ? "transparent" : Util.alpha(row.tint, 0.28)
          border.width: row.working || row.answered ? Math.max(2, Style.space(3)) : row.modelData.closed ? 1 : 0
          border.color: row.working ? Util.alpha(panel.lampWorking, panel.beat ? 1 : 0.35) : row.answered ? panel.lampDone : Util.alpha(Commons.Color.foreground, 0.35)

          Rectangle {
            id: badge
            visible: row.working || row.answered
            width: Math.round(face.width * 0.44)
            height: width
            radius: width / 2
            x: face.width - width * 0.72
            y: face.height - height * 0.72
            color: row.working ? panel.lampWorking : panel.lampDone
            border.width: Math.max(1, Style.space(2))
            border.color: Commons.Color.background
            Text {
              textFormat: Text.PlainText
              anchors.centerIn: parent
              text: row.working ? "⋯" : "✓"
              color: "#0f1720"
              font.family: Style.font.family
              font.pixelSize: Math.round(badge.height * 0.62)
              font.bold: true
              opacity: row.working && !panel.beat ? 0.45 : 1
            }
          }

          Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: panel.initial(row.modelData.title)
            color: row.tint
            font.family: panel.readingFamily
            font.pixelSize: Math.round(face.height * 0.46)
            font.bold: true
          }
        }

        Text {
          id: stamp
          textFormat: Text.PlainText
          anchors.right: parent.right
          anchors.rightMargin: Style.space(12)
          anchors.baseline: name.baseline
          text: row.modelData.closed || row.working ? "" : row.answered ? panel.ago(row.modelData.doneAt) : row.modelData.kept ? "背景" : ""
          color: row.answered ? panel.lampDone : Util.alpha(Commons.Color.foreground, 0.4)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: row.answered
        }

        Text {
          id: name
          textFormat: Text.PlainText
          x: face.x + face.width + Style.space(12)
          y: Math.round((parent.height - height - under.height - Style.space(4)) / 2)
          width: parent.width - x - stamp.width - Style.space(22)
          text: row.modelData.title
          elide: Text.ElideRight
          maximumLineCount: 1
          color: row.tint
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          // Unread is bold, as in any inbox.
          font.bold: row.answered || row.here
        }

        // An answer not yet read: a dot at the row's end, as a chat list
        // marks one.
        Rectangle {
          id: unread
          visible: row.answered
          width: Style.space(8)
          height: width
          radius: width / 2
          anchors.right: parent.right
          anchors.rightMargin: Style.space(12)
          anchors.verticalCenter: under.verticalCenter
          color: panel.lampDone
        }

        Text {
          id: under
          textFormat: Text.PlainText
          x: name.x
          y: name.y + name.height + Style.space(4)
          width: parent.width - x - Style.space(12) - (unread.visible ? unread.width + Style.space(8) : 0)
          text: row.saying
          elide: Text.ElideRight
          maximumLineCount: 1
          color: row.working ? panel.lampWorking : Util.alpha(Commons.Color.foreground, row.answered ? 0.92 : 0.5)
          font.family: panel.readingFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: row.answered
          opacity: row.working && !panel.beat ? 0.4 : 1
        }

        // A row is chosen by a click, anywhere on it, and not by the
        // pointer passing over: the list changed what was on show under a
        // hand only on its way somewhere else.
        }
      }
    }

    // The chosen session: its name, then what was asked and answered, its end
    // in view.
    Row {
      id: imLine
      x: list.x + Style.space(8)
      y: hint.y - height - Style.space(12)
      spacing: Style.space(10)
      Rectangle {
        visible: panel.capsOn
        anchors.verticalCenter: parent.verticalCenter
        width: capsWord.implicitWidth + Style.space(14)
        height: capsWord.implicitHeight + Style.space(6)
        radius: Style.space(4)
        color: "#ffb36c"
        Text {
          id: capsWord
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: "大寫鎖定開著"
          color: "#0f1720"
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }
    }

    Item {
      id: talk
      x: list.x + list.width + Style.space(16)
      y: list.y
      width: parent.width - x - Style.space(16)
      height: hint.y - y - Style.space(10)

      Text {
        id: talkTitle
        textFormat: Text.PlainText
        width: parent.width - talkPlace.width - Style.space(12) - (talkClose.visible ? talkClose.width + Style.space(10) : 0) - (talkRead.visible ? talkRead.width + Style.space(10) : 0)
        text: panel.session ? panel.session.title : ""
        elide: Text.ElideRight
        maximumLineCount: 1
        color: panel.tint
        font.family: Style.font.family
        font.pixelSize: Math.round(Style.font.body * 1.35)
        font.bold: true
      }

      Text {
        id: talkPlace
        textFormat: Text.PlainText
        anchors.right: talkRead.visible ? talkRead.left : talkClose.visible ? talkClose.left : parent.right
        anchors.rightMargin: talkRead.visible || talkClose.visible ? Style.space(10) : 0
        anchors.baseline: talkTitle.baseline
        text: panel.copied ? "已複製" : panel.justIn ? "✓ 回覆來了" : panel.session ? panel.session.where : ""
        color: panel.copied ? panel.tint : panel.justIn ? panel.lampDone : Util.alpha(Commons.Color.foreground, 0.5)
        font.bold: panel.justIn
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      // Marks the answer on show as read, as Ctrl + R does. There only while
      // it is unread, in the colour an unread answer has in the list.
      Rectangle {
        id: talkRead
        visible: panel.toRead
        anchors.right: talkClose.visible ? talkClose.left : parent.right
        anchors.rightMargin: talkClose.visible ? Style.space(10) : 0
        anchors.verticalCenter: talkTitle.verticalCenter
        width: readMark.implicitWidth + Style.space(18)
        height: talkClose.height
        radius: Style.space(4)
        color: readArea.containsMouse ? panel.lampDone : Util.alpha(panel.lampDone, 0.16)
        border.width: 1
        border.color: panel.lampDone

        Text {
          id: readMark
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: "✓ 標為已讀　Ctrl+R"
          color: readArea.containsMouse ? "#0f1720" : panel.lampDone
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }
        MouseArea {
          id: readArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { panel.markRead(); field.forceActiveFocus() }
        }
      }

      // Closes the chosen session, as Ctrl + W does: asked twice if it is at
      // work, the cross turning to the warning colour for the second.
      Rectangle {
        id: talkClose
        readonly property bool asking: !!panel.session && panel.sure !== "" && panel.sure === (panel.session.address || panel.session.id)
        visible: !!panel.session && !panel.session.closed
        anchors.right: parent.right
        anchors.verticalCenter: talkTitle.verticalCenter
        width: asking ? closeMark.implicitWidth + Style.space(16) : height
        height: Math.round(Style.font.body * 1.7)
        radius: Style.space(4)
        color: asking ? Commons.Color.urgent : closeArea.containsMouse ? Util.alpha(Commons.Color.foreground, 0.16) : "transparent"
        border.width: 1
        border.color: asking ? Commons.Color.urgent : Util.alpha(Commons.Color.foreground, closeArea.containsMouse ? 0.6 : 0.3)

        Text {
          id: closeMark
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: talkClose.asking ? "還在跑，再按一次關掉" : "✕"
          color: talkClose.asking ? Commons.Color.background : Util.alpha(Commons.Color.foreground, closeArea.containsMouse ? 1 : 0.6)
          font.family: Style.font.family
          font.pixelSize: talkClose.asking ? Style.font.caption : Style.font.bodySmall
          font.bold: talkClose.asking
        }
        MouseArea {
          id: closeArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: { panel.closeChosen(); field.forceActiveFocus() }
        }
      }

      Rectangle {
        id: rule
        y: talkTitle.height + Style.space(8)
        width: parent.width
        height: Math.max(1, Style.space(2))
        clip: true
        // The line under the name says where what was said has got to: a
        // short light running along it while on its way, the whole line
        // breathing once the session is at work, and still and in the
        // warning colour if it seems never to have arrived.
        color: panel.justIn ? panel.lampDone : panel.lost ? Commons.Color.urgent : panel.atWork ? panel.tint : Util.alpha(panel.tint, 0.5)

        opacity: panel.atWork && !panel.beat ? 0.4 : 1

        Rectangle {
          visible: panel.shownNow && panel.onItsWay
          width: parent.width * 0.18
          height: parent.height
          color: Commons.Color.foreground
          NumberAnimation on x {
            running: panel.shownNow && panel.onItsWay
            loops: Animation.Infinite
            from: -rule.width * 0.18
            to: rule.width
            duration: 1100
          }
        }
      }

      Flickable {
        id: view
        y: rule.y + rule.height + Style.space(10)
        width: parent.width
        height: entry.y - y - Style.space(10)
        clip: true
        contentHeight: words.height
        boundsBehavior: Flickable.StopAtBounds

        function toEnd() { contentY = Math.max(0, contentHeight - height) }
        // An answer is read from its start, where its conclusion is; with
        // something just said from here on its way, the end is in view.
        // With something said and not yet answered, that is at the top,
        // as the newest turn of a chat is, and under it that it is at work;
        // the answer before it is a scroll up.
        function settle() { if (panel.stale && saidCard.visible) contentY = Math.max(0, Math.min(saidCard.y, contentHeight - height)); else if (panel.stale) toEnd(); else if (panel.readThrough[panel.chosenKey] === panel.shownReply && panel.shownKey === panel.chosenKey) toEnd(); else contentY = 0 }
        // An answer read down to its end is at its end the next time it is
        // come to; scrolled back up, or with another answer, it is at its start.
        // Whether the answer on show is one read to its end.
        function held() {
          return !panel.stale && panel.chosenKey !== "" && panel.shownKey === panel.chosenKey && panel.readThrough[panel.chosenKey] === panel.shownReply
        }
        // Taken down as it is scrolled, and once more as the view comes to
        // rest: End pressed while an answer was still being laid out was
        // not taken down at all.
        function note() {
          if (panel.unsettled || !panel.shownNow || panel.stale || panel.chosenKey === "" || panel.shownKey !== panel.chosenKey) return
          if (!panel.session || String(panel.session.reply || "") !== panel.shownReply) return
          var through = contentHeight > height + 1 && contentY >= contentHeight - height - Style.space(8)
          var was = panel.readThrough[panel.chosenKey] === panel.shownReply
          if (through === was) return
          var next = Object.assign({}, panel.readThrough)
          if (through) next[panel.chosenKey] = panel.shownReply
          else delete next[panel.chosenKey]
          panel.readThrough = next
        }
        onContentYChanged: note()
        // The line typed into growing takes height from the view: an answer
        // at its end stays at its end.
        onHeightChanged: if (!panel.unsettled && held()) toEnd()
        function nudge(direction) {
          contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + direction * panel.readingSize * 5))
        }
        function page(direction) {
          contentY = Math.max(0, Math.min(Math.max(0, contentHeight - height), contentY + direction * height * 0.8))
        }
        // As another answer comes on show, and while it is being laid out,
        // it goes to where it is read from. After that where it has been
        // scrolled to is left alone, but for one read to its end: what is
        // laid out late under it is not to leave it short of its end.
        onContentHeightChanged: if (panel.following) toEnd(); else if (panel.unsettled) settle(); else if (held()) toEnd()

        Column {
          id: words
          width: Math.min(view.width, panel.readingWidth)
          // The blocks of an answer bring their own room under them.
          spacing: Style.space(8)
          transform: Translate { id: wordsRise }
          ParallelAnimation {
            id: arrived
            NumberAnimation { target: words; property: "opacity"; from: 0.25; to: 1; duration: Style.duration(140); easing.type: Easing.OutQuad }
            NumberAnimation { target: wordsRise; property: "y"; from: Style.space(6); to: 0; duration: Style.duration(140); easing.type: Easing.OutCubic }
          }

          // What was asked: to the right, as one's own side of a chat is, no
          // wider than its words, so whose turn each piece is shows at a glance.
          Rectangle {
            visible: !!panel.session && !panel.session.closed && panel.askedText !== "" && !panel.stale
            width: asked.width + Style.space(24)
            x: parent.width - width
            height: asked.height + Style.space(18)
            radius: Style.space(8)
            color: Util.alpha(panel.tint, 0.18)

            Text {
              id: asked
              textFormat: Text.PlainText
              x: Style.space(12)
              y: Style.space(9)
              width: Math.min(implicitWidth, words.width * 0.82 - Style.space(24))
              wrapMode: Text.Wrap
              text: panel.withMarks(panel.askedText)
              color: Util.alpha(Commons.Color.foreground, 0.9)
              font.family: panel.readingFamily
              font.pixelSize: panel.readingSize - 1
              lineHeight: 1.35
            }
          }

          // Its opening paragraph, larger, as an article's lead is: read that
          // and the rest is known to be worth reading or not.
          TextEdit {
            id: leadWords
            visible: text !== ""
            width: parent.width
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.RichText
            readOnly: true
            selectByMouse: true
            activeFocusOnPress: false
            selectionColor: Util.alpha(panel.tint, 0.4)
            selectedTextColor: Commons.Color.foreground
            onSelectedTextChanged: panel.selected(this)
            onLinkActivated: function(link) { panel.follow(link) }
            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.NoButton
              cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
            }
            text: panel.leadHtml
            color: Commons.Color.foreground
            font.family: panel.readingFamily
            font.pixelSize: panel.readingSize
          }

          // What it answered, set out as written: headings, lists, tables.
          TextEdit {
            id: bodyWords
            visible: text !== ""
            width: parent.width
            wrapMode: TextEdit.Wrap
            readOnly: true
            selectByMouse: true
            activeFocusOnPress: false
            selectionColor: Util.alpha(panel.tint, 0.4)
            selectedTextColor: Commons.Color.foreground
            onSelectedTextChanged: panel.selected(this)
            onLinkActivated: function(link) { panel.follow(link) }
            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.NoButton
              cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
            }
            // Always rich text: a TextEdit going from rich to plain after its
            // words changed shows them as the HTML Qt made of them. The
            // lines below that are not an answer have no markup in them.
            textFormat: TextEdit.RichText
            text: !panel.session ? ""
              : panel.session.closed ? "這個對話已經關閉。按 Enter 把它接回來。"
              : panel.session.reply ? panel.bodyHtml
              : panel.session.draft ? (panel.launching ? "" : panel.forkOf ? "從「" + (panel.forkOf.title || "對話") + "」分出來的新對話：那邊聊過的它都記得，從這裡各走各的，原本那個不受影響。在下面打第一句話，按 Enter 就在背景開始。" : "新對話。在下面打第一句話，按 Enter 就在背景開始。")
              : panel.askedBelow !== "" || panel.session.busy ? ""
              : "還沒有回覆可以顯示。"
            color: panel.session && !panel.session.closed && panel.session.reply ? Commons.Color.foreground : Util.alpha(Commons.Color.foreground, 0.5)
            font.family: panel.readingFamily
            font.pixelSize: panel.readingSize
            onTextChanged: if (panel.unsettled) view.settle()
          }

          // A question it ends on is waiting for an answer: in the session's
          // colour, the one thing here that is.
          TextEdit {
            id: asksWords
            visible: text !== ""
            width: parent.width
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.RichText
            readOnly: true
            selectByMouse: true
            activeFocusOnPress: false
            selectionColor: Util.alpha(panel.tint, 0.4)
            selectedTextColor: Commons.Color.foreground
            onSelectedTextChanged: panel.selected(this)
            onLinkActivated: function(link) { panel.follow(link) }
            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.NoButton
              cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.IBeamCursor
            }
            text: panel.asksHtml
            color: panel.tint
            font.family: panel.readingFamily
            font.pixelSize: panel.readingSize
            font.bold: true
          }

          // What was just said from here, on its way.
          Rectangle {
            id: saidCard
            visible: panel.askedBelow !== ""
            width: saidText.width + Style.space(24)
            x: parent.width - width
            height: saidText.height + Style.space(14)
            radius: Style.space(8)
            color: Util.alpha(panel.tint, 0.18)
            // It comes up from the line it was typed in, as it is sent.
            transform: Translate { id: saidRise }

            Text {
              id: saidText
              textFormat: Text.PlainText
              x: Style.space(12)
              y: Style.space(7)
              width: Math.min(implicitWidth, words.width * 0.82 - Style.space(24))
              wrapMode: Text.Wrap
              text: panel.withMarks(panel.askedBelow)
              color: Commons.Color.foreground
              font.family: panel.readingFamily
              font.pixelSize: panel.readingSize - 1
            }
          }

          // What it is writing right now, as its terminal has it: plain, and
          // set as an answer is once it is whole.
          Text {
            id: liveWords
            visible: text !== ""
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: panel.writing
            color: panel.wordsColor
            font.family: panel.readingFamily
            font.pixelSize: panel.readingSize
            lineHeight: 1.45
          }

          // That it is at work, as the other side's bubble in a chat: a bare
          // word at the pane's edge stands beside the list and reads as a
          // note on the row next to it there.
          Rectangle {
            id: atWorkNote
            visible: atWorkWord.text !== ""
            width: atWorkWord.width + Style.space(24)
            height: atWorkWord.height + Style.space(14)
            radius: Style.space(8)
            color: Util.alpha(atWorkWord.color, 0.14)

            Text {
              id: atWorkWord
              textFormat: Text.PlainText
              x: Style.space(12)
              y: Style.space(7)
              width: Math.min(implicitWidth, words.width - Style.space(24))
              elide: Text.ElideMiddle
              maximumLineCount: 1
              text: !panel.session || panel.session.closed ? "" : panel.lost ? "好像沒送到，按 Enter 再送一次" : panel.waiting !== "" && !panel.pending.ran ? "送出中…" : panel.session.busy || panel.waiting !== "" ? "● " + panel.session.title + " 在跑…" : ""
              color: panel.lost || (panel.waiting !== "" && !panel.pending.ran) ? panel.tint : panel.lampWorking
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.weight: Font.DemiBold
            }
          }
          // Room under what was said, for it to stand at the top.
          Item {
            width: 1
            height: panel.stale && saidCard.visible ? Math.max(0, view.height - saidCard.height - atWorkNote.height - words.spacing * 3 - (liveWords.visible ? liveWords.height + words.spacing : 0)) : 0
          }
        }
      }

      // The line to type in, as at the foot of a session.
      Rectangle {
        id: entry
        y: parent.height - height
        width: parent.width
        height: field.height + Style.space(20)
        color: "transparent"
        border.width: Math.max(1, Style.space(2))
        border.color: panel.naming ? Commons.Color.foreground : panel.tint

        // The moment of sending: the line it was typed in lights for an
        // instant, and what was said rises into place above.
        Rectangle {
          id: sentLight
          anchors.fill: parent
          color: panel.tint
          opacity: 0
        }
        ParallelAnimation {
          id: sentNow
          NumberAnimation { target: sentLight; property: "opacity"; from: 0.35; to: 0; duration: Style.duration(380); easing.type: Easing.OutQuad }
          NumberAnimation { target: saidRise; property: "y"; from: Style.space(18); to: 0; duration: Style.duration(220); easing.type: Easing.OutCubic }
          NumberAnimation { target: saidCard; property: "opacity"; from: 0; to: 1; duration: Style.duration(220) }
        }

        Text {
          id: prompt
          textFormat: Text.PlainText
          x: Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          text: panel.naming ? "改名" : panel.glyphSent
          color: panel.naming ? Util.alpha(Commons.Color.foreground, 0.7) : panel.tint
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }

        Text {
          textFormat: Text.PlainText
          x: field.x
          anchors.verticalCenter: parent.verticalCenter
          visible: field.text === "" && field.preeditText === ""
          text: !panel.session ? ""
            : panel.session.draft ? (panel.launching ? "啟動中，幾秒後就能接著說…" : panel.forkOf ? "接著想聊什麼？　留空按 Enter 改開一個視窗" : "第一句要問什麼？　留空按 Enter 改開一個視窗")
            : panel.naming ? "給這個對話取個名字，留空就用回 Claude 取的"
            : panel.session.closed ? "Enter 把它接回來"
            : panel.session.kept && !panel.session.tmux && !panel.session.asleep ? "Enter 開一個視窗接回它"
            : panel.session.kept ? "跟它說…　留空按 Enter 開一個視窗看它"
            : panel.lost ? "剛剛那句好像沒送到，按 Enter 再送一次"
            : panel.sure !== "" ? "還在跑，再按一次 Ctrl+W 才關"
            : "跟它說…　留空按 Enter 前往"
          color: Util.alpha(Commons.Color.foreground, 0.38)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        TextInput {
          id: field
          x: prompt.x + prompt.width + Style.space(10)
          width: parent.width - x - Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          focus: true
          clip: true
          maximumLength: panel.naming ? 60 : 4000
          color: Commons.Color.foreground
          selectionColor: Util.alpha(Commons.Color.foreground, 0.3)
          font.family: panel.readingFamily
          font.pixelSize: panel.readingSize
          onTextEdited: { panel.typed(); panel.keep() }
          // Composing with an input method edits nothing until a word is
          // taken, and its keys never reach Keys.onPressed: without this the
          // sessions are read again every few seconds all through it, which
          // is felt in the typing.
          onPreeditTextChanged: { panel.typed(); panel.keyAt = Date.now() }

          Keys.priority: Keys.BeforeItem
          Keys.onReleased: function(event) { if (event.key === Qt.Key_CapsLock) capsSoon.restart() }
          Keys.onPressed: function(event) {
            // Any key, not only typing, puts off the next reading of the
            // sessions: it is felt in going down the list as much.
            panel.typed()
            panel.keyAt = Date.now()
            if (event.key === Qt.Key_CapsLock) capsSoon.restart()
            var control = (event.modifiers & Qt.ControlModifier) !== 0
            var handled = true
            if (panel.more) {
              // One of the rarer things, by its letter; any other key backs out.
              panel.more = false
              if (event.key === Qt.Key_R && panel.session && !panel.session.draft) {
                panel.naming = true
                field.text = panel.session.named ? panel.session.title : ""
              } else if (event.key === Qt.Key_F) {
                panel.fork()
              } else if (event.key === Qt.Key_Left) {
                panel.set("panelSide", -1)
              } else if (event.key === Qt.Key_Right) {
                panel.set("panelSide", 1)
              } else if (event.key === Qt.Key_Down) {
                panel.set("panelSide", 0)
              } else if (event.key === Qt.Key_Up) {
                panel.set("panelSide", 2)
              } else if (event.key === Qt.Key_X) {
                panel.closeChosen()
              } else if (event.key === Qt.Key_H) {
                panel.withClosed = !panel.withClosed
                panel.arrange()
              } else if (event.key === Qt.Key_S) {
                panel.answersFirst = !panel.answersFirst
                panel.arrange()
              }
            } else if (event.key === Qt.Key_Escape) {
              if (panel.starting) panel.undraft()
              else if (panel.naming) { panel.naming = false; field.text = "" }
              else if (field.text !== "") { field.text = ""; panel.forget(panel.session) }
              // A window stays: it is closed as any window is, or by Super + U.
              else if (!panel.windowed) panel.dismissed()
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              panel.enter()
            } else if (event.key === Qt.Key_Tab) {
              panel.nextFinished()
            } else if (event.key === Qt.Key_Backtab) {
              panel.goBack()
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
              // The arrows alone go to the next session: going down the
              // list is what they are reached for, and Alt with them was
              // found awkward. With Alt they move the answer a few lines;
              // Page Up and Page Down move it a page. (Super with an arrow
              // is Hyprland's, and never gets here.)
              var step = event.key === Qt.Key_Down ? 1 : -1
              if (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) view.nudge(step)
              else panel.choose(step)
            } else if (event.key === Qt.Key_PageUp) {
              view.page(-1)
            } else if (event.key === Qt.Key_PageDown) {
              view.page(1)
            } else if (event.key === Qt.Key_End && (control || field.text === "")) {
              // With nothing typed, Home and End are the answer's; with
              // something typed they are the line's, and Ctrl takes them back.
              view.toEnd()
            } else if (event.key === Qt.Key_Home && (control || field.text === "")) {
              view.contentY = 0
            } else if (control && event.key === Qt.Key_V && panel.helper !== "") {
              if (!clip.running) clip.running = true
            } else if (event.key === Qt.Key_Backspace && field.selectedText === "" && /\[圖\d+\]$/.test(field.text.slice(0, field.cursorPosition))) {
              // A picture's mark goes in one piece: half of one names nothing.
              var mark = field.text.slice(0, field.cursorPosition).match(/\[圖\d+\]$/)[0]
              field.remove(field.cursorPosition - mark.length, field.cursorPosition)
              panel.keep()
            } else if (control && (event.key === Qt.Key_Equal || event.key === Qt.Key_Plus)) {
              panel.larger(0.1)
            } else if (control && event.key === Qt.Key_Minus) {
              panel.larger(-0.1)
            } else if (control && event.key === Qt.Key_0) {
              panel.set("panelZoom", 1)
            } else if (control && event.key === Qt.Key_BracketRight) {
              panel.solid(0.04)
            } else if (control && event.key === Qt.Key_BracketLeft) {
              panel.solid(-0.04)
            } else if (control && event.key === Qt.Key_R) {
              panel.markRead()
            } else if (control && event.key === Qt.Key_N) {
              panel.draft()
            } else if (control && event.key === Qt.Key_W) {
              panel.closeChosen()
            } else if (control && event.key === Qt.Key_K) {
              panel.more = true
            } else {
              handled = false
            }
            event.accepted = handled
          }
        }
      }
    }

    // The keys, one word group each, so that a card narrower than the whole
    // line takes a second row and no key is cut in two or runs past the edge.
    Flow {
      id: hint
      x: Style.space(20)
      y: parent.height - height - Style.space(12)
      width: parent.width - x * 2
      spacing: Style.space(4)
      // Day to day only the two things done most and the two ways out; the
      // rest is one key away (Ctrl + K), where the letters that act there
      // stand bright and the keys of the list itself, for looking up, dim.
      readonly property var acting: ("R 改名　　F 分岔出新對話　　X 關掉這個視窗　　S " + (panel.answersFirst ? "在跑的排上面" : "新回覆排上面") + "　　H " + (panel.withClosed ? "收起" : "顯示") + "已關閉的對話" + (panel.closedCount ? "（" + panel.closedCount + "）" : "") + "　　← → 靠左靠右看後面　　↑ 變成工作區的視窗　　↓ 回中間　　Ctrl+= Ctrl+- 放大縮小　　Ctrl+] Ctrl+[ 底色濃淡　　其他鍵返回").split("　　")
      readonly property var everyday: ["↑↓ 換對話", "Alt+↑↓ 捲回覆", "Ctrl+R 已讀", "Shift+Tab 回剛剛那個", "Ctrl+N 新對話", "Ctrl+W 關掉", "Enter 沒打字就前往"]
      readonly property var keys: panel.more
        ? acting.map(function (t) { return { text: t, dim: false } }).concat(everyday.map(function (t) { return { text: t, dim: true } }))
        : ["Enter 回覆", "Tab 下個沒讀的", "拖上緣移動", "Ctrl+滾輪 縮放", "Ctrl+K 全部按鍵", "Esc 離開"].map(function (t) { return { text: t, dim: true } })
      Repeater {
        model: hint.keys
        Text {
          required property var modelData
          textFormat: Text.PlainText
          text: modelData.text
          rightPadding: Style.space(20)
          color: modelData.dim ? Util.alpha(Commons.Color.foreground, 0.45) : Commons.Color.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }

    // Ctrl + the wheel, anywhere on the card: larger or smaller. Without
    // Ctrl the wheel goes on to what is under it.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.NoButton
      onWheel: function(wheel) {
        if (!(wheel.modifiers & Qt.ControlModifier)) { wheel.accepted = false; return }
        panel.larger(wheel.angleDelta.y > 0 ? 0.1 : -0.1)
      }
    }
  }

  Timer { interval: 1000; running: panel.waiting !== ""; repeat: true; onTriggered: panel.now = Date.now() }

  Component.onCompleted: field.forceActiveFocus()
}
