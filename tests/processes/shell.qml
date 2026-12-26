import QtQuick
import Quickshell

// Goes through `steps`: each does something and then waits until its condition holds.
ShellRoot {
  id: root
  readonly property string mode: Quickshell.env("FAKE_WATCH")
  property int step: -1

  function ask(place) { usb.describe({ path: place, address: 5 }) }

  readonly property var steps: mode === "" ? [
    ["the tree arrives", function() {}, function() { return usb.snapshot !== null && usb.problem === "" }],
    ["an answer arrives", function() { root.ask("1-1") }, function() { return usb.detail !== null && usb.detailProblem === "" }],
    ["a query that hangs is stopped", function() { root.ask("1-2") }, function() { return usb.detail === null && usb.detailProblem === "noAnswer" }],
    ["endless output of a query is stopped", function() { root.ask("1-3") }, function() { return usb.detail === null && usb.detailProblem === "tooMuch" }],
    ["a query that fails says so", function() { root.ask("1-4") }, function() { return usb.detail === null && usb.detailProblem === "noAnswer" }],
    ["the next device is read after one that hangs", function() { root.ask("1-2"); root.ask("1-1") }, function() { return usb.detail !== null && usb.detailProblem === "" }],
    ["endless output of the activity is stopped", function() { usb.watched = true }, function() { return root.activityRan && !usb.activityRunning }]
  ] : [
    ["a watch that misbehaves is stopped: " + mode, function() {}, function() { return usb.problem === (root.mode === "hang" ? "noAnswer" : "tooMuch") }]
  ]
  property bool activityRan: false

  function next() {
    if (step >= 0) console.info("PASS " + steps[step][0])
    step++
    if (step === steps.length) { console.info("ALL PASSED"); Qt.quit(); return }
    steps[step][1]()
  }

  Usb {
    id: usb
    answerMs: 1000
    onActivityRunningChanged: if (activityRunning) root.activityRan = true
  }

  Timer { interval: 20; running: true; repeat: true; onTriggered: if (root.step < 0 || root.steps[root.step][2]()) root.next() }
  Timer {
    interval: 15000
    running: true
    onTriggered: { console.error("FAIL " + root.steps[root.step][0]); Qt.exit(1) }
  }
}
