import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The rows of the window menu, in the dock menu's style: a dimmed header
// naming the window, one row per action (a tick marks what is on), the places
// the window can move to, and the user's own actions. It only reports the
// choice through `chosen`; the service around it acts on the window it was
// opened for, so the menu can also be drawn on its own for a screenshot.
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
  // The other monitors, as Actions.otherScreens lists them.
  property var monitors: []
  // The user's actions, and the built-in rows to leave out, by id.
  property var actions: []
  property var hidden: ({})
  property bool actionsBroken: false
  readonly property int slots: 9

  // Wide enough for the longest row in the current language. A long window
  // title does not widen the menu past a point; it is cut off instead.
  readonly property real neededWidth: {
    var widest = Math.max(Style.space(200), Math.min(Style.space(320), header.implicitWidth))
    for (var i = 0; i < menu.visibleChildren.length; i++)
      widest = Math.max(widest, menu.visibleChildren[i].contentWidth || 0)
    return widest
  }

  // `argument` is the workspace slot, the monitor's name or the user's command.
  signal chosen(string action, var argument)

  function t(key) { return menu.strings ? menu.strings.t(key) : key }
  function shows(id) { return menu.hidden[id] !== true }

  component Divider: Item {
    width: parent ? parent.width : 0
    height: Style.spacing.sm * 2 + 1
    PanelSeparator { anchors.verticalCenter: parent.verticalCenter; foreground: Commons.Color.popups.text }
  }

  component Label: Text {
    width: parent ? parent.width : 0
    height: Style.spacing.popupRowHeight
    leftPadding: Style.spacing.controlPaddingX
    rightPadding: Style.spacing.controlPaddingX
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  Label {
    id: header
    text: menu.appName
    opacity: 0.6
    font.pixelSize: Style.font.caption
    font.bold: true
  }

  PopupMenuRow {
    visible: menu.shows("close")
    text: menu.t("menu.close")
    onTriggered: menu.chosen("close", null)
  }

  PopupMenuRow {
    visible: menu.shows("float")
    text: menu.t("menu.float")
    checked: menu.floating
    onTriggered: menu.chosen("float", null)
  }

  PopupMenuRow {
    // No tick: a workspace with a fullscreen window gets no menu.
    visible: menu.shows("fullscreen")
    text: menu.t("menu.fullscreen")
    onTriggered: menu.chosen("fullscreen", null)
  }

  PopupMenuRow {
    visible: menu.shows("pin")
    text: menu.t("menu.pin")
    checked: menu.pinned
    onTriggered: menu.chosen("pin", null)
  }

  Divider { visible: scratchpadRow.visible || numbers.visible || (menu.shows("monitor") && menu.monitors.length > 0) }

  Repeater {
    model: menu.shows("monitor") ? menu.monitors : []

    delegate: PopupMenuRow {
      required property var modelData
      text: modelData.side ? menu.t("menu.monitor." + modelData.side) : menu.t("menu.monitor.named").arg(modelData.name)
      onTriggered: menu.chosen("monitor", modelData.name)
    }
  }

  PopupMenuRow {
    id: scratchpadRow
    visible: menu.shows("scratchpad") && !menu.inScratchpad
    text: menu.t("menu.scratchpad")
    onTriggered: menu.chosen("scratchpad", null)
  }

  // Dimmed like the header: it names the numbers below and is no row to click.
  Label {
    readonly property real contentWidth: implicitWidth
    visible: numbers.visible
    text: menu.t("menu.moveTo")
    opacity: 0.6
  }

  Row {
    id: numbers
    visible: menu.shows("workspace")
    width: parent.width
    spacing: Style.spacing.xxs

    Repeater {
      model: menu.slots

      delegate: Rectangle {
        id: cell
        required property int index
        readonly property int slot: index + 1
        readonly property bool current: slot === menu.workspaceSlot

        width: (numbers.width - numbers.spacing * (menu.slots - 1)) / menu.slots
        height: Style.spacing.popupRowHeight
        radius: Style.cornerRadius
        color: cellMouse.containsMouse ? Style.hoverFill : "transparent"
        border.width: cell.current ? Style.normalBorderWidth : 0
        border.color: Commons.Color.accent

        Text {
          anchors.centerIn: parent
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
          onClicked: menu.chosen("move", cell.slot)
        }
      }
    }
  }

  Divider { visible: menu.actions.length > 0 || menu.actionsBroken }

  Repeater {
    model: menu.actions

    delegate: PopupMenuRow {
      required property var modelData
      text: modelData.label
      onTriggered: menu.chosen("run", modelData.action)
    }
  }

  // Opens the actions file to put it right.
  PopupMenuRow {
    visible: menu.actionsBroken
    text: menu.t("menu.actionsBroken")
    onTriggered: menu.chosen("edit", null)
  }
}
