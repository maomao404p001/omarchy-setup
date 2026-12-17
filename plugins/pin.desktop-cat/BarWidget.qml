import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Bar control for the pixel desktop cat (~/.local/share/desktop-cat).
// Left click opens a card: call the cat over, feed it, pet it, put it to sleep, send it
// to the other screen, play the screensaver, hide/show it; under "Settings" the coat,
// the break reminder and the screensaver theme. Everything goes through cat.sh.
BarWidget {
  id: root

  moduleName: "pin.desktop-cat"
  implicitWidth: icon.implicitWidth
  implicitHeight: icon.implicitHeight

  property bool popupOpen: false
  property bool settingsOpen: false
  property bool catOn: true
  property bool failed: false
  property string action: "status"
  property string actionArg: ""
  property string coat: "ginger"
  property string rest: "120"                         // "off" or minutes; 2 hours unless set
  readonly property var rests: ["off", "30", "60", "120", "180"]
  property string saverTheme: "auto"
  property int full: -1                               // 0-100, or -1 when unknown (cat hidden)
  property int mood: -1
  readonly property var themes: ["auto", "plain", "christmas", "newyear", "lantern", "dragonboat", "midautumn", "halloween", "valentine"]
  readonly property var coats: ["ginger", "tuxedo", "white", "calico"]

  function close() {
    popupOpen = false
  }

  function run(nextAction, arg) {
    if (request.running)
      return
    failed = false
    action = nextAction
    actionArg = arg || ""
    request.running = true
  }

  Component.onCompleted: run("status")

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: request
    command: [decodeURIComponent(Qt.resolvedUrl("cat.sh").toString().replace(/^file:\/\//, "")), root.action]
             .concat(root.actionArg ? [root.actionArg] : [])
    stdout: StdioCollector { id: result; waitForEnd: true }
    onExited: function(exitCode) {
      const m = /^(on|off) (ginger|tuxedo|white|calico) rest-(off|30|60|120|180) theme-([a-z]+) stats-(\d+|x)-(\d+|x)$/.exec(result.text.trim())
      if (exitCode !== 0 || !m) {
        root.failed = true
        return
      }
      root.catOn = m[1] === "on"
      root.coat = m[2]
      root.rest = m[3]
      root.saverTheme = m[4]
      root.full = m[5] === "x" ? -1 : Number(m[5])
      root.mood = m[6] === "x" ? -1 : Number(m[6])
    }
  }

  WidgetButton {
    id: icon
    anchors.fill: parent
    bar: root.bar
    text: "\u{F011B}"
    tooltipText: strings.t("title")
    opacity: root.catOn ? 1 : 0.5
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen)
          root.run("status")
      } else if (mouseButton === Qt.RightButton) {
        root.run(root.catOn ? "summon" : "show")
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: icon
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: fittedContentWidth(Style.space(240))
    contentHeight: fittedContentHeight(content.implicitHeight)

    Column {
      id: content
      width: parent.width
      spacing: Style.space(8)

      Row {
        width: parent.width
        spacing: Style.space(8)

        Label {
          width: parent.width - status.width - parent.spacing
          text: strings.t("title")
          font.bold: true
          wrapMode: Text.WordWrap
        }

        Label {
          id: status
          text: strings.t(root.catOn ? "on" : "off")
          opacity: 0.7
        }
      }

      // how it is doing
      Label {
        visible: root.catOn && root.full >= 0
        width: parent.width
        text: strings.t("stats").arg(root.full).arg(root.mood)
              + "  " + strings.t(root.full < 30 ? "stats.hungry" : (root.mood < 25 ? "stats.sulky" : (root.mood >= 75 ? "stats.happy" : "stats.ok")))
        opacity: 0.75
      }

      // things to do with the cat: six small buttons, two rows of three
      Grid {
        id: actions
        visible: root.catOn
        width: parent.width
        columns: 3
        spacing: Style.space(4)
        Repeater {
          model: [
            ["summon", "\u{F070E}"], ["feed", "\u{F023A}"], ["pet", "\u{F10F1}"],
            ["sleep", "\u{F04B2}"], ["trip", "\u{F04E1}"], ["saver", "\u{F0594}"]
          ]
          Button {
            required property var modelData
            width: (actions.width - actions.spacing * 2) / 3
            focusable: true
            bordered: true
            iconText: modelData[1]
            text: strings.t("short." + modelData[0])
            tooltipText: strings.t(modelData[0])
            foreground: Commons.Color.popups.text
            enabled: !request.running
            onClicked: {
              const a = modelData[0]
              if (a === "summon" || a === "trip" || a === "saver")
                root.close()
              root.run(a)
            }
          }
        }
      }

      // settings, folded away until wanted
      Button {
        width: parent.width
        focusable: true
        leftAlign: true
        iconText: root.settingsOpen ? "\u{F0140}" : "\u{F0142}"
        text: strings.t("settings")
        foreground: Commons.Color.popups.text
        onClicked: root.settingsOpen = !root.settingsOpen
      }

      Column {
        visible: root.settingsOpen
        width: parent.width
        spacing: Style.space(6)

        // each setting: a small heading and its choices, the one in use selected
        Repeater {
          model: [
            { action: "coat",  options: root.coats,  current: root.coat,       perRow: 4 },
            { action: "rest",  options: root.rests,  current: root.rest,       perRow: 5 },
            { action: "theme", options: root.themes, current: root.saverTheme, perRow: 3 }
          ]
          Column {
            id: choice
            required property var modelData
            width: parent.width
            spacing: Style.space(3)
            Label { text: strings.t(choice.modelData.action); opacity: 0.7 }
            Grid {
              id: choiceGrid
              width: parent.width
              columns: choice.modelData.perRow
              spacing: Style.space(4)
              Repeater {
                model: choice.modelData.options
                Button {
                  required property string modelData
                  width: (choiceGrid.width - choiceGrid.spacing * (choiceGrid.columns - 1)) / choiceGrid.columns
                  focusable: true
                  bordered: true
                  selected: choice.modelData.current === modelData
                  text: strings.t(choice.modelData.action + "." + modelData)
                  foreground: Commons.Color.popups.text
                  enabled: !request.running
                  onClicked: root.run(choice.modelData.action, modelData)
                }
              }
            }
          }
        }
      }

      Button {
        width: parent.width
        focusable: true
        iconText: root.catOn ? "\u{F0209}" : "\u{F0208}"
        text: strings.t(root.catOn ? "hide" : "show")
        foreground: Commons.Color.popups.text
        enabled: !request.running
        onClicked: root.run(root.catOn ? "hide" : "show")
      }

      Label {
        visible: root.failed
        width: parent.width
        wrapMode: Text.WordWrap
        text: strings.t("error")
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }
}
