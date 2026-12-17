import QtQuick
import qs.Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "pin.dual-terminal"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: strings.t("label")
    tooltipText: strings.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton)
        root.bar.run('"$HOME/.local/bin/dual-terminal"')
    }
  }
}
