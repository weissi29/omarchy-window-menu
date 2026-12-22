# Window Menu

Right click a window's border for a menu that acts on exactly that window, without focusing it first.

![Right click on the border between two windows, choose workspace 3, the window moves there](preview.gif)

The menu opens at the pointer and offers:

- **Close**
- **Float**, or tile again (a tiled window pops out to up to 1300x900, centered, like Omarchy's own pop-out)
- **Fullscreen**
- **On all workspaces**
- **Move to left, right, upper or lower monitor**, one row for each other monitor, onto the workspace it shows
- **Move to scratchpad** (Super+S)
- **Move to workspace** 1 to 9
- **Your own actions**, see below

Moving a window never takes you along with it.

It follows the Omarchy theme and language and closes on Escape or a click anywhere else.

## Install

```
omarchy plugin add https://github.com/weissi29/omarchy-window-menu --enable
```

Nothing else to set up. The plugin writes no files and does not touch your Hyprland configuration.

## Use

Right click, without modifier keys, on a window's border or just outside it: the strip where a left drag resizes the window (10 px with Omarchy's defaults). Between two tiled windows the nearer one gets the menu.

A right click anywhere else, above all inside a window, reaches the app exactly as before.

## Add your own actions

Create `~/.config/omarchy/extensions/window-menu.jsonc`, next to the file that extends the Omarchy menu. One line is one row, and saving is enough: the menu reads the file each time it opens.

```jsonc
{
  "kill": { "label": "Force quit", "action": "kill -9 $WINDOW_PID" },
  "copy-title": { "label": "Copy title", "action": "wl-copy -- \"$WINDOW_TITLE\"" },
  "game": { "label": "Send to workspace 5", "class": "steam_app_.*", "action": "hyprctl dispatch \"hl.dsp.window.move({ workspace = '5', follow = false, window = 'address:$WINDOW_ADDRESS' })\"" },
  "pin": false
}
```

- `label`: the row's text.
- `action`: the shell command to run. It finds the window in `$WINDOW_ADDRESS`, `$WINDOW_PID`, `$WINDOW_CLASS`, `$WINDOW_TITLE`, `$WINDOW_WORKSPACE` and `$WINDOW_MONITOR`. Keep `"$WINDOW_TITLE"` in quotes; web pages choose their title.
- `class` (optional): show the row only for windows of this class, a regular expression that has to match all of it. `hyprctl clients` lists the classes.
- `false` hides a built-in row: `close`, `float`, `fullscreen`, `pin`, `monitor`, `scratchpad` or `workspace`. An action with one of these names takes that row's place.

If the file has a mistake, the menu keeps working and shows **Fix window-menu.jsonc**, which opens it in your editor. `journalctl --user -g window-menu` says what is wrong.

## Remove

```
omarchy plugin remove io.github.weissi29.window-menu
```

`omarchy plugin disable io.github.weissi29.window-menu` turns it off and `enable` back on. Either way the right click is back to normal at once.

## Good to know

- No menu on fullscreen windows, picture-in-picture overlays, or where a launcher or popup covers the border.
- Your own right-click binds keep working; on a border both run.
- Workspaces 1 to 9 count within the monitor's own block of ten, as Omarchy numbers them per monitor.

<details>
<summary><b>How it works</b></summary>

The plugin has two halves:

- `window-menu.lua` runs inside Hyprland. It adds one bind on the right mouse button. Its function tests the pointer against Hyprland's own border grab zone (`general.border_size` plus `general.extend_border_grab_area`, while `general.resize_on_border` is on) with Hyprland's Lua API (`hl.get_cursor_pos`, `hl.get_monitor_at`, `hl.get_workspace_windows`, `hl.get_config`, `hl.get_layers`). Of a tab group only the shown tab counts. On a border it keeps the click and sends a custom event on Hyprland's event socket (`hl.dsp.event`). Anywhere else it returns `{ pass_event = true }`, so Hyprland hands the click on unchanged; if the test ever fails with an error, the click is passed on too. No process starts per click, only when you choose an action of your own; the test takes a few microseconds.
- `Service.qml` runs in the Omarchy shell. It reads that event and draws the menu on an overlay layer at the pointer. The actions are Hyprland dispatchers addressed to the window by its address, so a change of focus meanwhile does not redirect them. The menu also closes when its window closes or moves to another workspace, and when the shown workspace changes.

The bind's lifetime follows the plugin's:

- When the shell loads the plugin, the service loads `window-menu.lua` with `hyprctl eval`.
- A Hyprland config reload (`hyprctl reload`, or a saved config file) starts a fresh Lua state without runtime binds, so the service adds the bind again on Hyprland's `configreloaded` event.
- When the plugin is disabled, removed, or reloaded by the shell, the service removes the bind through the handle `hl.bind` returned. Other binds on the right button, including your own, are never touched. All Lua state lives in one global table, `io_github_weissi29_window_menu`.

</details>

<details>
<summary><b>Known limitations</b></summary>

- **Bar, dock and notifications.** Omarchy draws these on surfaces that stretch across the whole monitor and accept input only where something is shown. Hyprland's Lua API reports a surface's size but not that input area, so the plugin cannot tell whether such a surface is under the pointer. A right click on a notification or a dock item that sits within the grab zone of a window opens the window menu instead.
- **Popups of apps.** Context menus, dropdowns and other popups an app opens are not windows to Hyprland's Lua API, so the plugin cannot see them. A right click on such a popup where it overlaps a neighbouring window's grab zone opens the window menu instead.
- **Something under the grab zone.** The grab zone reaches a few pixels past the window's edge. A right click there that would have gone to the desktop or to another window's content opens the menu instead. This is the same area where a left drag resizes the window.
- **`general.resize_on_border` off.** Without Hyprland's border grab zone there is no border to click. Omarchy turns it on by default.
- **Shell killed.** If the shell is killed instead of shut down, the bind stays in Hyprland until the next config reload, and border right clicks do nothing until then. `hyprctl reload` or restarting the shell clears it.
- **Updating.** A running shell may not pick up new service code at once. If an update does not seem to apply, or the shell logs "File name case mismatch" for the plugin, run `omarchy restart shell`.

</details>

## Compatibility

- Omarchy 4.5 and 4.6 or later (Hyprland with the Lua configuration). Tested on Omarchy 4.6.1 with Hyprland 0.57.2, on scaled, rotated and multiple monitors.
- No dependencies beyond Omarchy itself; `hyprctl` ships with Hyprland.
- Languages: English and German. Strings live in `i18n/`; other languages fall back to English. Translations are welcome.

## License

[MIT](LICENSE)
