import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root

  moduleName: "pin.cursor-size"
  implicitWidth: icon.implicitWidth
  implicitHeight: icon.implicitHeight

  property bool popupOpen: false
  property bool removeBackground: false
  property bool ready: false
  property bool customCursor: false
  property bool failed: false
  property int cursorSize: 128
  property int pendingSize: 0
  property string action: "get"

  function close() {
    popupOpen = false
  }

  function run(nextAction, size) {
    if (request.running)
      return
    failed = false
    pendingSize = size || 0
    action = nextAction
    request.running = true
  }

  function refreshSize() {
    run("get")
  }

  Component.onCompleted: refreshSize()

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: request
    command: ["python", "-B",
              decodeURIComponent(Qt.resolvedUrl("cursor.py").toString().replace(/^file:\/\//, "")),
              root.action,
              root.action === "size" ? String(root.pendingSize) : (root.removeBackground ? "remove" : "keep")]
    stdout: StdioCollector { id: result; waitForEnd: true }
    onExited: function(exitCode) {
      const match = /^(\d+) (Breeze-Snow-HD|Pasted-Cursor-[0-9a-f]{16})$/.exec(result.text.trim())
      if (exitCode !== 0 || !match) {
        root.failed = true
        return
      }
      root.cursorSize = Number(match[1])
      root.customCursor = match[2] !== "Breeze-Snow-HD"
      root.ready = true
      if (root.action !== "get")
        root.broadcast("refreshSize")
    }
  }

  WidgetButton {
    id: icon
    anchors.fill: parent
    bar: root.bar
    text: "󰆿"
    tooltipText: strings.t("title")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen)
          root.refreshSize()
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: icon
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: fittedContentWidth(Style.space(310))
    contentHeight: fittedContentHeight(content.implicitHeight)

    Column {
      id: content
      width: parent.width
      spacing: Style.space(8)

      Row {
        width: parent.width
        spacing: Style.space(8)

        Label {
          width: parent.width - readout.width - parent.spacing
          text: strings.t("title")
          font.bold: true
        }

        Label {
          id: readout
          text: strings.t("size").arg(Commons.I18n.formatNumber(32 + 4 * slider.liveValue))
        }
      }

      PanelSlider {
        id: slider
        bar: root.bar
        width: parent.width
        minimum: 0
        maximum: 67
        integer: true
        step: 1
        value: ((request.running && root.pendingSize ? root.pendingSize : root.cursorSize) - 32) / 4
        enabled: root.ready && !request.running
        fillColor: Commons.Color.accent
        knobColor: Commons.Color.popups.text
        Accessible.name: strings.t("title")
        onReleased: function(position) {
          const size = 32 + 4 * position
          if (size !== root.cursorSize)
            root.run("size", size)
        }
      }

      Row {
        width: parent.width

        Label {
          width: parent.width / 2
          text: strings.t("size").arg(Commons.I18n.formatNumber(32))
        }

        Label {
          width: parent.width / 2
          horizontalAlignment: Text.AlignRight
          text: strings.t("size").arg(Commons.I18n.formatNumber(300))
        }
      }

      Button {
        width: parent.width
        focusable: true
        bordered: true
        selected: root.removeBackground
        text: strings.t(root.removeBackground ? "removeOn" : "removeOff")
        foreground: Commons.Color.popups.text
        onClicked: root.removeBackground = !root.removeBackground
      }

      Button {
        width: parent.width
        focusable: true
        bordered: true
        text: strings.t("paste")
        foreground: Commons.Color.popups.text
        enabled: root.ready && !request.running
        onClicked: root.run("paste")
      }

      Button {
        visible: root.customCursor
        width: parent.width
        focusable: true
        text: strings.t("restore")
        foreground: Commons.Color.popups.text
        enabled: !request.running
        onClicked: root.run("restore")
      }

      Label {
        visible: root.failed || (request.running && root.action !== "get")
        width: parent.width
        wrapMode: Text.WordWrap
        text: strings.t(root.failed ? (root.action === "paste" ? "pasteError" : "error") : "working")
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
