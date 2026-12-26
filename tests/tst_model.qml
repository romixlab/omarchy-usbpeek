import QtQuick
import QtTest
import "../Model.js" as Model

TestCase {
  name: "Model"

  function device(path, extra) {
    return Object.assign({ path: path, kind: "device", address: 5, id: "1209:0001", name: "Example " + path, speed: "480M", interfaces: [], ports: [] }, extra || {})
  }
  function snapshot(devices) {
    var ports = devices.map(function(d, i) { return { number: i + 1, over_current_count: 0, device: d } })
    var hub = device("1-1", { kind: "hub", ports: ports })
    return { schema: 1, root_hubs: [device("usb1", { kind: "root_hub", ports: [{ number: 1, device: hub }] })] }
  }
  function paths(rows) { return rows.map(function(r) { return r.path }).join(" ") }
  function t(key) { return key }

  function test_tree_order_and_depth() {
    var s = snapshot([device("1-1.2"), device("1-1.10")])
    var rows = Model.treeRows(s, {}, {}, false)
    compare(paths(rows), "1-1 1-1.2 1-1.10")
    compare(rows.map(function(r) { return r.depth }), [0, 1, 1])
    compare(paths(Model.treeRows(s, {}, {}, true)), "usb1 1-1 1-1.2 1-1.10")
    compare(Model.count(s), 2)
  }

  function test_unplugged_stays_at_its_place_until_replaced() {
    var s = snapshot([device("1-1.1"), device("1-1.3")])
    var rows = Model.treeRows(s, { "1-1.2": device("1-1.2"), "1-1.3": device("1-1.3") }, { "1-1.1": 1 }, false)
    compare(paths(rows), "1-1 1-1.1 1-1.2 1-1.3")
    compare(rows.map(function(r) { return r.gone }), [false, false, true, false])
    compare(rows.map(function(r) { return r.fresh }), [false, true, false, false])
  }

  function test_five_returns_in_a_minute_are_trouble() {
    var history = {}, added = [{ what: "added", device: device("1-1.1") }]
    compare(Model.judge(added, history, 0), { plugged: true, trouble: null })
    for (var i = 1; i < 4; i++) compare(Model.judge(added, history, i * 1000).trouble, null)
    compare(Model.judge(added, history, 4000).trouble, { why: "repeats", path: "1-1.1", name: "Example 1-1.1", times: 5, at: 4000 })
    compare(Model.judge(added, history, 500000).trouble, null)
  }

  function test_the_filter_keeps_the_hubs_above() {
    var serial = device("1-1.2", { name: "Probe", interfaces: [{ number: 0, driver: "cdc_acm", nodes: [{ name: "ttyACM0", subsystem: "tty" }] }] })
    var rows = Model.treeRows(snapshot([device("1-1.1"), serial]), {}, {}, true)
    verify(Model.filtered(rows, "  ") === rows)
    var found = Model.filtered(rows, "PROBE acm0")
    compare(paths(found), "usb1 1-1 1-1.2")
    compare(found.map(function(r) { return r.match }), [false, false, true])
    compare(Model.filtered(rows, "probe nothing"), [])
    verify(!Model.isAbove("1-1", "1-10.1"))
    compare(Model.step(found, "1-1", 1), "1-1.2")
    compare(Model.step(rows, "1-1.1", 1), "1-1.2")
    compare(Model.step(rows, "1-1.2", 1), "1-1.2")
    compare(Model.step([], "1-1", 1), "")
  }

  function test_lines_have_a_limit() {
    compare(Model.splitLines("ab", "c\nde\nf", 3), { lines: ["abc", "de"], held: "f", tooLong: false })
    compare(Model.splitLines("ab", "c", 3), { lines: [], held: "abc", tooLong: false })
    compare(Model.splitLines("abc", "\n", 3), { lines: ["abc"], held: "", tooLong: false })
    compare(Model.splitLines("abc", "d", 3), { lines: [], held: "", tooLong: true })
    compare(Model.splitLines("", "a\nbcde\nf", 3), { lines: ["a"], held: "", tooLong: true })
  }

  function test_the_details_say_why_there_are_none() {
    var rows = Model.detailRows(device("1-1.1"), null, {}, t, "noAnswer")
    compare(rows[rows.length - 1].warning, "noAnswer")
    verify(Model.detailRows(device("1-1.1"), null, {}, t, "").every(function(r) { return r.warning === "" }))
  }

  function test_colors() {
    compare(["1.5M", "12M", "480M", "5G", "10G", ""].map(Model.speedTone), ["low", "low", "high", "super", "super", ""])
    var named = Model.themeColors('blue = "#0000aa" # sky\ncolor4 = "#111111"\ncolor2 = "#00aa00"\nred = "tomato"')
    compare(named, { green: "#00aa00", yellow: "", blue: "#0000aa", magenta: "", cyan: "" })
  }

  ListModel { id: list }

  function test_sync_touches_only_what_differs() {
    function fact(key, open) { return { type: "head", key: key, label: key, depth: 0, open: !!open, value: "" } }
    list.clear()
    Model.sync(list, [fact("a"), fact("b"), fact("c")], Model.sameFact)
    var inserted = 0, removed = 0
    function onInsert(parent, first, last) { inserted += last - first + 1 }
    function onRemove(parent, first, last) { removed += last - first + 1 }
    list.rowsInserted.connect(onInsert)
    list.rowsRemoved.connect(onRemove)
    Model.sync(list, [fact("a"), fact("b", true), fact("b1"), fact("b2"), fact("c")], Model.sameFact)
    compare([inserted, removed, list.count, list.get(1).open, list.get(4).key], [2, 0, 5, true, "c"])
    Model.sync(list, [fact("a"), fact("b"), fact("c")], Model.sameFact)
    compare([inserted, removed, list.count, list.get(1).open], [2, 2, 3, false])
    Model.sync(list, [], Model.sameFact)
    compare(list.count, 0)
    list.rowsInserted.disconnect(onInsert)
    list.rowsRemoved.disconnect(onRemove)
  }

  function test_reveal_scrolls_no_further_than_needed() {
    compare(Model.reveal(50, 100, 60, 120), 50)
    compare(Model.reveal(50, 100, 120, 200), 100)
    compare(Model.reveal(50, 100, 120, 400), 120)
    compare(Model.lastOf([{ depth: 0 }, { depth: 1 }, { depth: 2 }, { depth: 1 }], 1), 2)
  }

  function test_marks_grow_old() {
    function self(t) { return t }
    var map = { "1-1.1": 1000, "1-1.2": 5000 }
    verify(Model.young(map, 6000, 6000, self) === map)
    compare(Model.young(map, 7000, 6000, self), { "1-1.2": 5000 })
    compare(Model.young(map, 20000, 6000, self), {})
  }

  function test_only_more_current_is_trouble() {
    function hub(n) { return device("1-1", { kind: "hub", ports: [{ number: 1, over_current_count: n, device: null }] }) }
    compare(Model.judge([{ what: "changed", device: hub(3), before: hub(2) }], {}, 7), { plugged: false, trouble: { why: "overCurrent", path: "1-1", name: "Example 1-1", times: 1, at: 7 } })
    compare(Model.judge([{ what: "changed", device: hub(2), before: hub(2) }], {}, 0), { plugged: false, trouble: null })
  }

  function test_details_fold() {
    var endpoint = { name: "Endpoint", fields: [{ name: "bEndpointAddress", value: 129, text: "1 IN" }], warnings: ["too short"] }
    var detail = { descriptors: [{ name: "Configuration", fields: [], children: [endpoint] }], bos: [] }
    var closed = Model.detailRows(device("1-1.1"), detail, {}, t)
    compare(closed[closed.length - 1].label, "Configuration")
    var open = Model.detailRows(device("1-1.1"), detail, { "d/0": true, "d/0/0": true }, t)
    compare(open[open.length - 1].value, "1 IN  (129)")
    compare(open[open.length - 2].warning, "too short")
    compare(Model.allKeys(detail).slice(5), ["d/0", "d/0/0"])
  }

  function test_hid_reports_are_folded() {
    var item = { name: "Collection", fields: [{ name: "Type", value: 1, text: "Application" }], children: [] }
    var detail = { descriptors: [], bos: [], reports: [{ interface: 2, items: [item] }] }
    var closed = Model.detailRows(device("1-1.1"), detail, {}, t)
    compare(closed[closed.length - 1].key, "reports")
    var open = Model.detailRows(device("1-1.1"), detail, { "reports": true, "r/0/0": true }, t)
    compare(open[open.length - 1].value, "Application  (1)")
    compare(Model.allKeys(detail).slice(5), ["r/0/0"])
  }

  function test_the_last_minute() {
    var history = Model.emptyHistory()
    function add(transfers) {
      history = Model.measured(history, { interval_ms: 2000, devices: [{ path: "1-1", transfers: transfers }] })
    }
    ;[0, 2000, 0, 0, 2].forEach(add)
    compare(history.peaks["1-1"], [1000, 1])
    compare(Model.heights(history, "1-1"), [5 / 8, 1 / 8])
    compare(Model.heights(history, "1-2"), [])
    for (var i = 0; i < 100; i++) add(0)
    compare(history.peaks["1-1"].length, Model.BARS)
    compare(Model.heights(history, "1-1")[0], 0)
  }

  function test_only_places_become_arguments() {
    verify(Model.isPath("1-1.4.2") && Model.isPath("usb3"))
    verify(!Model.isPath("--help") && !Model.isPath("1-1;x") && !Model.isPath(""))
  }

  function test_missing_parts_do_no_harm() {
    compare(Model.treeRows(null, {}, {}, false), [])
    compare(Model.detailRows(null, null, {}, t), [])
    verify(Model.detailRows({ path: "1-1" }, null, {}, t).length > 0)
  }
}
