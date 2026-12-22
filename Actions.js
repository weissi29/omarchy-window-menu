.pragma library

// Reads the user's actions file and names the directions of other monitors.
// Plain functions without QML types, so they can be tested outside the shell.

// JSON with // and /* */ comments and trailing commas. Strings are copied as
// they are, so a URL in an action keeps its slashes.
function stripJsonc(text) {
  return String(text)
    .replace(/("(?:[^"\\]|\\.)*")|\/\/[^\n]*|\/\*[\s\S]*?\*\//g, function(match, string) { return string || " " })
    .replace(/("(?:[^"\\]|\\.)*")|,(?=\s*[}\]])/g, function(match, string) { return string || "" })
}

function oneLine(value) {
  return String(value).replace(/\s+/g, " ").trim().slice(0, 80)
}

// The file's entries as { hidden, actions, error }. `hidden` maps the ids of
// built-in rows to leave out, `actions` lists the user's rows in file order,
// and `error` says what is wrong with the file. A bad entry is skipped and the
// others stay.
function parse(text) {
  var result = { hidden: {}, actions: [], error: "" }
  var json = stripJsonc(text)
  if (!json.trim()) return result

  var entries
  try {
    entries = JSON.parse(json)
  } catch (e) {
    result.error = String(e)
    return result
  }
  if (!entries || typeof entries !== "object" || Array.isArray(entries)) {
    result.error = "the file must hold one { } object"
    return result
  }

  for (var id in entries) {
    var entry = entries[id]
    if (entry === false) {
      result.hidden[id] = true
      continue
    }
    var problem = ""
    var pattern = null
    if (!entry || typeof entry !== "object" || typeof entry.action !== "string" || !entry.action.trim()) {
      problem = "needs an \"action\""
    } else if (entry["class"] !== undefined) {
      try {
        pattern = new RegExp("^(?:" + entry["class"] + ")$", "i")
      } catch (e) {
        problem = "has a \"class\" that is not a regular expression"
      }
    }
    if (problem) {
      if (!result.error) result.error = "\"" + id + "\" " + problem
      continue
    }
    result.actions.push({ id: id, label: oneLine(entry.label || id), action: entry.action, pattern: pattern })
  }
  return result
}

// The parsed file narrowed to one window's app. An action named like a built-in
// row takes that row's place, in the apps the action is for.
function forApp(menu, appClass) {
  var hidden = Object.assign({}, menu.hidden)
  var actions = menu.actions.filter(function(action) { return !action.pattern || action.pattern.test(appClass) })
  actions.forEach(function(action) { hidden[action.id] = true })
  return { hidden: hidden, actions: actions, error: menu.error }
}

// Every screen but `from`, with the side of `from` it lies on. Two screens on
// the same side get no side, so the menu names them instead.
function otherScreens(screens, from) {
  var others = []
  var count = {}
  for (var i = 0; i < screens.length; i++) {
    var screen = screens[i]
    if (screen.name === from.name || !/^[A-Za-z0-9._-]+$/.test(screen.name)) continue
    var dx = (screen.x + screen.width / 2 - from.x - from.width / 2) / (screen.width + from.width)
    var dy = (screen.y + screen.height / 2 - from.y - from.height / 2) / (screen.height + from.height)
    var side = Math.abs(dx) >= Math.abs(dy) ? (dx < 0 ? "left" : "right") : (dy < 0 ? "above" : "below")
    count[side] = (count[side] || 0) + 1
    others.push({ name: screen.name, side: side })
  }
  others.forEach(function(other) { if (count[other.side] > 1) other.side = "" })
  return others
}
