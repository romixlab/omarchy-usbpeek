import QtQuick
import Quickshell.Io
import "Model.js" as Model

// The two processes behind the panel: `usbpeek watch` for the tree, `usbpeek show` for the selected device. Both only
// read. The watch sleeps in the kernel until something is plugged in or unplugged.
Item {
  id: root

  property int goneMs: 60000

  property var snapshot: null
  property var gone: ({})
  property var fresh: ({})
  property var detail: null
  property string problem: ""
  property bool alarm: false

  signal plugged()

  property var history: ({})
  property var wanted: ({ path: "", address: 0 })

  function start() {
    if (!watch.running) watch.running = true
  }

  // Reads the descriptors of a device. The answer for a device that is no longer selected is dropped.
  function describe(device) {
    var path = device && !root.gone[device.path] && Model.isPath(device.path) ? device.path : ""
    if (path === wanted.path && (!device || device.address === wanted.address)) return
    detail = null
    wanted = { path: path, address: device ? device.address : 0 }
    show.due = path !== ""
    if (show.running) show.running = false
    else show.next()
  }

  function take(line) {
    var message
    try { message = JSON.parse(line) } catch (e) { return }
    var tree = message.type === "update" ? message.snapshot : message
    if (!tree || tree.schema !== Model.SCHEMA) { problem = "tooNew"; return }
    problem = ""
    if (message.type === "update") note(message.changes || [])
    snapshot = tree
  }

  function note(changes) {
    var now = Date.now(), nextGone = Object.assign({}, gone), nextFresh = Object.assign({}, fresh)
    for (var i = 0; i < changes.length; i++) {
      var device = changes[i].device
      if (changes[i].what === "removed") {
        nextGone[device.path] = Object.assign({ goneAt: now }, device)
        delete nextFresh[device.path]
      } else if (changes[i].what === "added") {
        delete nextGone[device.path]
        nextFresh[device.path] = now
      }
    }
    gone = nextGone
    fresh = nextFresh
    var verdict = Model.judge(changes, history, now)
    if (verdict.alarm) alarm = true
    if (verdict.plugged) plugged()
  }

  Process {
    id: watch
    property bool worked: false
    command: ["usbpeek", "watch", "--json"]
    running: true
    stdout: SplitParser {
      onRead: function(line) { watch.worked = true; root.take(line) }
    }
    onRunningChanged: {
      if (running) return
      if (worked) again.restart()
      else root.problem = "missing"
      worked = false
    }
  }

  // It worked and ended, as when a new version was installed.
  Timer { id: again; interval: 3000; onTriggered: root.start() }

  Process {
    id: show
    property bool due: false
    function next() {
      if (!due) return
      due = false
      running = true
    }
    onRunningChanged: if (!running) next()
    command: ["usbpeek", "show", root.wanted.path, "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        var answer
        try { answer = JSON.parse(text) } catch (e) { return }
        if (answer.device && answer.device.path === root.wanted.path && answer.device.address === root.wanted.address) root.detail = answer
      }
    }
  }

  // Runs only while something is greyed or marked as new.
  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.gone).length + Object.keys(root.fresh).length > 0
    onTriggered: {
      var now = Date.now(), old = root.goneMs
      function keep(map, time) {
        var out = {}, dropped = false
        for (var path in map) if (now - time(map[path]) < old) out[path] = map[path]; else dropped = true
        return dropped ? out : map
      }
      root.gone = keep(root.gone, function(d) { return d.goneAt })
      root.fresh = keep(root.fresh, function(t) { return t })
    }
  }
}
