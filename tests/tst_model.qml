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

  function test_three_returns_in_a_minute_are_an_alarm() {
    var history = {}, added = [{ what: "added", device: device("1-1.1") }]
    compare(Model.judge(added, history, 0), { plugged: true, alarm: false })
    compare(Model.judge(added, history, 1000).alarm, false)
    compare(Model.judge(added, history, 2000).alarm, true)
    compare(Model.judge(added, history, 500000).alarm, false)
  }

  function test_marks_grow_old() {
    function self(t) { return t }
    var map = { "1-1.1": 1000, "1-1.2": 5000 }
    verify(Model.young(map, 6000, 6000, self) === map)
    compare(Model.young(map, 7000, 6000, self), { "1-1.2": 5000 })
    compare(Model.young(map, 20000, 6000, self), {})
  }

  function test_only_more_current_is_an_alarm() {
    function hub(n) { return device("1-1", { kind: "hub", ports: [{ number: 1, over_current_count: n, device: null }] }) }
    compare(Model.judge([{ what: "changed", device: hub(3), before: hub(2) }], {}, 0), { plugged: false, alarm: true })
    compare(Model.judge([{ what: "changed", device: hub(2), before: hub(2) }], {}, 0), { plugged: false, alarm: false })
  }

  function test_details_fold() {
    var endpoint = { name: "Endpoint", fields: [{ name: "bEndpointAddress", value: 129, text: "1 IN" }], warnings: ["too short"] }
    var detail = { descriptors: [{ name: "Configuration", fields: [], children: [endpoint] }], bos: [] }
    var closed = Model.detailRows(device("1-1.1"), detail, {}, t)
    compare(closed[closed.length - 1].label, "Configuration")
    var open = Model.detailRows(device("1-1.1"), detail, { "d/0": true, "d/0/0": true }, t)
    compare(open[open.length - 1].value, "1 IN  (129)")
    compare(open[open.length - 2].warning, "too short")
    compare(Model.allKeys(detail).slice(4), ["d/0", "d/0/0"])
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
