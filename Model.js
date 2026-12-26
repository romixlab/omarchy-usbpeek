.pragma library

// Everything the panel shows, worked out from the JSON of usbpeek. No QML here, so the tests run without a shell.

var SCHEMA = 1
// The most that one answer or one line of usbpeek may hold. A tree of 30 devices takes about 0.1 MB.
var OUTPUT_MAX = 4 * 1024 * 1024
// Below this a device is taken to be reset or reflashed on purpose.
var REPEATS_MAX = 5
var REPEATS_WINDOW_MS = 60000

// The whole lines in `held` and `chunk` together, and the start of the next one as `held`. A line longer than `max` ends
// it: `tooLong` is set and nothing is held any more.
function splitLines(held, chunk, max) {
  var parts = chunk.split("\n")
  parts[0] = held + parts[0]
  for (var i = 0; i < parts.length; i++) if (parts[i].length > max) return { lines: parts.slice(0, i), held: "", tooLong: true }
  return { lines: parts.slice(0, -1), held: parts[parts.length - 1], tooLong: false }
}

// "1-1.4" as [1, 1, 4]; a root hub "usb1" as [1].
function place(path) {
  return String(path).replace(/^usb/, "").split(/[-.]/).map(Number)
}

function isPath(path) {
  return /^(usb\d+|\d+-\d+(\.\d+)*)$/.test(String(path))
}

function comparePlaces(a, b) {
  var x = place(a), y = place(b)
  for (var i = 0; i < Math.min(x.length, y.length); i++) if (x[i] !== y[i]) return x[i] - y[i]
  return x.length - y.length
}

// Every device of a snapshot, hubs before what is behind them.
function devices(snapshot) {
  var out = []
  function visit(device) {
    out.push(device)
    var ports = device.ports || []
    for (var i = 0; i < ports.length; i++) if (ports[i].device) visit(ports[i].device)
  }
  var roots = snapshot && snapshot.root_hubs ? snapshot.root_hubs : []
  for (var i = 0; i < roots.length; i++) visit(roots[i])
  return out
}

function count(snapshot) {
  return devices(snapshot).filter(function(d) { return d.kind === "device" }).length
}

function unique(list) {
  return list.filter(function(item, i) { return item && list.indexOf(item) === i })
}

function drivers(device) {
  return unique((device.interfaces || []).map(function(i) { return i.driver }))
}

// The device files that a person looks for.
function nodes(device) {
  var all = []
  var interfaces = device.interfaces || []
  for (var i = 0; i < interfaces.length; i++) all = all.concat(interfaces[i].nodes || [])
  var wanted = all.filter(function(n) {
    return n.subsystem === "tty" || n.subsystem === "video4linux" || n.subsystem === "net"
      || (n.subsystem === "block" && !/\d$/.test(n.name))
  })
  return unique(wanted.map(function(n) { return n.name }))
}

function overCurrent(device) {
  return (device.ports || []).reduce(function(sum, p) { return sum + (p.over_current_count || 0) }, 0)
}

// The rows of the tree. `gone` maps a place to the device that was there, `fresh` marks the places of new devices.
function treeRows(snapshot, gone, fresh, showRootHubs) {
  var present = {}
  var rows = devices(snapshot).map(function(d) { present[d.path] = true; return row(d, false) })
  for (var path in gone) if (!present[path]) rows.push(row(gone[path], true))
  rows = rows.filter(function(r) { return showRootHubs || r.kind !== "root_hub" })
  rows.sort(function(a, b) { return comparePlaces(a.path, b.path) })
  return rows

  function row(device, isGone) {
    var steps = place(device.path).length
    return {
      path: device.path,
      kind: device.kind,
      depth: Math.max(0, steps - (showRootHubs ? 1 : 2)),
      name: device.name || "",
      id: device.id || "",
      speed: device.speed || "",
      canDo: device.capable_of || "",
      drivers: drivers(device).join(", "),
      nodes: nodes(device).join(" "),
      overCurrent: overCurrent(device),
      gone: isGone,
      fresh: !isGone && !!fresh[device.path],
      tone: speedTone(device.speed),
      match: true,
      words: searchText(device),
      freshAt: isGone ? 0 : fresh[device.path] || 0
    }
  }
}

// The color group of a speed: up to full speed, high speed, or USB 3 and later.
function speedTone(speed) {
  if (!speed) return ""
  return /G$/.test(speed) ? "super" : speed === "480M" ? "high" : "low"
}

// Everything of a device that the filter looks in.
function searchText(device) {
  var parts = [device.path, device.id, device.name, device.manufacturer, device.product, device.serial, device.vendor_name,
    device.product_name, device.speed, device.class ? device.class.name : ""]
  var interfaces = device.interfaces || []
  for (var i = 0; i < interfaces.length; i++) {
    var it = interfaces[i]
    parts.push(it.name, it.driver, it.class ? it.class.name : "")
    parts = parts.concat((it.nodes || []).map(function(n) { return n.name }))
  }
  return unique(parts).join(" ").toLowerCase()
}

// The rows that hold every word of `query`, and the hubs above them with `match` false.
function filtered(rows, query) {
  var words = String(query).toLowerCase().split(/\s+/).filter(function(w) { return w !== "" })
  if (words.length === 0) return rows
  var found = rows.filter(function(r) { return words.every(function(w) { return r.words.indexOf(w) >= 0 }) })
  return rows.reduce(function(out, r) {
    if (found.indexOf(r) >= 0) out.push(r)
    else if (found.some(function(f) { return isAbove(r.path, f.path) })) out.push(Object.assign({}, r, { match: false }))
    return out
  }, [])
}

function isAbove(hub, path) {
  var x = place(hub), y = place(path)
  return x.length < y.length && x.every(function(n, i) { return n === y[i] })
}

// The place `by` matches away from `path`; the first match when `path` is not one. Empty when nothing matches.
function step(rows, path, by) {
  var matches = rows.filter(function(r) { return r.match }).map(function(r) { return r.path })
  if (matches.length === 0) return ""
  var at = matches.indexOf(path)
  return at < 0 ? matches[0] : matches[Math.max(0, Math.min(matches.length - 1, at + by))]
}

// The named colors of a theme's colors.toml, also from a theme that only numbers them.
function themeColors(text) {
  var found = {}, lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var match = lines[i].match(/^\s*(\w+)\s*=\s*["']?(#[0-9A-Fa-f]{6})\b/)
    if (match) found[match[1]] = match[2]
  }
  return {
    green: found.green || found.color2 || "",
    yellow: found.yellow || found.color3 || "",
    blue: found.blue || found.color4 || "",
    magenta: found.magenta || found.color5 || "",
    cyan: found.cyan || found.color6 || ""
  }
}

// The last minute of each device: BARS bars, each the highest rate of READINGS_PER_BAR readings, the newest last.
var BARS = 15
var READINGS_PER_BAR = 4

function emptyHistory() { return { readings: 0, peaks: {} } }

// `history` with a line of `usbpeek top --json` added.
function measured(history, activity) {
  var next = { readings: history.readings + 1, peaks: {} }
  var isNewBar = history.readings % READINGS_PER_BAR === 0
  var seconds = Math.max(1, activity.interval_ms) / 1000
  var loads = activity.devices || []
  for (var i = 0; i < loads.length; i++) {
    var old = history.peaks[loads[i].path] || []
    var bars = isNewBar || old.length === 0 ? old.concat([0]).slice(-BARS) : old.slice()
    bars[bars.length - 1] = Math.max(bars[bars.length - 1], loads[i].transfers / seconds)
    next.peaks[loads[i].path] = bars
  }
  return next
}

// Heights from 0 to 1 for the bars of a place. Each eighth is four times the rate of the one below, so that a mouse and
// a disk both show.
function heights(history, path) {
  return (history.peaks[path] || []).map(function(rate) {
    var bits = rate < 1 ? (rate > 0 ? 1 : 0) : Math.floor(Math.log(rate) / Math.LN2) + 1
    return Math.min(8, Math.ceil(bits / 2)) / 8
  })
}

// Turns the rows of a ListModel into `rows` by touching only what differs, so the view keeps its place. Rows are the
// same when `same` says so; their other values are set where they changed.
function sync(model, rows, same) {
  var head = 0, tail = 0
  while (head < model.count && head < rows.length && same(model.get(head), rows[head])) head++
  while (tail < model.count - head && tail < rows.length - head
         && same(model.get(model.count - 1 - tail), rows[rows.length - 1 - tail])) tail++
  if (model.count - head - tail > 0) model.remove(head, model.count - head - tail)
  if (rows.length - head - tail > 0) model.insert(head, rows.slice(head, rows.length - tail))
  for (var i = 0; i < rows.length; i++) {
    var old = model.get(i)
    for (var key in rows[i]) if (old[key] !== rows[i][key]) model.setProperty(i, key, rows[i][key])
  }
}

function samePlace(a, b) { return a.path === b.path }
function sameFact(a, b) { return a.type === b.type && a.key === b.key && a.label === b.label && a.depth === b.depth }

// The last row that belongs to the heading at `index`.
function lastOf(rows, index) {
  var last = index
  while (last + 1 < rows.length && rows[last + 1].depth > rows[index].depth) last++
  return last
}

// Where to scroll from `y` so that `top` to `bottom` shows: no further than needed, and never past `top`.
function reveal(y, height, top, bottom) {
  return Math.min(top, Math.max(y, bottom - height))
}

// The entries of `map` younger than `age`; the same map when none is older, so that nothing is redrawn.
function young(map, now, age, timeOf) {
  var out = {}, dropped = false
  for (var path in map) {
    if (now - timeOf(map[path]) < age) out[path] = map[path]
    else dropped = true
  }
  return dropped ? out : map
}

// What the changes of one update mean for the bar: `plugged` when something came or went, `trouble` when a port reported
// too much current or a device keeps coming back, with the device and the reason. `history` maps a place to the times it
// was added.
function judge(changes, history, now) {
  var out = { plugged: false, trouble: null }
  for (var i = 0; i < changes.length; i++) {
    var change = changes[i], path = change.device.path
    if (change.what !== "changed") out.plugged = true
    if (change.what === "added") {
      var times = (history[path] || []).filter(function(t) { return now - t < REPEATS_WINDOW_MS })
      times.push(now)
      history[path] = times
      if (times.length >= REPEATS_MAX) out.trouble = trouble("repeats", times.length)
    }
    if (change.what === "changed" && change.before && overCurrent(change.device) > overCurrent(change.before)) out.trouble = trouble("overCurrent", 1)
  }
  return out

  function trouble(why, times) {
    return { why: why, path: path, name: change.device.name || path, times: times, at: now }
  }
}

function textOf(block, name) {
  var fields = block.fields || []
  for (var i = 0; i < fields.length; i++) if (fields[i].name === name) return fields[i].text || String(fields[i].value)
  return ""
}

// The words beside a folded descriptor.
function blockSummary(block) {
  var names = {
    "Configuration": ["bMaxPower"],
    "Interface": ["bInterfaceNumber", "bInterfaceClass", "iInterface"],
    "Interface association": ["bFunctionClass"],
    "Endpoint": ["bEndpointAddress", "bmAttributes", "wMaxPacketSize"]
  }[block.name] || []
  return names.map(function(n) { return textOf(block, n) }).filter(function(t) { return t && t !== "none" }).join(", ")
}

function fieldValue(field) {
  var number = field.value === null || field.value === undefined ? "" : String(field.value)
  if (!field.text) return number
  return number && field.text !== number ? field.text + "  (" + number + ")" : field.text
}

// The rows of the right side. `detail` is the answer of `usbpeek show`, null until it is there. `open` maps the key
// of a section or descriptor to whether it is open; `t` translates. `problem` says why there is no answer, or is empty.
function detailRows(device, detail, open, t, problem) {
  var rows = []
  if (!device) return rows
  function isOpen(key, byDefault) { return open[key] === undefined ? byDefault : open[key] }
  function head(key, label, value, depth, byDefault, warning) {
    var opened = isOpen(key, byDefault)
    rows.push({ type: "head", key: key, label: label, value: value || "", depth: depth, open: opened, warning: warning || "", tone: "" })
    return opened
  }
  function field(label, value, depth, tone) {
    if (value !== null && value !== undefined && value !== "") rows.push({ type: "field", key: "", label: label, value: String(value), depth: depth, open: false, warning: "", tone: tone || "" })
  }
  function blocks(list, prefix, depth) {
    for (var i = 0; i < list.length; i++) {
      var key = prefix + "/" + i, block = list[i]
      if (!head(key, block.name, blockSummary(block), depth, false, (block.warnings || []).join("; "))) continue
      for (var f = 0; f < block.fields.length; f++) field(block.fields[f].name, fieldValue(block.fields[f]), depth + 1)
      blocks(block.children || [], key, depth + 1)
    }
  }

  if (head("summary", t("summary"), "", 0, true)) {
    field(t("place"), device.path, 1)
    field(t("id"), device.id, 1)
    field(t("manufacturer"), device.manufacturer, 1)
    field(t("product"), device.product, 1)
    field(t("serial"), device.serial, 1)
    field(t("vendor"), device.vendor_name, 1)
    field(t("class"), device.class ? device.class.name : "", 1)
    field(t("speed"), device.speed + (device.capable_of ? ", " + t("canDo").arg(device.capable_of) : ""), 1, speedTone(device.speed))
    field(t("usbVersion"), device.usb_version, 1)
    field(t("deviceVersion"), device.device_version, 1)
    if (device.max_power_ma !== null && device.max_power_ma !== undefined)
      field(t("power"), t(device.self_powered ? "powerSelf" : "powerBus").arg(device.max_power_ma), 1)
    field(t("powerState"), device.power_state, 1)
    field(t("node"), device.node, 1, "node")
  }
  var interfaces = device.interfaces || []
  if (interfaces.length && head("interfaces", t("interfaces"), "", 0, true)) {
    for (var i = 0; i < interfaces.length; i++) {
      var it = interfaces[i]
      var parts = [it.name, it.class ? it.class.name : "", it.driver || t("noDriver")]
      parts = parts.concat((it.nodes || []).map(function(n) { return n.node || n.name }))
      field(String(it.number), parts.filter(function(p) { return !!p }).join(", "), 1)
    }
  }
  if (!detail && problem) rows.push({ type: "field", key: "", label: t("descriptors"), value: t(problem), depth: 0, open: false, warning: t(problem), tone: "" })
  if (detail) {
    if (detail.descriptors.length && head("descriptors", t("descriptors"), "", 0, true)) blocks(detail.descriptors, "d", 1)
    if (detail.bos && detail.bos.length && head("capabilities", t("capabilities"), "", 0, true)) blocks(detail.bos, "b", 1)
    var reports = detail.reports || []
    if (reports.length && head("reports", t("reports"), "", 0, false)) {
      for (var r = 0; r < reports.length; r++) {
        if (reports.length > 1) field(t("interface"), reports[r].interface, 1)
        blocks(reports[r].items, "r/" + r, 1)
      }
    }
  }
  return rows
}

// Every key that can be open, for "open all".
function allKeys(detail) {
  var keys = ["summary", "interfaces", "descriptors", "capabilities", "reports"]
  function walk(list, prefix) {
    for (var i = 0; i < list.length; i++) {
      keys.push(prefix + "/" + i)
      walk(list[i].children || [], prefix + "/" + i)
    }
  }
  if (detail) { walk(detail.descriptors, "d"); walk(detail.bos || [], "b"); (detail.reports || []).forEach(function(r, i) { walk(r.items, "r/" + i) }) }
  return keys
}
