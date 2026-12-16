import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Bar size: a slider for [font] base-size in ~/.config/omarchy/shell.toml.
// The bar, its icons and text, and the shell's panels all scale with it.
// The size is written only when the slider is released, since every write
// re-lays out the whole shell (this popup included).
BarWidget {
  id: root

  moduleName: "pin.bar-size"
  implicitWidth: icon.implicitWidth
  implicitHeight: icon.implicitHeight

  readonly property int minSize: 10
  readonly property int maxSize: 24
  readonly property int defaultSize: 12

  property bool popupOpen: false
  property bool ready: false
  property bool failed: false
  property int barSizeValue: 12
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
              decodeURIComponent(Qt.resolvedUrl("bar_size.py").toString().replace(/^file:\/\//, "")),
              root.action].concat(root.action === "set" ? [String(root.pendingSize)] : [])
    stdout: StdioCollector { id: result; waitForEnd: true }
    onExited: function(exitCode) {
      const match = /^(\d+)$/.exec(result.text.trim())
      if (exitCode !== 0 || !match) {
        root.failed = true
        return
      }
      root.barSizeValue = Number(match[1])
      root.ready = true
      if (root.action !== "get")
        root.broadcast("refreshSize")
    }
  }

  WidgetButton {
    id: icon
    anchors.fill: parent
    bar: root.bar
    text: "\u{F084F}"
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
    contentWidth: fittedContentWidth(Style.space(280))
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
          text: strings.t("size").arg(Commons.I18n.formatNumber(slider.liveValue))
        }
      }

      PanelSlider {
        id: slider
        bar: root.bar
        width: parent.width
        minimum: root.minSize
        maximum: root.maxSize
        integer: true
        step: 1
        value: request.running && root.pendingSize ? root.pendingSize : root.barSizeValue
        enabled: root.ready && !request.running
        fillColor: Commons.Color.accent
        knobColor: Commons.Color.popups.text
        Accessible.name: strings.t("title")
        onReleased: function(position) {
          const size = Math.round(position)
          if (size !== root.barSizeValue)
            root.run("set", size)
        }
      }

      Row {
        width: parent.width

        Label {
          width: parent.width / 2
          text: strings.t("small")
        }

        Label {
          width: parent.width / 2
          horizontalAlignment: Text.AlignRight
          text: strings.t("large")
        }
      }

      Button {
        visible: root.barSizeValue !== root.defaultSize
        width: parent.width
        focusable: true
        bordered: true
        text: strings.t("reset")
        foreground: Commons.Color.popups.text
        enabled: root.ready && !request.running
        onClicked: root.run("set", root.defaultSize)
      }

      Label {
        visible: root.failed || (request.running && root.action !== "get")
        width: parent.width
        wrapMode: Text.WordWrap
        text: strings.t(root.failed ? "error" : "working")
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
