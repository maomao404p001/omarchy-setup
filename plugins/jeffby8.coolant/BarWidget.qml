import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The CPU's temperature on the bar, always: green while cool, amber as it
// nears the limit, and red once it has run hot for a while or one program has
// hogged the CPU. A click opens a card under it: what there is to deal with
// and a button to agree, when there is something, and always what this machine
// is, each part scored with a line on what that means. monitor.py does the
// watching and only ever reports. Under "優化" the card lists what could use
// tidying (caches, logs, a plugin's leftover helpers: optimize.py); a click
// does it in the background, and one in use is asked about and then waits
// for it to stop. The jobs show here and in the sessions inbox (Super + U).
BarWidget {
  id: root
  moduleName: "jeffby8.coolant"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // "ok", "hot" (over the limit for a while) or "hog" (one program, for long).
  property string level: "ok"
  property int degrees: 0
  property int limit: 80
  property string reason: ""
  property string remedy: ""
  property string remedyKind: "none"
  property var machine: null
  property var today: null
  // What is open now, read each time the card opens.
  property var usage: null
  property bool popupOpen: false
  // What optimize.py found, read each time the card opens: { items, jobs }.
  property var tidy: null
  // The jobs running in the background, read live from jobs.json.
  property var jobs: []
  // A busy item clicked: its id, asked about before anything is done.
  property string askingId: ""
  // The one-click button was pressed while some items are in use.
  property bool askingAll: false
  property bool showAll: false
  property bool showMachine: false
  readonly property var tidyItems: tidy && Array.isArray(tidy.items) ? tidy.items.slice(0, 40) : []
  readonly property var needed: tidyItems.filter(function(item) { return item && item.need })
  readonly property var activeJobs: jobs.filter(function(job) { return job && (job.state === "queued" || job.state === "waiting" || job.state === "running") })

  // Amber starts this far under the limit.
  readonly property int warmBand: 12
  readonly property color cool: "#6ce5b0"
  readonly property color warm: "#ffb36c"
  readonly property color hot: "#ff6b6b"
  readonly property color tint: root.level !== "ok" || root.degrees >= root.limit ? root.hot
    : root.degrees >= root.limit - root.warmBand ? root.warm : root.cool

  function scriptPath(name) { return Qt.resolvedUrl(name).toString().replace(/^file:\/\//, "") }
  function close() { popupOpen = false }

  function scoreColor(score) { return score <= 1 ? root.hot : score === 2 ? root.warm : root.cool }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function readAlert(line) {
    var alert = null
    try { alert = JSON.parse(line) } catch (error) { return }
    if (!alert || typeof alert !== "object") return
    root.level = alert.level === "hot" || alert.level === "hog" ? alert.level : "ok"
    root.degrees = typeof alert.temp === "number" ? Math.round(alert.temp) : 0
    root.limit = typeof alert.limit === "number" && alert.limit > 0 ? Math.round(alert.limit) : 80
    root.reason = typeof alert.reason === "string" ? alert.reason.slice(0, 120) : ""
    root.remedy = typeof alert.label === "string" ? alert.label.slice(0, 120) : ""
    root.remedyKind = typeof alert.action === "string" ? alert.action : "none"
  }

  function readJson(text) {
    try {
      var parsed = JSON.parse(text)
      return parsed && typeof parsed === "object" ? parsed : null
    } catch (error) {
      return null
    }
  }

  // The machine does not change while the shell runs, so it is read once,
  // the first time the card opens; today's hottest is read each time.
  onPopupOpenChanged: {
    if (!popupOpen) return
    if (!root.machine && !specs.running) specs.running = true
    todayFile.reload()
    if (!usageProc.running) usageProc.running = true
    root.askingId = ""
    root.askingAll = false
    root.showAll = false
    root.scan()
  }

  function scan() { if (!tidyProc.running) tidyProc.running = true }
  function jobOf(id) {
    for (var i = 0; i < root.jobs.length; i++) if (root.jobs[i] && root.jobs[i].id === id) return root.jobs[i]
    return null
  }
  function isActive(job) { return !!job && (job.state === "queued" || job.state === "waiting" || job.state === "running") }
  // A click on an item to tidy: at once when nothing is using it; asked
  // first when something is, and then done only once that has stopped.
  function optimize(item, confirmed) {
    if (!item || root.isActive(root.jobOf(item.id))) return
    if (item.busy && !confirmed) { root.askingId = item.id; return }
    root.askingId = ""
    startProc.command = ["python3", "-I", root.scriptPath("optimize.py"), "start", String(item.id)].concat(item.busy ? ["wait"] : [])
    startProc.running = true
  }
  // One click, all of it: asked first when any of them is in use.
  readonly property var neededIdle: needed.filter(function(item) { return !item.busy && !root.isActive(root.jobOf(item.id)) })
  readonly property var neededBusy: needed.filter(function(item) { return !!item.busy && !root.isActive(root.jobOf(item.id)) })
  function optimizeAll(mode) {
    // mode: "" asks if need be, "wait" includes the busy ones, "idle" leaves them.
    if (root.neededIdle.length + root.neededBusy.length === 0) return
    if (mode === "" && root.neededBusy.length) { root.askingAll = true; root.askingId = ""; return }
    root.askingAll = false
    root.askingId = ""
    if (mode === "idle" && !root.neededIdle.length) return
    startProc.command = ["python3", "-I", root.scriptPath("optimize.py"), "start", "all"].concat(mode === "wait" ? ["wait"] : [])
    startProc.running = true
  }
  function busyNames(items) {
    return items.map(function(item) { return String(item.busy).slice(0, 20) }).filter(function(name, i, all) { return all.indexOf(name) === i }).join("、")
  }
  // Finished lately, for the one line under the list.
  readonly property var recentJobs: jobs.filter(function(job) { return job && (job.state === "done" || job.state === "failed") }).slice(-4)
  function jobText(job) {
    var state = job.state === "done" ? strings.t("tidy.done") : job.state === "failed" ? strings.t("tidy.failed")
      : job.state === "waiting" ? strings.t("tidy.waiting") : strings.t("tidy.running")
    return state + (job.note ? " · " + String(job.note).slice(0, 80) : "")
  }
  function jobColor(job) {
    return job.state === "failed" ? root.hot : job.state === "done" ? root.cool : root.warm
  }

  function gigabytes(megabytes) {
    return Commons.I18n.formatNumber(Math.round(megabytes / 102.4) / 10, 1)
  }

  Process {
    id: monitor
    command: ["python3", "-I", root.scriptPath("monitor.py")]
    running: true
    // Every screen's bar runs its own monitor.py; all of them show the one
    // alert.json, so the bars always agree.
    stdout: SplitParser { onRead: function(line) { alertFile.reload() } }
  }

  FileView {
    id: alertFile
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/coolant/alert.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: root.readAlert(text())
  }

  Process {
    id: specs
    command: ["python3", "-I", root.scriptPath("specs.py")]
    stdout: StdioCollector { onStreamFinished: root.machine = root.readJson(text) }
  }

  Process {
    id: usageProc
    command: ["python3", "-I", root.scriptPath("usage.py")]
    stdout: StdioCollector { onStreamFinished: root.usage = root.readJson(text) }
  }

  Process {
    id: tidyProc
    command: ["python3", "-I", root.scriptPath("optimize.py"), "scan"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.tidy = root.readJson(text)
        if (root.tidy && Array.isArray(root.tidy.jobs)) root.jobs = root.tidy.jobs.slice(0, 30)
      }
    }
  }

  Process {
    id: startProc
    stdout: StdioCollector { onStreamFinished: { jobsFile.reload(); root.scan() } }
  }

  FileView {
    id: jobsFile
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/coolant/jobs.json"
    printErrors: false
    watchChanges: true
    onFileChanged: reload()
    onLoaded: {
      var parsed = root.readJson(text())
      root.jobs = parsed && Array.isArray(parsed.jobs) ? parsed.jobs.slice(0, 30) : []
    }
    onLoadFailed: root.jobs = []
  }

  // A job finishing changes what there is to tidy.
  onActiveJobsChanged: if (root.popupOpen) root.scan()

  FileView {
    id: todayFile
    path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/coolant/today.json"
    printErrors: false
    onLoaded: root.today = root.readJson(text())
    onLoadFailed: root.today = null
  }

  ShellIpc {
    target: "coolant"
    function toggle(): void { root.popupOpen = !root.popupOpen }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // A broom while something is being tidied in the background.
    text: (root.degrees > 0 ? (root.level === "ok" ? "" : "\u{F0238} ") + root.degrees + "°" : "")
      + (root.activeJobs.length ? " \u{F00E2}" : "")
    foreground: root.tint
    useActiveColor: false
    tooltipText: root.popupOpen ? "" : root.level === "hot" ? strings.t("tooltip.hot").arg(Commons.I18n.formatNumber(root.degrees)).arg(root.reason)
      : root.level === "hog" ? strings.t("tooltip.hog").arg(root.reason)
      : strings.t("tooltip.ok").arg(Commons.I18n.formatNumber(root.degrees)).arg(Commons.I18n.formatNumber(root.limit))
    onPressed: function() { root.popupOpen = !root.popupOpen }
  }

  component Line: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    wrapMode: Text.Wrap
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(10)

      // A section's name, small and quiet, with a rule running on from it;
      // whatever acts on the section sits at the right end.
      component Section: Item {
        id: section
        property string title: ""
        property string side: ""
        property color sideColor: Commons.Color.popups.text
        default property alias extra: tail.data
        width: column.width
        height: Math.max(name.implicitHeight, tail.height)
        Line {
          id: name
          anchors.verticalCenter: parent.verticalCenter
          text: section.title
          font.pixelSize: Style.font.caption
          font.bold: true
          opacity: 0.55
        }
        Line {
          id: sideText
          anchors.left: name.right
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          visible: text !== ""
          text: section.side
          color: section.sideColor
          font.pixelSize: Style.font.caption
        }
        Rectangle {
          anchors.left: (sideText.visible ? sideText : name).right
          anchors.leftMargin: Style.space(8)
          anchors.right: tail.left
          anchors.rightMargin: tail.width > 0 ? Style.space(8) : 0
          anchors.verticalCenter: parent.verticalCenter
          height: 1
          color: Commons.Color.popups.border
          opacity: 0.5
        }
        Item {
          id: tail
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          // Only what is on show takes room: a hidden button leaves none.
          width: { var w = 0; for (var i = 0; i < visibleChildren.length; i++) w = Math.max(w, visibleChildren[i].width); return w }
          height: { var h = 0; for (var i = 0; i < visibleChildren.length; i++) h = Math.max(h, visibleChildren[i].height); return h }
        }
      }

      // A small text that acts when clicked.
      component Link: Line {
        id: link
        signal clicked()
        font.pixelSize: Style.font.caption
        opacity: linkArea.containsMouse ? 1 : 0.6
        wrapMode: Text.NoWrap
        MouseArea {
          id: linkArea
          anchors.fill: parent
          anchors.margins: -Style.space(4)
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: link.clicked()
        }
      }

      // What there is to deal with, when the light is red.
      Column {
        visible: root.level !== "ok"
        width: parent.width
        spacing: Style.space(6)

        Line { width: parent.width; text: root.reason; color: root.hot; font.bold: true }
        Line { width: parent.width; text: strings.t("card.remedy").arg(root.remedy) }
        Row {
          spacing: Style.space(8)
          Button {
            visible: root.remedyKind !== "none"
            text: strings.t("card.agree")
            bordered: true
            onClicked: { root.bar.run(Util.shellQuote(root.scriptPath("coolant.sh")) + " act"); root.close() }
          }
          Button {
            text: strings.t("card.leave")
            bordered: true
            onClicked: { root.bar.run(Util.shellQuote(root.scriptPath("coolant.sh")) + " dismiss"); root.close() }
          }
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(8)
        Line {
          id: bigTemp
          text: Commons.I18n.formatNumber(root.degrees) + "°C"
          color: root.tint
          font.pixelSize: Style.font.title
          font.bold: true
        }
        Line {
          anchors.baseline: bigTemp.baseline
          opacity: 0.7
          font.pixelSize: Style.font.caption
          text: root.today && typeof root.today.max === "number"
            ? strings.t("card.peak").arg(Commons.I18n.formatNumber(root.today.max)).arg(String(root.today.maxAt || "")).arg(Commons.I18n.formatNumber(root.limit))
            : strings.t("card.limit").arg(Commons.I18n.formatNumber(root.limit))
        }
      }

      // What is open now, against what this machine carries. How many can
      // be open is memory's limit; how many can work at once is the cores'.
      Column {
        id: open
        visible: root.usage !== null
        width: parent.width
        spacing: Style.space(3)

        readonly property var u: root.usage || ({})
        readonly property bool tooManyWorking: Number(u.working) > Number(u.cores)
        readonly property bool tight: Number(u.room) < 1

        component Usage: Item {
          property string label: ""
          property string amount: ""
          property string advice: ""
          property color adviceColor: Commons.Color.popups.text
          width: open.width
          height: left.implicitHeight
          Line { id: left; width: Style.space(64); text: parent.label; wrapMode: Text.NoWrap }
          Line {
            anchors.left: left.right
            anchors.baseline: left.baseline
            opacity: 0.7
            font.pixelSize: Style.font.caption
            text: parent.amount
          }
          Line {
            anchors.right: parent.right
            anchors.baseline: left.baseline
            font.pixelSize: Style.font.caption
            color: parent.adviceColor
            text: parent.advice
          }
        }

        Section { title: strings.t("section.now") }
        Usage {
          label: strings.t("open.sessions")
          amount: strings.t("open.sessionsAmount").arg(Commons.I18n.formatNumber(Number(open.u.sessions) || 0)).arg(Commons.I18n.formatNumber(Number(open.u.working) || 0)).arg(root.gigabytes(Number(open.u.sessionMb) || 0))
          advice: strings.t(open.tooManyWorking ? "open.tooManyWorking" : "open.workingLimit").arg(Commons.I18n.formatNumber(Number(open.u.cores) || 0))
          adviceColor: open.tooManyWorking ? root.warm : root.cool
        }
        Usage {
          label: strings.t("open.tabs")
          amount: strings.t("open.tabsAmount").arg(Commons.I18n.formatNumber(Number(open.u.tabs) || 0)).arg(root.gigabytes(Number(open.u.chromeMb) || 0))
        }
        Usage {
          label: strings.t("open.memory")
          amount: strings.t("open.memoryAmount").arg(root.gigabytes(Number(open.u.usedMb) || 0)).arg(root.gigabytes(Number(open.u.totalMb) || 0))
          advice: open.tight ? strings.t("open.full") : strings.t("open.room").arg(Commons.I18n.formatNumber(Number(open.u.room) || 0))
          adviceColor: open.tight ? root.hot : root.cool
        }
      }

      // Tidying up: what could use it, one click for each or for all of it,
      // done in the background.
      Column {
        id: tidyBox
        width: parent.width
        spacing: Style.space(4)

        Section {
          title: strings.t("tidy.title")
          side: root.tidy === null ? strings.t("tidy.checking")
            : root.activeJobs.length ? strings.t("tidy.working").arg(Commons.I18n.formatNumber(root.activeJobs.length))
            : root.needed.length ? strings.t("tidy.some").arg(Commons.I18n.formatNumber(root.needed.length))
            : strings.t("tidy.none").arg(Commons.I18n.formatNumber(root.tidyItems.length))
          sideColor: root.activeJobs.length || root.needed.length ? root.warm : root.cool
          Button {
            visible: root.neededIdle.length + root.neededBusy.length > 0 && !root.askingAll
            text: strings.t("tidy.allButton")
            bordered: true
            fontSize: Style.font.caption
            verticalPadding: Style.space(3)
            onClicked: root.optimizeAll("")
          }
        }

        // The one-click button, with some of them in use: asked first.
        Rectangle {
          visible: root.askingAll
          width: parent.width
          height: askAll.implicitHeight + Style.space(16)
          radius: Style.space(6)
          color: Util.alpha(root.warm, 0.1)
          border.width: 1
          border.color: Util.alpha(root.warm, 0.5)
          Column {
            id: askAll
            x: Style.space(10)
            y: Style.space(8)
            width: parent.width - Style.space(20)
            spacing: Style.space(6)
            Line {
              width: parent.width
              color: root.warm
              font.bold: true
              text: strings.t("tidy.allBusyAsk").arg(Commons.I18n.formatNumber(root.neededBusy.length)).arg(root.busyNames(root.neededBusy))
            }
            Line { width: parent.width; font.pixelSize: Style.font.caption; opacity: 0.75; text: strings.t("tidy.busyNote") }
            Flow {
              width: parent.width
              spacing: Style.space(8)
              Button { text: strings.t("tidy.allWait"); bordered: true; onClicked: root.optimizeAll("wait") }
              Button { visible: root.neededIdle.length > 0; text: strings.t("tidy.allIdle"); bordered: true; onClicked: root.optimizeAll("idle") }
              Button { text: strings.t("tidy.busyNo"); bordered: true; onClicked: root.askingAll = false }
            }
          }
        }

        // What wants tidying (or every item, when asked): one line each.
        Repeater {
          model: root.showAll ? root.needed.concat(root.tidyItems.filter(function(item) { return !item.need })) : root.needed

          delegate: Rectangle {
            id: tidyRow
            required property var modelData
            readonly property var job: root.jobOf(String(modelData.id))
            readonly property bool working: root.isActive(job)
            readonly property bool clickable: !!modelData.need && !working
            readonly property bool asking: root.askingId === String(modelData.id)
            width: tidyBox.width
            height: rowColumn.implicitHeight + Style.space(6)
            radius: Style.space(4)
            color: asking ? Util.alpha(root.warm, 0.1) : rowArea.containsMouse && clickable ? Util.alpha(Commons.Color.popups.text, 0.07) : "transparent"

            MouseArea {
              id: rowArea
              anchors.fill: parent
              hoverEnabled: true
              enabled: tidyRow.clickable && !tidyRow.asking
              cursorShape: Qt.PointingHandCursor
              onClicked: root.optimize(tidyRow.modelData, false)
            }

            Column {
              id: rowColumn
              x: Style.space(6)
              y: Style.space(3)
              width: parent.width - Style.space(12)
              spacing: Style.space(2)

              Item {
                width: parent.width
                height: itemName.implicitHeight
                // A dot for how it stands: amber wants tidying, green is fine.
                Rectangle {
                  id: dot
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(6)
                  height: width
                  radius: width / 2
                  color: tidyRow.working ? root.warm : tidyRow.modelData.need ? root.warm : root.cool
                  opacity: tidyRow.modelData.need || tidyRow.working ? 1 : 0.6
                }
                Line {
                  id: itemName
                  anchors.left: dot.right
                  anchors.leftMargin: Style.space(8)
                  wrapMode: Text.NoWrap
                  font.pixelSize: tidyRow.modelData.need ? Style.font.body : Style.font.caption
                  opacity: tidyRow.modelData.need ? 1 : 0.8
                  text: (tidyRow.modelData.group === "plugin" ? "\u{F0431} " : "") + String(tidyRow.modelData.label || "").slice(0, 30)
                }
                Line {
                  anchors.left: itemName.right
                  anchors.leftMargin: Style.space(8)
                  anchors.right: itemState.left
                  anchors.rightMargin: Style.space(8)
                  anchors.baseline: itemName.baseline
                  wrapMode: Text.NoWrap
                  elide: Text.ElideRight
                  font.pixelSize: Style.font.caption
                  opacity: 0.6
                  text: String(tidyRow.modelData.detail || "").slice(0, 60)
                }
                Line {
                  id: itemState
                  anchors.right: parent.right
                  anchors.baseline: itemName.baseline
                  wrapMode: Text.NoWrap
                  font.pixelSize: Style.font.caption
                  color: tidyRow.working || tidyRow.modelData.need ? root.warm : root.cool
                  opacity: tidyRow.working || tidyRow.modelData.need ? 1 : 0.7
                  text: tidyRow.working ? (tidyRow.job.state === "waiting" ? strings.t("tidy.waiting") : strings.t("tidy.running"))
                    : tidyRow.modelData.need ? (tidyRow.modelData.busy ? strings.t("tidy.inUse").arg(String(tidyRow.modelData.busy).slice(0, 20)) : strings.t("tidy.click"))
                    : ""
                }
              }
              // What a click will do, under the name, for the ones that want it.
              Line {
                visible: !!tidyRow.modelData.need && !tidyRow.working
                x: Style.space(14)
                width: parent.width - x
                font.pixelSize: Style.font.caption
                opacity: 0.6
                text: strings.t(tidyRow.modelData.root ? "tidy.fixRoot" : "tidy.fix").arg(String(tidyRow.modelData.fix || "").slice(0, 80))
              }

              // In use: asked first, and done only once it has stopped.
              Column {
                visible: tidyRow.asking
                x: Style.space(14)
                width: parent.width - x
                spacing: Style.space(6)
                topPadding: Style.space(4)
                bottomPadding: Style.space(4)
                Line {
                  width: parent.width
                  color: root.warm
                  font.bold: true
                  text: strings.t("tidy.busyAsk").arg(String(tidyRow.modelData.busy || "").slice(0, 30))
                }
                Line { width: parent.width; font.pixelSize: Style.font.caption; opacity: 0.75; text: strings.t("tidy.busyNote") }
                Row {
                  spacing: Style.space(8)
                  Button { text: strings.t("tidy.busyYes"); bordered: true; onClicked: root.optimize(tidyRow.modelData, true) }
                  Button { text: strings.t("tidy.busyNo"); bordered: true; onClicked: root.askingId = "" }
                }
              }
            }
          }
        }

        // What came of the last ones, on one line.
        Line {
          visible: root.recentJobs.length > 0 && root.activeJobs.length === 0
          width: parent.width
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
          font.pixelSize: Style.font.caption
          opacity: 0.7
          text: "\u{F00E2} " + strings.t("tidy.recent") + root.recentJobs.map(function(job) {
            return String(job.label || job.id || "").slice(0, 20) + (job.state === "done" ? " ✓" : " ✗")
          }).join("　")
        }

        Link {
          visible: root.tidyItems.length > root.needed.length
          text: root.showAll ? strings.t("tidy.less") : strings.t("tidy.all").arg(Commons.I18n.formatNumber(root.tidyItems.length))
          onClicked: root.showAll = !root.showAll
        }
      }

      // This machine, in one line; each part scored, when asked for.
      Column {
        id: machineBox
        visible: root.machine !== null
        width: parent.width
        spacing: Style.space(6)

        Section {
          title: strings.t("section.machine")
          Link {
            text: root.showMachine ? strings.t("machine.less") : strings.t("machine.more")
            onClicked: root.showMachine = !root.showMachine
          }
        }
        Line {
          width: parent.width
          wrapMode: Text.NoWrap
          elide: Text.ElideRight
          text: root.machine ? String(root.machine.model || "").slice(0, 40) : ""
          font.bold: true
        }
        Line {
          width: parent.width
          font.pixelSize: Style.font.caption
          opacity: 0.75
          text: root.machine ? String(root.machine.verdict || "").slice(0, 60) : ""
        }

        Repeater {
          model: root.showMachine && root.machine && Array.isArray(root.machine.parts) ? root.machine.parts.slice(0, 8) : []

          delegate: Column {
            id: part
            required property var modelData
            readonly property int score: Math.max(0, Math.min(5, Math.round(Number(modelData.score) || 0)))
            width: machineBox.width
            spacing: Style.space(1)

            Item {
              width: parent.width
              height: name.implicitHeight
              Line { id: name; text: String(part.modelData.label || "").slice(0, 12); font.bold: true }
              Line {
                anchors.left: name.right
                anchors.leftMargin: Style.space(8)
                anchors.right: dots.left
                anchors.rightMargin: Style.space(8)
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                opacity: 0.75
                font.pixelSize: Style.font.caption
                anchors.baseline: name.baseline
                text: String(part.modelData.value || "").slice(0, 70)
              }
              // The score: so many of five dots lit.
              Row {
                id: dots
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(3)
                visible: part.score > 0
                Repeater {
                  model: 5
                  Rectangle {
                    required property int index
                    width: Style.space(7)
                    height: width
                    radius: width / 2
                    color: index < part.score ? root.scoreColor(part.score) : Util.alpha(Commons.Color.popups.text, 0.18)
                  }
                }
              }
            }
            Line { width: parent.width; opacity: 0.7; font.pixelSize: Style.font.caption; text: String(part.modelData.note || "").slice(0, 80) }
          }
        }
      }
    }
  }
}
