import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The rows of the window menu, in the dock menu's style: a dimmed header
// naming the window, one row per action (a tick marks what is on), and a row
// of workspace numbers. It only reports the choice through `chosen`; the
// service around it sends the dispatch for the window it was opened for, so
// the menu can also be drawn on its own for a screenshot.
Column {
  id: menu

  property var strings: null
  property string appName: ""
  property bool floating: false
  property bool pinned: false
  // The slot (1-10) of the window's workspace on its monitor, 0 when it sits
  // on a special workspace.
  property int workspaceSlot: 0
  property bool inScratchpad: false
  readonly property int slots: 9

  // Wide enough for the longest row in the current language.
  readonly property real neededWidth: Math.max(
    Style.space(200),
    closeRow.contentWidth, floatRow.contentWidth, fullscreenRow.contentWidth, pinRow.contentWidth,
    moveLabel.implicitWidth + Style.spacing.controlPaddingX * 2,
    header.implicitWidth + Style.spacing.controlPaddingX * 2)

  signal chosen(string action, int slot)

  function t(key) { return menu.strings ? menu.strings.t(key) : key }

  Text {
    id: header
    width: parent.width
    height: Style.spacing.popupRowHeight
    leftPadding: Style.spacing.controlPaddingX
    rightPadding: Style.spacing.controlPaddingX
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    text: menu.appName
    elide: Text.ElideRight
    color: Commons.Color.popups.text
    opacity: 0.6
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
  }

  PopupMenuRow {
    id: closeRow
    text: menu.t("menu.close")
    onTriggered: menu.chosen("close", 0)
  }

  PopupMenuRow {
    id: floatRow
    text: menu.t("menu.float")
    checked: menu.floating
    onTriggered: menu.chosen("float", 0)
  }

  PopupMenuRow {
    id: fullscreenRow
    // No tick: a workspace with a fullscreen window gets no menu.
    text: menu.t("menu.fullscreen")
    onTriggered: menu.chosen("fullscreen", 0)
  }

  PopupMenuRow {
    id: pinRow
    text: menu.t("menu.pin")
    checked: menu.pinned
    onTriggered: menu.chosen("pin", 0)
  }

  Item { width: parent.width; height: Style.spacing.sm }
  PanelSeparator { foreground: Commons.Color.popups.text }
  Item { width: parent.width; height: Style.spacing.sm }

  Text {
    id: moveLabel
    width: parent.width
    height: Style.spacing.popupRowHeight
    leftPadding: Style.spacing.controlPaddingX
    rightPadding: Style.spacing.controlPaddingX
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    text: menu.t("menu.moveTo")
    elide: Text.ElideRight
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  Row {
    id: numbers
    width: parent.width
    spacing: Style.spacing.xxs

    // The numbers, and the scratchpad after them.
    Repeater {
      model: menu.slots + 1

      delegate: Rectangle {
        id: cell
        required property int index
        readonly property int slot: index + 1
        readonly property bool scratchpad: index === menu.slots
        readonly property bool current: scratchpad ? menu.inScratchpad : slot === menu.workspaceSlot

        width: (numbers.width - numbers.spacing * menu.slots) / (menu.slots + 1)
        height: Style.spacing.popupRowHeight
        radius: Style.cornerRadius
        color: cellMouse.containsMouse ? Style.hoverFill : "transparent"
        border.width: cell.current ? Style.normalBorderWidth : 0
        border.color: Commons.Color.accent

        OpticalGlyph {
          anchors.centerIn: parent
          visible: cell.scratchpad
          width: Style.bar.iconCanvas
          height: Style.bar.iconCanvas
          text: "\u{F17F2}"
          fontFamily: Style.font.family
          fontSize: Style.font.body
          paintedSize: Style.bar.iconSize
          color: cell.current ? Commons.Color.accent : Commons.Color.popups.text
        }

        Text {
          anchors.centerIn: parent
          visible: !cell.scratchpad
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(cell.slot)
          color: cell.current ? Commons.Color.accent : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: cell.current
        }

        MouseArea {
          id: cellMouse
          anchors.fill: parent
          hoverEnabled: true
          // Moving a window onto the workspace it is on does nothing.
          enabled: !cell.current
          cursorShape: Qt.PointingHandCursor
          onClicked: cell.scratchpad ? menu.chosen("scratchpad", 0) : menu.chosen("move", cell.slot)
        }
      }
    }
  }
}
