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
  // How long usbpeek may take to answer: well under a second, but a hub that struggles with a bad device can hold it up.
  property int answerMs: 15000
  // A process that hangs may not listen to a polite request to end.
  readonly property int sigkill: 9

  property var snapshot: null
  property var gone: ({})
  property var fresh: ({})
  property var detail: null
  // Why there is no detail, as a key of the strings, or empty.
  property string detailProblem: ""
  property string problem: ""
  // Why the icon is urgent, as Model.judge says it, or null.
  property var trouble: null
  // Whether the panel is open.
  property bool watched: false
  property var lastMinute: Model.emptyHistory()
  readonly property bool activityRunning: top.running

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
    detailProblem = ""
    wanted = { path: path, address: device ? device.address : 0 }
    show.due = path !== ""
    if (show.running) show.running = false
    else show.next()
  }

  function take(line) {
    var message
    try { message = JSON.parse(line) } catch (e) { return }
    if (!message) return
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

  // Lines of output, each at most Model.OUTPUT_MAX long. SplitParser would hold a line without an end in memory for as
  // long as it grows, so it hands over every chunk as it comes, and the limit holds before anything is parsed.
  component LineReader: SplitParser {
    id: reader
    property string held: ""
    signal line(string text)
    signal tooLong()
    splitMarker: ""
    onRead: function(chunk) {
      var got = Model.splitLines(held, chunk, Model.OUTPUT_MAX)
      held = got.held
      for (var i = 0; i < got.lines.length; i++) line(got.lines[i])
      if (got.tooLong) tooLong()
    }
  }

  Process {
    id: watch
    property bool worked: false
    // why it was stopped from here
    property string stopped: ""
    function stop(why) {
      stopped = why
      signal(root.sigkill)
    }
    command: ["usbpeek", "watch", "--json"]
    running: true
    stdout: LineReader {
      id: watchLines
      onLine: function(text) {
        if (watch.stopped !== "") return
        watch.worked = true
        root.take(text)
      }
      onTooLong: watch.stop("tooMuch")
    }
    onRunningChanged: {
      if (running) return
      // Too much output waits until the panel is opened again; the rest is tried again soon.
      if (stopped !== "") root.problem = stopped
      if (stopped === "noAnswer" || (stopped === "" && worked)) again.restart()
      else if (stopped === "") root.problem = "missing"
      worked = false
      stopped = ""
      watchLines.held = ""
    }
  }

  // The tree comes at once. After that the watch may be silent for days.
  Timer { interval: root.answerMs; running: watch.running && !watch.worked; onTriggered: watch.stop("noAnswer") }

  // It worked and ended, as when a new version was installed, or it never answered.
  Timer { id: again; interval: 3000; onTriggered: root.start() }

  Process {
    id: show
    property bool due: false
    // the value of `wanted` that this run answers
    property var asked: null
    property bool answered: false
    property string stopped: ""
    function next() {
      if (!due) return
      due = false
      asked = root.wanted
      answered = false
      stopped = ""
      deadline.restart()
      running = true
    }
    function stop(why) {
      stopped = why
      signal(root.sigkill)
    }
    function finish() {
      if (asked !== root.wanted) return
      var answer = null
      if (stopped === "" && answered) try { answer = JSON.parse(output.text) } catch (e) { }
      if (answer && answer.device && answer.device.path === asked.path && answer.device.address === asked.address) root.detail = answer
      else root.detailProblem = stopped || "noAnswer"
    }
    onRunningChanged: {
      if (running) return
      deadline.stop()
      finish()
      next()
    }
    // Asking a device would wake it on every click.
    command: ["usbpeek", "show", root.wanted.path, "--json", "--no-requests"]
    stdout: StdioCollector {
      id: output
      // so that the size is known while it grows
      waitForEnd: false
      onDataChanged: {
        show.answered = true
        if (show.stopped === "" && data.byteLength > Model.OUTPUT_MAX) show.stop("tooMuch")
      }
    }
  }

  Timer { id: deadline; interval: root.answerMs; onTriggered: show.stop("noAnswer") }

  // Counting takes a reading each second, so it runs only while somebody looks.
  Process {
    id: top
    command: ["usbpeek", "top", "--json"]
    running: root.watched
    onRunningChanged: {
      topLines.held = ""
      if (running) root.lastMinute = Model.emptyHistory()
    }
    stdout: LineReader {
      id: topLines
      onLine: function(text) {
        var message
        try { message = JSON.parse(text) } catch (e) { return }
        if (message && message.type === "activity") root.lastMinute = Model.measured(root.lastMinute, message)
      }
      // The bars stop until the panel is opened again.
      onTooLong: top.signal(root.sigkill)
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
