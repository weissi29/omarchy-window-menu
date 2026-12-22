-- Window Menu: the Hyprland half of the plugin.
--
-- Service.qml loads this file into Hyprland's Lua state with `hyprctl eval`
-- when the plugin starts and again after every config reload (a reload starts
-- a fresh Lua state and drops runtime binds). It adds one bind: a right click
-- without modifiers. The bind's function runs inside the compositor, so a
-- click costs no process. It tests the pointer against the border grab zone of
-- the windows on its monitor:
--
--   * on a border, it keeps the click and sends a custom event on Hyprland's
--     event socket, which the shell reads to open the menu at the pointer;
--   * anywhere else it returns { pass_event = true }, so the click reaches the
--     app or surface below exactly as without the plugin.
--
-- The grab zone is Hyprland's own: general.border_size plus
-- general.extend_border_grab_area around each window, and only while
-- general.resize_on_border is on (Omarchy's default).
--
-- All state lives in one global table named after the plugin id, and the bind
-- is removed through its own handle, so no other bind on the right button is
-- touched.

local NAMESPACE = "io_github_weissi29_window_menu"
local EVENT = "io.github.weissi29.window-menu"
local KEY = "mouse:273"

local M = rawget(_G, NAMESPACE) or {}
_G[NAMESPACE] = M

local function inside(px, py, x, y, w, h)
  return px >= x and px < x + w and py >= y and py < y + h
end

-- How far outside a box the point lies, 0 inside it.
local function distance(px, py, x, y, w, h)
  local dx = math.max(x - px, 0, px - (x + w - 1))
  local dy = math.max(y - py, 0, py - (y + h - 1))
  return math.max(dx, dy)
end

local function enabled(value)
  return value == true or (type(value) == "number" and value ~= 0)
end

local function has_tag(window, name)
  for _, tag in ipairs(window.tags or {}) do
    -- Tags set by a window rule carry a trailing "*".
    if tag == name or tag == name .. "*" then
      return true
    end
  end
  return false
end

-- Picture-in-picture overlays get no menu: Omarchy tags them "pip", and
-- Google Meet's overlay is a pinned floating browser window titled
-- "Meet - <meeting>" (both rules in Omarchy's default/hypr/apps/pip.lua).
local function is_pip(window)
  if has_tag(window, "pip") then
    return true
  end
  return window.floating and window.pinned and has_tag(window, "chromium-based-browser")
    and (window.title or ""):match("^Meet %- .+") ~= nil
end

-- The monitor's size in layout pixels, the space windows, layers and the
-- pointer are measured in: its mode divided by its scale, with width and
-- height swapped while it is turned by 90 or 270 degrees (odd transforms).
local function logical_size(monitor)
  local scale = monitor.scale or 1
  if scale <= 0 then
    scale = 1
  end
  local w, h = monitor.width / scale, monitor.height / scale
  if (monitor.transform or 0) % 2 == 1 then
    w, h = h, w
  end
  return w, h
end

-- A small shell surface (a launcher, a popup, an OSD) on the top or overlay
-- layer that holds the point takes the click itself. Surfaces that stretch
-- across their monitor are skipped: Omarchy's bar, dock and notification
-- column are drawn that way and only take input where something is shown,
-- and Hyprland's Lua API reports a layer's geometry, not its input region.
local function over_small_layer(px, py, monitor)
  local mw, mh = logical_size(monitor)
  for _, layer in ipairs(hl.get_layers({ monitor = monitor }) or {}) do
    if layer.mapped and (layer.layer or 0) >= 2 and inside(px, py, layer.x, layer.y, layer.w, layer.h) then
      local spans = layer.w >= mw - 1 or layer.h >= mh - 1
      if not spans then
        return true
      end
    end
  end
  return false
end

-- Of a tab group only the shown member can be clicked: the others keep their
-- geometry and are not hidden, but lie behind it.
local function shown(window)
  if window.hidden then
    return false
  end
  local group = window.group
  local current = group and group.current
  return not current or current.address == window.address
end

-- The windows that can lie under the pointer on `monitor`, bottom to top:
-- those of the workspace it shows and, while a special workspace is open over
-- the regular one, the regular one's pinned windows (a pinned window moves
-- along to whichever regular workspace is active).
local function candidates(monitor, workspace)
  local windows = hl.get_workspace_windows(workspace) or {}
  local regular = monitor.active_workspace
  if monitor.active_special_workspace and regular then
    for _, window in ipairs(hl.get_workspace_windows(regular) or {}) do
      if window.pinned then
        table.insert(windows, window)
      end
    end
  end
  return windows
end

-- The window whose border zone holds the point and the monitor it lies on,
-- or nil.
function M.hit(px, py)
  if not enabled(hl.get_config("general.resize_on_border")) then
    return nil
  end
  local grab = (hl.get_config("general.border_size") or 0) + (hl.get_config("general.extend_border_grab_area") or 0)
  if grab <= 0 then
    return nil
  end

  local monitor = hl.get_monitor_at(px, py)
  if not monitor then
    return nil
  end
  -- A fullscreen or maximized window leaves no border on its workspace.
  local workspace = monitor.active_special_workspace or monitor.active_workspace
  if not workspace or workspace.has_fullscreen then
    return nil
  end

  local floating, tiled = {}, {}
  for _, window in ipairs(candidates(monitor, workspace)) do
    if shown(window) then
      table.insert(window.floating and floating or tiled, window)
    end
  end

  local found = nil

  -- Hyprland lists windows bottom to top: the last floating one is on top.
  for i = #floating, 1, -1 do
    local window = floating[i]
    local at, size = window.at, window.size
    if inside(px, py, at.x, at.y, size.x, size.y) then
      return nil
    end
    if inside(px, py, at.x - grab, at.y - grab, size.x + 2 * grab, size.y + 2 * grab) then
      found = window
      break
    end
  end

  if not found then
    -- Between two tiled windows the nearer one wins.
    local best_distance = nil
    for _, window in ipairs(tiled) do
      local at, size = window.at, window.size
      if inside(px, py, at.x, at.y, size.x, size.y) then
        return nil
      end
      local d = distance(px, py, at.x, at.y, size.x, size.y)
      if d <= grab and (not best_distance or d < best_distance) then
        found, best_distance = window, d
      end
    end
  end

  if not found or is_pip(found) or over_small_layer(px, py, monitor) then
    return nil
  end
  return found, monitor
end

-- Opens the menu for a hit and keeps the click; anything else goes on as
-- before.
function M.click()
  local cursor = hl.get_cursor_pos()
  if not cursor then
    return { pass_event = true }
  end
  local window, monitor = M.hit(cursor.x, cursor.y)
  if not window then
    return { pass_event = true }
  end

  local ws = window.workspace
  local active = monitor.active_workspace
  local fields = {
    EVENT,
    window.address,
    monitor.name,
    math.floor(cursor.x - monitor.x),
    math.floor(cursor.y - monitor.y),
    window.floating and 1 or 0,
    window.pinned and 1 or 0,
    (ws and ws.id) or 0,
    (active and active.id) or 0,
    window.pid or 0,
    (((ws and ws.name) or ""):gsub("[|\r\n]", " ")),
    ((window.class or ""):gsub("[|\r\n]", " ")),
    ((window.title or ""):gsub("[\r\n]", " ")),
  }
  for i, value in ipairs(fields) do
    fields[i] = tostring(value)
  end
  hl.dispatch(hl.dsp.event(table.concat(fields, "|")))
end

-- The bind's function. Hyprland counts a bind whose function throws as having
-- taken the click, which would swallow every right click on the desktop, so
-- an error lets the click through and is logged once.
local function on_click()
  local ok, result = pcall(M.click)
  if ok then
    return result
  end
  if not M.failed then
    M.failed = true
    print("window-menu: " .. tostring(result))
  end
  return { pass_event = true }
end

-- Adds the bind for the shell instance `owner`, replacing one added before.
function M.install(owner)
  if M.bind then
    M.bind:remove()
  end
  M.owner = owner
  M.bind = hl.bind(KEY, on_click, { description = "Window menu on a window border" })
end

-- Removes the bind, but only if `owner` still owns it: while the shell reloads
-- its plugins, the new instance can install before the old one is gone.
function M.uninstall(owner)
  if M.owner ~= owner then
    return
  end
  if M.bind then
    M.bind:remove()
  end
  M.bind, M.owner = nil, nil
end

return M
