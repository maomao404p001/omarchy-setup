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
// watching and only ever reports.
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
    text: root.degrees > 0 ? (root.level === "ok" ? "" : "\u{F0238} ") + root.degrees + "°" : ""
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
    contentWidth: popup.fittedContentWidth(Style.space(330))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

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
        Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.5 }
      }

      Row {
        width: parent.width
        spacing: Style.space(8)
        Line {
          text: Commons.I18n.formatNumber(root.degrees) + "°C"
          color: root.tint
          font.pixelSize: Style.font.title
          font.bold: true
        }
        Line {
          anchors.baseline: parent.children[0].baseline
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
        spacing: Style.space(2)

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
          Line { id: left; text: parent.label; font.bold: true }
          Line {
            anchors.left: left.right
            anchors.leftMargin: Style.space(8)
            anchors.baseline: left.baseline
            opacity: 0.75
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
        Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.5 }
      }

      Line {
        visible: root.machine !== null
        width: parent.width
        font.bold: true
        text: root.machine ? String(root.machine.model || "").slice(0, 40) + "　" + String(root.machine.verdict || "").slice(0, 40) : ""
      }

      Repeater {
        model: root.machine && Array.isArray(root.machine.parts) ? root.machine.parts.slice(0, 8) : []

        delegate: Column {
          id: part
          required property var modelData
          readonly property int score: Math.max(0, Math.min(5, Math.round(Number(modelData.score) || 0)))
          width: column.width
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
