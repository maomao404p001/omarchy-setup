import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Bar control for the pixel desktop cat (~/.local/share/desktop-cat).
// Left click opens a card: call the cat over, send it to the other screen,
// put it to sleep, pet it, or hide/show it. Everything goes through cat.sh.
BarWidget {
  id: root

  moduleName: "pin.desktop-cat"
  implicitWidth: icon.implicitWidth
  implicitHeight: icon.implicitHeight

  property bool popupOpen: false
  property bool catOn: true
  property bool failed: false
  property string action: "status"

  function close() {
    popupOpen = false
  }

  function run(nextAction) {
    if (request.running)
      return
    failed = false
    action = nextAction
    request.running = true
  }

  Component.onCompleted: run("status")

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: request
    command: [decodeURIComponent(Qt.resolvedUrl("cat.sh").toString().replace(/^file:\/\//, "")), root.action]
    stdout: StdioCollector { id: result; waitForEnd: true }
    onExited: function(exitCode) {
      const out = result.text.trim()
      if (exitCode !== 0 || (out !== "on" && out !== "off")) {
        root.failed = true
        return
      }
      root.catOn = out === "on"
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
        }

        Label {
          id: status
          text: strings.t(root.catOn ? "on" : "off")
          opacity: 0.7
        }
      }

      Repeater {
        model: root.catOn ? ["summon", "trip", "sleep", "pet"] : []

        Button {
          required property string modelData
          width: content.width
          focusable: true
          bordered: true
          text: strings.t(modelData)
          foreground: Commons.Color.popups.text
          enabled: !request.running
          onClicked: {
            root.run(modelData)
            if (modelData === "summon" || modelData === "trip")
              root.close()
          }
        }
      }

      Button {
        width: parent.width
        focusable: true
        bordered: true
        text: strings.t("saver")
        foreground: Commons.Color.popups.text
        enabled: !request.running
        onClicked: { root.close(); root.run("saver") }
      }

      Button {
        width: parent.width
        focusable: true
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
