# Window Menu

An [Omarchy](https://omarchy.org) shell plugin: right click a window's border and a menu opens at the pointer, for exactly that window.

![The window menu open on the border of a terminal](preview.png)

The menu offers:

- **Close** the window
- **Float** it, or tile it again (a tiled window pops out to 1300x900, centered, like Omarchy's own pop-out)
- **Fullscreen**
- **On all workspaces** (Hyprland's pin; a tiled window pops out first)
- **Move to workspace** 1 to 9, without following it

It acts on the window you clicked, not on the focused one, follows the Omarchy theme and language, and closes on Escape, on a click anywhere else, after an action, or when its window closes.

## Install

```
omarchy plugin add https://github.com/weissi29/omarchy-window-menu --enable
```

Nothing else to set up: the plugin adds its Hyprland bind itself when the shell loads it. It writes no files and does not touch your Hyprland configuration.

## Use

Right click without modifier keys on a window's border, or just outside it. The area is Hyprland's own border grab zone, the strip where you can drag to resize: `general.border_size` plus `general.extend_border_grab_area` around each window (10 px with Omarchy's defaults). Between two tiled windows the nearer one gets the menu; a floating window lies above tiled ones.

A right click anywhere else, above all inside a window, reaches the app exactly as before.

## How it works

The plugin has two halves:

- `window-menu.lua` runs inside Hyprland. It adds one bind on the right mouse button. Its function tests the pointer against the border zones with Hyprland's Lua API (`hl.get_cursor_pos`, `hl.get_windows`, `hl.get_monitor_at`, `hl.get_config`, `hl.get_layers`). On a border it keeps the click and sends a custom event on Hyprland's event socket (`hl.dsp.event`). Anywhere else it returns `{ pass_event = true }`, so Hyprland hands the click on unchanged. No process starts per click; the test takes a few microseconds.
- `Service.qml` runs in the Omarchy shell. It reads that event and draws the menu on an overlay layer at the pointer. The actions are Hyprland dispatchers addressed to the window by its address.

The bind's lifetime follows the plugin's:

- When the shell loads the plugin, the service loads `window-menu.lua` with `hyprctl eval`.
- A Hyprland config reload (`hyprctl reload`, or a saved config file) starts a fresh Lua state without runtime binds, so the service adds the bind again on Hyprland's `configreloaded` event.
- When the plugin is disabled, removed, or reloaded by the shell, the service removes the bind through the handle `hl.bind` returned. Other binds on the right button, including your own, are never touched. All Lua state lives in one global table, `io_github_weissi29_window_menu`.

## When there is no menu

- **Fullscreen**: a fullscreen window has no border, and a workspace with a fullscreen window gets no menu at all.
- **Picture-in-picture**: windows Omarchy tags `pip` and Google Meet's floating, pinned overlay window are left alone.
- **Small shell surfaces**: a launcher, popup or other small surface on the top or overlay layer that covers the spot takes the click itself.
- **`general.resize_on_border` off**: without Hyprland's border grab zone there is no border to click. Omarchy turns it on by default.

## Known limitations

- **Bar, dock and notifications.** Omarchy draws these on surfaces that stretch across the whole monitor and accept input only where something is shown. Hyprland's Lua API reports a surface's size but not that input area, so the plugin cannot tell whether such a surface is under the pointer. A right click on a notification or a dock item that sits within the grab zone of a window opens the window menu instead.
- **Your own right-click binds.** Hyprland runs every bind that matches. A bind of yours on the plain right button keeps working; on a window border both run.
- **Something under the grab zone.** The grab zone reaches a few pixels past the window's edge. A right click there that would have gone to the desktop or to another window's content opens the menu instead. This is the same area where a left drag resizes the window.
- **Workspaces 1 to 9** count within the monitor's own block of ten workspaces, as Omarchy numbers them per monitor.
- **Shell killed.** If the shell is killed instead of shut down, the bind stays in Hyprland until the next config reload, and border right clicks do nothing until then. `hyprctl reload` or restarting the shell clears it.
- **Updating.** A running shell may not pick up new service code at once. If an update does not seem to apply, or the shell logs "File name case mismatch" for the plugin, run `omarchy restart shell`.

## Disable or remove

```
omarchy plugin disable io.github.weissi29.window-menu
omarchy plugin remove io.github.weissi29.window-menu
```

Either takes the bind out of Hyprland right away. `omarchy plugin enable io.github.weissi29.window-menu` turns it back on.

## Compatibility

- Omarchy 4.5 and 4.6 or later (Hyprland with the Lua configuration). Tested on Omarchy 4.6.1 with Hyprland 0.57.2.
- No dependencies beyond Omarchy itself; `hyprctl` ships with Hyprland.
- Languages: English and German. Strings live in `i18n/`; other languages fall back to English. Translations are welcome.

## License

[MIT](LICENSE)
