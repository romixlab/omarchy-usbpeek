import QtQuick
import Quickshell.Io
import "Model.js" as Model

// The two processes behind the panel: `usbpeek watch` for the tree, `usbpeek show` for the selected device. Both only
// read. The watch sleeps in the kernel until something is plugged in or unplugged.
Item {
  id: root

  property int goneMs: 60000
  // how long a new device is marked
  readonly property int freshMs: 6000

  property var snapshot: null
  property var gone: ({})
  property var fresh: ({})
  property var detail: null
  property string problem: ""
  // Why the icon is urgent, as Model.judge says it, or null.
  property var trouble: null
  // Whether the panel is open.
  property bool watched: false
  property var lastMinute: Model.emptyHistory()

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
    if (verdict.trouble) trouble = verdict.trouble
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
    // Asking a device would wake it on every click.
    command: ["usbpeek", "show", root.wanted.path, "--json", "--no-requests"]
    stdout: StdioCollector {
      onStreamFinished: {
        var answer
        try { answer = JSON.parse(text) } catch (e) { return }
        if (answer.device && answer.device.path === root.wanted.path && answer.device.address === root.wanted.address) root.detail = answer
      }
    }
  }

  // Counting takes a reading each second, so it runs only while somebody looks.
  Process {
    id: top
    command: ["usbpeek", "top", "--json"]
    running: root.watched
    onRunningChanged: if (running) root.lastMinute = Model.emptyHistory()
    stdout: SplitParser {
      onRead: function(line) {
        var message
        try { message = JSON.parse(line) } catch (e) { return }
        if (message.type === "activity") root.lastMinute = Model.measured(root.lastMinute, message)
      }
    }
  }

  // Runs only while something is greyed or marked as new.
  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.gone).length + Object.keys(root.fresh).length > 0
    onTriggered: {
      var now = Date.now()
      root.gone = Model.young(root.gone, now, root.goneMs, function(d) { return d.goneAt })
      root.fresh = Model.young(root.fresh, now, root.freshMs, function(t) { return t })
    }
  }
}
