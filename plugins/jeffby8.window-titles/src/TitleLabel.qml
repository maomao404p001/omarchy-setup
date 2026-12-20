import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// One window's label: a pill pinned inside the window, at the middle of its
// top edge. To be looked at: it takes no clicks, so
// nothing under it is out of reach. But for the badge of an answer not yet
// read, which is the button that marks it read.
PanelWindow {
  id: window

  property var service: null
  property string address: ""

  readonly property var info: service && service.windows[address] ? service.windows[address] : null
  // The screen of the window's workspace, when the window's middle is on it.
  // A window scrolled off its screen has no label, rather than one on the
  // screen beside, over another workspace's windows.
  readonly property var home: {
    if (!info) return null
    var centerX = info.x + info.width / 2
    var centerY = info.y + info.height / 2
    var screens = Quickshell.screens
    for (var i = 0; i < screens.length; i++) {
      var candidate = screens[i]
      if (info.monitor !== "" && candidate.name !== info.monitor) continue
      if (centerX >= candidate.x && centerX < candidate.x + candidate.width
          && centerY >= candidate.y && centerY < candidate.y + candidate.height) return candidate
    }
    return null
  }

  readonly property bool focused: !!info && info.focused
  // Which of the workspace's windows this is, and of how many, ahead of the
  // title: "2/3". Left out of a window that is alone. A window pinned to the
  // left has a pin there instead: Super + Left and Right pass it by.
  readonly property string caption: !info ? "" : (info.pinned ? "\ud83d\udccc " : info.total > 1 ? info.index + "/" + info.total + "  " : "") + info.title
  // Outside the pill, a dot for each window before this one to its left and
  // for each after to its right: what Super + Left and Right lead to.
  readonly property int most: 6
  readonly property int before: info && info.total > 1 ? Math.min(most, info.index - 1) : 0
  readonly property int after: info && info.total > 1 ? Math.min(most, info.total - info.index) : 0
  readonly property int stepSize: Style.space(10)
  readonly property int stepGap: Style.space(7)
  function roomFor(count) { return count ? count * (stepSize + stepGap) + Style.space(2) : 0 }
  readonly property int leftRoom: roomFor(before)
  readonly property int rightRoom: roomFor(after)
  // The window's own colour: the pill is filled with it while the window has
  // the focus, and outlined and lettered in it otherwise.
  readonly property color tint: Qt.hsla(info ? info.hue : 0.55, 0.7, 0.66, 1)

  readonly property int padX: Style.space(8)
  // As large as the terminal's letters (Main.qml), the badge a little under.
  readonly property int letters: service ? service.labelSize : Style.font.bodySmall
  readonly property int pillHeight: letters + Style.space(8)
  // Kept clear at each end of the window's edge.
  readonly property int insetRight: Style.space(14)
  readonly property int maxWidth: info ? Math.max(Style.space(60), Math.min(Style.space(340), info.width - insetRight * 2)) : Style.space(60)
  // A Claude Code session's state, in a badge at the label's right end: at
  // work, or finished with an answer not yet read. The second is a button:
  // clicked, the answer is read.
  readonly property string badge: !info ? "" : info.busy ? "在跑" : info.done ? "未讀" : ""
  readonly property bool unread: !!info && !info.busy && !!info.done
  readonly property int badgeRoom: badge !== "" ? Math.ceil(badgeMetrics.advanceWidth) + Style.space(12) + Style.space(6) : 0
  readonly property int pillWidth: Math.min(maxWidth, Math.ceil(metrics.advanceWidth) + badgeRoom + padX * 2)

  readonly property int pillLeft: !info || !home ? 0
    : Math.max(home.x, Math.min(home.x + home.width - pillWidth, info.x + Math.round((info.width - pillWidth) / 2)))
  // In the gap above the window (looknfeel.lua leaves room for it), clear of
  // the browser's tabs.
  readonly property int pillTop: !info || !home ? 0
    : Math.max(home.y, Math.min(home.y + home.height - pillHeight, info.y - pillHeight - Style.space(3)))

  screen: home
  visible: !!service && service.titlesShown && !!info && !!home && info.title !== "" && !info.covered && !service.isMoving(address)
  color: "transparent"
  implicitWidth: leftRoom + pillWidth + rightRoom
  implicitHeight: pillHeight
  anchors { left: true; top: true }
  margins { left: Math.max(0, window.pillLeft - window.leftRoom - (home ? home.x : 0)); top: window.pillTop - (home ? home.y : 0) }
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  WlrLayershell.namespace: "window-titles"
  mask: Region { item: window.unread ? badgeBox : null }

  TextMetrics {
    id: metrics
    font: label.font
    text: window.caption
  }

  TextMetrics {
    id: badgeMetrics
    font: badgeText.font
    text: window.badge
  }

  component Steps: Row {
    property int count: 0

    spacing: window.stepGap
    anchors.verticalCenter: pill.verticalCenter

    Repeater {
      model: parent.count

      delegate: Rectangle {
        width: window.stepSize
        height: width
        radius: width / 2
        color: window.tint
        border.width: 1
        border.color: Util.alpha(Commons.Color.background, 0.9)
      }
    }
  }

  Steps {
    count: window.before
    anchors.right: pill.left
    anchors.rightMargin: window.stepGap
  }

  Steps {
    count: window.after
    anchors.left: pill.right
    anchors.leftMargin: window.stepGap
  }

  Rectangle {
    id: pill
    x: window.leftRoom
    width: window.pillWidth
    height: parent.height
    radius: height / 2
    color: window.focused ? window.tint : Util.alpha(Commons.Color.background, 0.92)
    border.width: Math.max(1, Style.space(1))
    border.color: window.tint

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    Rectangle {
      id: badgeBox
      visible: window.badge !== ""
      anchors.right: parent.right
      anchors.rightMargin: Style.space(3)
      anchors.verticalCenter: parent.verticalCenter
      width: window.badgeRoom - Style.space(6)
      height: parent.height - Style.space(6)
      radius: height / 2
      color: window.info && window.info.busy ? "#f0c64a" : badgeArea.containsMouse ? "#8ff0a4" : "#5fd17a"

      MouseArea {
        id: badgeArea
        anchors.fill: parent
        enabled: window.unread
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (window.service) window.service.markWindowRead(window.address)
      }
      border.width: 1
      border.color: Util.alpha(Commons.Color.background, 0.9)

      Text {
        id: badgeText
        textFormat: Text.PlainText
        anchors.centerIn: parent
        text: window.badge
        color: "#16202a"
        font.family: Style.font.family
        font.pixelSize: Math.round(window.letters * 0.9)
        font.bold: true
      }
    }

    Text {
      id: label
      textFormat: Text.PlainText
      anchors.left: parent.left
      anchors.leftMargin: window.padX
      anchors.right: parent.right
      anchors.rightMargin: window.padX + (window.badgeRoom ? window.badgeRoom - Style.space(3) : 0)
      anchors.verticalCenter: parent.verticalCenter
      text: window.caption
      elide: Text.ElideRight
      maximumLineCount: 1
      color: window.focused ? Commons.Color.background : window.tint
      font.family: Style.font.family
      font.pixelSize: window.letters
      font.bold: window.focused
    }
  }
}
