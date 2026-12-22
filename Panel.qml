import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.romixlab.usbpeek"
  ipcTarget: "io.github.romixlab.usbpeek"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  readonly property int deviceCount: Model.count(usb.snapshot)
  readonly property var tree: Model.treeRows(usb.snapshot, usb.gone, usb.fresh, setting("showRootHubs", false))
  readonly property string installCommand: "cargo install --locked --git https://github.com/romixlab/usbpeek usbpeek_cli"

  // The selected place, and which side the keys act on.
  property string selected: ""
  property bool inDetails: false
  property int detailIndex: 0
  property var openKeys: ({})
  property string copied: ""
  property bool flashing: false

  readonly property int treeIndex: {
    for (var i = 0; i < tree.length; i++) if (tree[i].path === selected) return i
    return -1
  }
  readonly property var device: {
    if (selected === "") return null
    var all = Model.devices(usb.snapshot)
    for (var i = 0; i < all.length; i++) if (all[i].path === selected) return all[i]
    return usb.gone[selected] || null
  }
  readonly property var details: Model.detailRows(device, usb.detail, openKeys, strings.t)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Descriptors are read only while somebody looks at them.
  function syncDevice() {
    if (opened && treeIndex < 0 && tree.length > 0) selected = tree[0].path
    usb.describe(opened ? device : null)
  }

  function select(path) {
    if (path === selected) return
    selected = path
    detailIndex = 0
    openKeys = {}
  }

  function move(dx, dy) {
    if (dx !== 0) { inDetails = dx > 0 && details.length > 0; return }
    if (inDetails) detailIndex = Math.max(0, Math.min(details.length - 1, detailIndex + dy))
    else if (tree.length) select(tree[Math.max(0, Math.min(tree.length - 1, treeIndex + dy))].path)
  }

  function activate(index) {
    var row = details[index]
    if (!row) return
    if (row.type === "field") { copy(row.value); return }
    var next = Object.assign({}, openKeys)
    next[row.key] = !row.open
    openKeys = next
  }

  function toggleAll() {
    var keys = Model.allKeys(usb.detail), next = {}
    var opening = keys.some(function(k) { return !root.openKeys[k] })
    for (var i = 0; i < keys.length; i++) next[keys[i]] = opening || keys[i].indexOf("/") < 0
    openKeys = next
    detailIndex = 0
  }

  // As an argument of its own, never through a shell: a device chooses its own strings.
  function copy(text) {
    Quickshell.execDetached(["wl-copy", "--", text])
    copied = text
    copiedTimer.restart()
  }

  onOpenedChanged: {
    if (opened) {
      usb.alarm = false
      inDetails = false
      usb.start()
    }
    syncDevice()
  }
  onTreeChanged: syncDevice()
  onDeviceChanged: syncDevice()
  onDetailsChanged: if (detailIndex >= details.length) detailIndex = Math.max(0, details.length - 1)

  Timer { id: copiedTimer; interval: 1500; onTriggered: root.copied = "" }
  Timer { id: flash; interval: 1500; onTriggered: root.flashing = false }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Usb {
    id: usb
    goneMs: Math.max(0, Number(root.setting("goneSeconds", 60)) || 0) * 1000
    onPlugged: { root.flashing = true; flash.restart() }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰕓"
    labelText: root.setting("showCount", false) && !vertical ? Commons.I18n.formatNumber(root.deviceCount) : ""
    active: usb.alarm
    foreground: root.flashing ? root.accent : root.barForeground
    tooltipText: usb.problem === "missing" ? strings.t("missing") : strings.tn("tooltip", root.deviceCount).arg(Commons.I18n.formatNumber(root.deviceCount))
    onPressed: root.toggle()
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(860))
    contentHeight: panel.fittedContentHeight(Style.space(460))

    content: PanelKeyCatcher {
      id: keys
      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.move(dx, dy) }
      onActivateRequested: root.inDetails ? root.activate(root.detailIndex) : root.move(1, 0)
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) { if (t === "e" || t === "E") root.toggleAll() }

      Column {
        anchors.centerIn: parent
        width: parent.width
        spacing: Style.space(10)
        visible: usb.problem !== "" || root.tree.length === 0

        Label {
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          font.pixelSize: Style.font.subtitle
          text: usb.problem !== "" ? strings.t(usb.problem) : usb.snapshot ? strings.t("empty") : strings.t("loading")
        }
        Label {
          visible: usb.problem === "missing"
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          color: root.dim
          text: strings.t("missingHint")
        }
        Label {
          visible: usb.problem === "missing"
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          text: root.copied !== "" ? strings.t("copied") : root.installCommand
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.copy(root.installCommand) }
        }
      }

      Item {
        anchors.fill: parent
        visible: usb.problem === "" && root.tree.length > 0

        ListView {
          id: treeView
          anchors { left: parent.left; top: parent.top; bottom: footer.top; bottomMargin: Style.space(8) }
          width: Math.round(parent.width * 0.44)
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: root.tree
          currentIndex: root.treeIndex
          highlightFollowsCurrentItem: false
          onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          delegate: CursorSurface {
            id: line
            required property var modelData
            required property int index
            width: treeView.width
            height: texts.implicitHeight + Style.space(8)
            foreground: root.foreground
            current: index === root.treeIndex
            hasCursor: current && !root.inDetails
            opacity: modelData.gone ? 0.45 : 1

            Column {
              id: texts
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
              anchors.leftMargin: Style.space(8) + line.modelData.depth * Style.space(14)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(1)

              Item {
                width: parent.width
                height: name.implicitHeight
                Label {
                  id: name
                  anchors { left: parent.left; right: speed.left; rightMargin: Style.space(8) }
                  font.pixelSize: Style.font.body
                  font.strikeout: line.modelData.gone
                  color: line.modelData.fresh ? root.accent : root.foreground
                  text: line.modelData.name
                }
                Label {
                  id: speed
                  anchors { right: parent.right; baseline: name.baseline }
                  color: line.modelData.canDo ? root.urgent : root.dim
                  text: line.modelData.speed
                }
              }
              Label {
                width: parent.width
                color: root.dim
                font.pixelSize: Style.font.caption
                text: {
                  var d = line.modelData, parts = [d.path, d.id]
                  if (d.gone) parts.push(strings.t("gone"))
                  else if (d.fresh) parts.push(strings.t("new"))
                  if (d.canDo) parts.push(strings.t("canDo").arg(d.canDo))
                  if (d.overCurrent) parts.push(strings.t("overCurrent"))
                  if (d.kind === "device" && !d.gone) parts.push(d.drivers || strings.t("noDriver"))
                  if (d.nodes) parts.push(d.nodes)
                  return parts.join("  ")
                }
              }
            }
            MouseArea {
              anchors.fill: parent
              onClicked: { root.inDetails = false; root.select(line.modelData.path) }
            }
          }
        }

        Rectangle {
          id: divider
          anchors { left: treeView.right; leftMargin: Style.space(8); top: parent.top; bottom: treeView.bottom }
          width: Style.spacing.hairline
          color: Qt.alpha(root.foreground, 0.15)
        }

        ListView {
          id: detailView
          anchors { left: divider.right; leftMargin: Style.space(8); right: parent.right; top: parent.top; bottom: treeView.bottom }
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: root.details
          currentIndex: root.detailIndex
          highlightFollowsCurrentItem: false
          onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
          // the rows are made anew when one opens: stay where the person was
          property real kept: 0
          onContentYChanged: if (moving || !resetting) kept = contentY
          property bool resetting: false
          onModelChanged: {
            resetting = true
            Qt.callLater(function() {
              detailView.contentY = Math.max(0, Math.min(detailView.kept, detailView.contentHeight - detailView.height))
              detailView.resetting = false
              detailView.positionViewAtIndex(root.detailIndex, ListView.Contain)
            })
          }
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          delegate: CursorSurface {
            id: fact
            required property var modelData
            required property int index
            readonly property bool head: modelData.type === "head"
            width: detailView.width
            height: Style.space(20)
            foreground: root.foreground
            hasCursor: root.inDetails && index === root.detailIndex

            Label {
              id: key
              x: Style.space(6) + fact.modelData.depth * Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              width: fact.head ? implicitWidth : Math.max(0, Style.space(190) - x)
              color: fact.head ? root.foreground : root.dim
              font.bold: fact.head && fact.modelData.depth === 0
              text: (fact.head ? (fact.modelData.open ? "▾ " : "▸ ") : "") + fact.modelData.label
            }
            Label {
              anchors { left: key.right; leftMargin: Style.space(8); right: parent.right; rightMargin: Style.space(10); verticalCenter: parent.verticalCenter }
              color: fact.modelData.warning ? root.urgent : fact.head ? root.dim : root.foreground
              text: fact.modelData.warning || fact.modelData.value
            }
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: { root.inDetails = true; root.detailIndex = fact.index; root.activate(fact.index) }
            }
          }
        }

        Label {
          id: footer
          anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
          color: root.dim
          font.pixelSize: Style.font.caption
          text: root.copied !== "" ? strings.t("copied") + "  " + root.copied : strings.t("hints")
        }
      }
    }
  }
}
