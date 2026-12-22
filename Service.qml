import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Actions.js" as Actions

// Window Menu: a right click on a window's border opens a menu at the pointer
// to close, float, fullscreen, keep on all workspaces (Hyprland's pin) or move
// that window, or to run one of the user's own actions on it.
//
// The service owns its Hyprland bind. On start, and after every Hyprland
// config reload, it loads window-menu.lua into Hyprland with `hyprctl eval`;
// that file adds a right-click bind that tests the pointer against the
// windows' border zones inside the compositor and, on a hit, sends a custom
// event on Hyprland's event socket:
//
//   custom>>io.github.weissi29.window-menu|<address>|<monitor>|<x>|<y>|
//           <floating>|<pinned>|<workspace id>|<monitor's workspace id>|
//           <pid>|<workspace name>|<class>|<title>
//
// x and y are the pointer on that monitor, in logical pixels. The menu acts on
// the window by address, so a change of focus meanwhile does not redirect it,
// and it closes on Escape, on a click anywhere else, after an action, when its
// window closes or changes workspace, and when the shown workspace changes.
// When the plugin is disabled or the shell reloads its plugins, the service
// removes the bind again.
Item {
  id: root

  readonly property string eventName: "io.github.weissi29.window-menu"
  // The global table window-menu.lua keeps its state in.
  readonly property string luaNamespace: "io_github_weissi29_window_menu"
  // Tells this instance's bind apart from one a newer instance installs
  // while this one is being torn down.
  readonly property string owner: Date.now() + "-" + Math.floor(Math.random() * 1e9)
  readonly property string luaPath: decodeURIComponent(String(Qt.resolvedUrl("window-menu.lua")).replace(/^file:\/\//, ""))
  readonly property bool luaPathUsable: luaPath.charAt(0) === "/" && luaPath.indexOf("]==]") === -1

  Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  property bool menuOpen: false
  property string address: ""
  property string monitorName: ""
  property real pointerX: 0
  property real pointerY: 0
  property bool floating: false
  property bool pinned: false
  property int workspaceId: 0
  property int monitorWorkspaceId: 0
  property string pid: ""
  property string workspaceName: ""
  property string appClass: ""
  property string title: ""
  // The size a tiled window pops out to, set for the menu's monitor in open().
  property int popOutWidth: 1300
  property int popOutHeight: 900

  // The menu's header: the window's title, or the app's name when it has none.
  readonly property string header: root.title ? root.title : root.appName(root.appClass)

  // --------------------------------------------------------------- the bind

  function installCode() {
    return "dofile([==[" + root.luaPath + "]==]).install(\"" + root.owner + "\")"
  }

  // Uses what install left in Hyprland, not the file: `omarchy plugin remove`
  // deletes the plugin folder right after disabling it.
  function uninstallCode() {
    return "local m = rawget(_G, \"" + root.luaNamespace + "\"); if m and m.uninstall then m.uninstall(\"" + root.owner + "\") end"
  }

  property bool installPending: false

  function installBind() {
    if (!root.luaPathUsable) {
      console.warn("window-menu: unusable plugin path, bind not installed: " + root.luaPath)
      return
    }
    if (installer.running) {
      root.installPending = true
      return
    }
    installer.command = ["hyprctl", "eval", root.installCode()]
    installer.running = true
  }

  Process {
    id: installer
    stdout: StdioCollector {
      onStreamFinished: {
        var reply = String(text).trim()
        if (reply !== "ok") console.warn("window-menu: installing the Hyprland bind failed: " + reply)
      }
    }
    onExited: {
      if (root.installPending) {
        root.installPending = false
        Qt.callLater(root.installBind)
      }
    }
  }

  Component.onCompleted: root.installBind()

  Component.onDestruction: Quickshell.execDetached(["hyprctl", "eval", root.uninstallCode()])

  // --------------------------------------------------------------- the user's actions

  readonly property string actionsPath: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
    + "/omarchy/extensions/window-menu.jsonc"
  property var userMenu: Actions.parse("")
  property var otherScreens: []

  // Read each time the menu opens, so an edit counts from the next click on.
  FileView {
    id: actionsFile
    path: root.actionsPath
    preload: false
    blockAllReads: true
    printErrors: false
  }

  function readActions() {
    actionsFile.reload()
    root.userMenu = Actions.forApp(Actions.parse(actionsFile.text()), root.appClass)
    if (root.userMenu.error) console.warn("window-menu: " + root.actionsPath + ": " + root.userMenu.error)
  }

  // The window goes to the command as environment variables, never as part of
  // the command line: a page chooses its window's title.
  function runAction(command) {
    Quickshell.execDetached({
      command: ["env", "-u", "MALLOC_CONF", "bash", "-lc", command],
      environment: {
        WINDOW_ADDRESS: root.address,
        WINDOW_PID: root.pid,
        WINDOW_CLASS: root.appClass,
        WINDOW_TITLE: root.title,
        WINDOW_WORKSPACE: root.workspaceName,
        WINDOW_MONITOR: root.monitorName
      }
    })
  }

  // --------------------------------------------------------------- the menu

  // "org.gnome.Nautilus" -> "Nautilus", "com.mitchellh.ghostty" -> "ghostty".
  function shortName(id) {
    var parts = String(id || "").split(".")
    return parts[parts.length - 1] || ""
  }

  function appName(id) {
    if (!id) return ""
    var entry = DesktopEntries.heuristicLookup(id)
    return entry && entry.name ? entry.name : root.shortName(id)
  }

  // Slot 1-10 of a workspace on its monitor's block of ten (see Omarchy's
  // default/hypr/monitor-workspaces.lua), 0 for a special workspace.
  function slotOf(id) { return id > 0 ? (id - 1) % 10 + 1 : 0 }
  function blockOf(id) { return id > 0 ? Math.floor((id - 1) / 10) : -1 }

  // Whether the window is in Omarchy's scratchpad on Super+S. The bind reports
  // every special workspace as 0, so this asks for the workspace by name.
  function inScratchpad(address) {
    var workspaces = Hyprland.workspaces.values
    for (var i = 0; i < workspaces.length; i++) {
      if (workspaces[i].name !== "special:scratchpad") continue
      var windows = workspaces[i].toplevels.values
      for (var j = 0; j < windows.length; j++)
        if ("0x" + windows[j].address === address) return true
    }
    return false
  }

  function open(fields) {
    var address = String(fields[1] || "")
    if (!/^0x[0-9a-f]+$/i.test(address)) return
    var screen = null
    for (var i = 0; i < Quickshell.screens.length; i++)
      if (Quickshell.screens[i].name === fields[2]) screen = Quickshell.screens[i]
    if (!screen) return

    root.address = address
    root.monitorName = String(fields[2])
    root.pointerX = Number(fields[3]) || 0
    root.pointerY = Number(fields[4]) || 0
    root.floating = fields[5] === "1"
    root.pinned = fields[6] === "1"
    root.workspaceId = parseInt(fields[7]) || 0
    root.monitorWorkspaceId = parseInt(fields[8]) || 0
    root.pid = String(parseInt(fields[9]) || "")
    root.workspaceName = String(fields[10] || "")
    root.appClass = String(fields[11] || "").slice(0, 256)
    root.title = fields.slice(12).join("|").slice(0, 512)
    root.otherScreens = Actions.otherScreens(Quickshell.screens, screen)
    root.readActions()
    // Omarchy's pop-out size, shrunk to fit a small screen.
    root.popOutWidth = Math.min(1300, Math.floor(screen.width * 0.85))
    root.popOutHeight = Math.min(900, Math.floor(screen.height * 0.85))
    menuWindow.screen = screen
    root.menuOpen = true
  }

  function close() {
    root.menuOpen = false
  }

  // A tiled window that starts floating keeps its tile size and lands wherever the
  // tile was, often over the bar. Pop it out like Omarchy's own Super+O does
  // (omarchy-hyprland-window-pop): 1300x900, or 85% of a smaller screen,
  // centered, on top.
  function popOut(window) {
    Hyprland.dispatch("hl.dsp.window.float({ action = \"enable\", " + window + " })")
    Hyprland.dispatch("hl.dsp.window.resize({ x = " + root.popOutWidth + ", y = " + root.popOutHeight + ", " + window + " })")
    Hyprland.dispatch("hl.dsp.window.center({ " + window + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + window + " })")
  }

  function act(action, argument) {
    var address = root.address
    root.close()
    // The address was checked against ^0x[0-9a-f]+$ in open().
    if (!address) return
    var window = "window = \"address:" + address + "\""

    if (action === "close") {
      Hyprland.dispatch("hl.dsp.window.close({ " + window + " })")
    } else if (action === "float") {
      if (root.floating) {
        if (root.pinned) Hyprland.dispatch("hl.dsp.window.pin({ " + window + " })")
        Hyprland.dispatch("hl.dsp.window.float({ action = \"disable\", " + window + " })")
      } else {
        root.popOut(window)
      }
    } else if (action === "fullscreen") {
      Hyprland.dispatch("hl.dsp.window.fullscreen({ mode = \"fullscreen\", action = \"toggle\", " + window + " })")
    } else if (action === "pin") {
      // Unpinning leaves the window floating where it is; Float tiles it again.
      if (!root.pinned && !root.floating) root.popOut(window)
      Hyprland.dispatch("hl.dsp.window.pin({ " + window + " })")
      if (!root.pinned) Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + window + " })")
    } else if (action === "move") {
      var block = root.blockOf(root.workspaceId)
      if (block < 0) block = Math.max(0, root.blockOf(root.monitorWorkspaceId))
      var id = block * 10 + Math.max(1, Math.min(10, parseInt(argument) || 1))
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + id + "\", follow = false, " + window + " })")
    } else if (action === "scratchpad") {
      // A pinned window shows on every workspace, so it would not go away.
      if (root.pinned) Hyprland.dispatch("hl.dsp.window.pin({ " + window + " })")
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"special:scratchpad\", follow = false, " + window + " })")
    } else if (action === "monitor") {
      // Onto the workspace that monitor shows. Actions.otherScreens checked the name.
      Hyprland.dispatch("hl.dsp.window.move({ monitor = \"" + argument + "\", follow = false, " + window + " })")
    } else if (action === "run") {
      root.runAction(argument)
    } else if (action === "edit") {
      Quickshell.execDetached(["omarchy-launch-editor", root.actionsPath])
    }
  }

  Connections {
    target: Hyprland

    function onRawEvent(event) {
      if (event.name === "custom") {
        var data = String(event.data)
        if (data.indexOf(root.eventName + "|") === 0) root.open(data.split("|"))
      } else if (event.name === "configreloaded") {
        // A reload starts a fresh Lua state without the bind.
        root.installBind()
      } else if (!root.menuOpen) {
        return
      } else if (event.name === "workspacev2" || event.name === "activespecialv2") {
        // The menu belongs to what was on screen when it opened.
        root.close()
      } else if (event.name === "closewindow" || event.name === "movewindowv2") {
        // A window closed or moved away some other way takes its menu along.
        if (root.addressIn(event.data) === root.address) root.close()
      }
    }
  }

  // The window address at the start of an event's data, as "0x...".
  function addressIn(data) {
    return "0x" + String(data).split(",")[0].replace(/^0x/, "")
  }

  PanelWindow {
    id: menuWindow
    // Right-to-left languages read this window mirrored.
    Binding { target: menuWindow.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
    Binding { target: menuWindow.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

    visible: root.menuOpen
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "io.github.weissi29.window-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    // The whole screen catches the click that closes the menu, so the click
    // does not also land in the window below.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.AllButtons
      onPressed: root.close()
    }

    Item {
      anchors.fill: parent
      focus: root.menuOpen
      Keys.onEscapePressed: root.close()
    }

    BorderSurface {
      id: menu

      // Opens down and right of the pointer, flipped where the screen ends.
      readonly property real gap: Style.space(2)
      width: Math.ceil(windowMenu.neededWidth) + menu.contentLeftInset + menu.contentRightInset
      height: windowMenu.implicitHeight + menu.contentTopInset + menu.contentBottomInset
      x: Math.max(0, root.pointerX + gap + width <= menuWindow.width ? root.pointerX + gap : root.pointerX - gap - width)
      y: Math.max(0, root.pointerY + gap + height <= menuWindow.height ? root.pointerY + gap : root.pointerY - gap - height)
      radius: Style.cornerRadius
      color: Commons.Color.popups.background
      borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
      padding: Style.spacing.sm
      opacity: root.menuOpen ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      // Clicks inside the menu stay in the menu.
      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
      }

      WindowMenu {
        id: windowMenu
        x: menu.contentLeftInset
        y: menu.contentTopInset
        width: menu.width - menu.contentLeftInset - menu.contentRightInset
        strings: catalog
        appName: root.header
        floating: root.floating
        pinned: root.pinned
        workspaceSlot: root.slotOf(root.workspaceId)
        inScratchpad: root.inScratchpad(root.address)
        monitors: root.otherScreens
        actions: root.userMenu.actions
        hidden: root.userMenu.hidden
        actionsBroken: root.userMenu.error !== ""
        onChosen: function(action, argument) { root.act(action, argument) }
      }
    }
  }
}
