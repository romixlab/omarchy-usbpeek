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
  readonly property var places: Model.treeRows(usb.snapshot, usb.gone, usb.fresh, setting("showRootHubs", false))
  // What is typed while the popup is open narrows the tree.
  property string query: ""
  readonly property var tree: Model.filtered(places, query)
  readonly property string installCommand: "cargo install --locked --git https://github.com/romixlab/usbpeek --rev 8fdda48ca5fd2f4e46d3394e025ed4eb671c45ca usbpeek_cli"

  // The selected place, and which side the keys act on.
  property string selected: ""
  property bool inDetails: false
  property int detailIndex: 0
  property var openKeys: ({})
  property string copied: ""
  // 1 is the accent color, 0 the normal one
  property real glow: 0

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
  readonly property var details: Model.detailRows(device, usb.detail, openKeys, strings.t, usb.detailProblem)

  // The name goes in last: a device chooses it, and it may hold a placeholder.
  readonly property string troubleText: {
    var trouble = usb.trouble
    if (!trouble) return ""
    var time = Qt.locale(Commons.I18n.formatLocale).toString(new Date(trouble.at), "HH:mm")
    if (trouble.why === "overCurrent") return strings.t("troubleOverCurrent").arg(time).arg(trouble.name)
    return strings.tn("troubleRepeats", trouble.times).arg(Commons.I18n.formatNumber(trouble.times)).arg(time).arg(trouble.name)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // Descriptors are read only while somebody looks at them.
  function syncDevice() {
    if (opened && treeIndex < 0 && tree.length > 0) selected = Model.step(tree, "", 0)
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
    else if (tree.length) select(Model.step(tree, selected, dy))
  }

  // Keys that act; every other key is typed into the filter.
  function handleKey(event) {
    var key = Util.readingKey(event)
    if (key === Qt.Key_Escape) { if (query !== "") query = ""; else close() }
    else if (key === Qt.Key_Tab || key === Qt.Key_Backtab) switchPanel(key === Qt.Key_Backtab || event.modifiers & Qt.ShiftModifier ? -1 : 1)
    else if (key === Qt.Key_Down) move(0, 1)
    else if (key === Qt.Key_Up) move(0, -1)
    else if (key === Qt.Key_Right) move(1, 0)
    else if (key === Qt.Key_Left) move(-1, 0)
    else if (key === Qt.Key_Return || key === Qt.Key_Enter) { if (inDetails) activate(detailIndex); else move(1, 0) }
    else if (key === Qt.Key_E && event.modifiers & Qt.ControlModifier) toggleAll()
    else return
    event.accepted = true
  }

  onQueryChanged: {
    inDetails = false
    // later: the tree follows the query first
    Qt.callLater(function() { if (root.tree.length > 0) root.select(Model.step(root.tree, root.selected, 0)) })
  }

  // A heading was opened, down to row `last`.
  signal opening(int first, int last)

  function activate(index) {
    var row = details[index]
    if (!row) return
    if (row.type === "field") { copy(row.value); return }
    var next = Object.assign({}, openKeys)
    next[row.key] = !row.open
    openKeys = next
    if (!row.open) opening(index, Model.lastOf(details, index))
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
      inDetails = false
      usb.start()
      colors.reload()
    } else {
      query = ""
      // it was there to read while the popup was open
      usb.trouble = null
    }
    Qt.callLater(syncDevice)
  }
  // later, not now: it may select a device, which these two depend on
  onTreeChanged: {
    Model.sync(treeModel, tree, Model.samePlace)
    Qt.callLater(syncDevice)
  }
  onDeviceChanged: Qt.callLater(syncDevice)
  onDetailsChanged: {
    Model.sync(detailModel, details, Model.sameFact)
    if (detailIndex >= details.length) detailIndex = Math.max(0, details.length - 1)
  }

  ListModel { id: treeModel }
  ListModel { id: detailModel }

  Timer { id: copiedTimer; interval: 1500; onTriggered: root.copied = "" }

  // At once to the accent color, a moment there, then slowly back.
  SequentialAnimation {
    id: flash
    PropertyAction { target: root; property: "glow"; value: 1 }
    PauseAnimation { duration: 600 }
    NumberAnimation { target: root; property: "glow"; to: 0; duration: Style.duration(2400); easing.type: Easing.OutCubic }
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  ThemeColors { id: colors }

  Usb {
    id: usb
    watched: root.opened
    goneMs: Math.max(0, Number(root.setting("goneSeconds", 60)) || 0) * 1000
    onPlugged: flash.restart()
  }

  component Label: Text {
    id: label
    textFormat: Text.PlainText
    color: root.foreground
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideRight

    HoverHandler { id: hover }
    // The whole text of a label that is cut short
    Loader {
      active: hover.hovered && label.truncated
      sourceComponent: PanelToolTip {
        parent: label
        visible: true
        width: Math.min(implicitWidth, Style.space(560))
        text: label.text
        fontFamily: root.fontFamily
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰕓"
    labelText: root.setting("showCount", false) && !vertical ? Commons.I18n.formatNumber(root.deviceCount) : ""
    active: usb.trouble !== null
    foreground: Util.mix(root.barForeground, root.accent, root.glow)
    tooltipText: usb.problem !== "" ? strings.t(usb.problem) : root.troubleText !== "" ? root.troubleText : strings.tn("tooltip", root.deviceCount).arg(Commons.I18n.formatNumber(root.deviceCount))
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

    content: FocusScope {
      anchors.fill: parent

      Item { id: keys; Keys.onPressed: function(event) { root.handleKey(event) } }

      Column {
        anchors.centerIn: parent
        width: parent.width
        spacing: Style.space(10)
        visible: usb.problem !== "" || root.places.length === 0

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

      // Outside of what hides, so that Escape works while there is no tree.
      FilterInput {
        id: filter
        x: Style.space(8)
        y: reason.height
        width: treeView.width - Style.space(16)
        height: Style.space(24)
        verticalAlignment: TextInput.AlignVCenter
        opacity: body.visible ? 1 : 0
        keyHandler: keys
        maximumLength: 100
        color: root.accent
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        onTextChanged: if (text !== root.query) root.query = text
        Connections {
          target: root
          function onQueryChanged() { if (filter.text !== root.query) filter.text = root.query }
        }
        Label {
          anchors.verticalCenter: parent.verticalCenter
          visible: filter.text === "" && filter.preeditText === ""
          color: root.dim
          text: strings.t("filter")
        }
      }

      Item {
        id: body
        anchors.fill: parent
        visible: usb.problem === "" && root.places.length > 0

        Label {
          id: reason
          anchors { left: parent.left; right: parent.right; top: parent.top }
          height: text !== "" ? Style.space(24) : 0
          color: root.urgent
          text: root.troubleText
        }

        ListView {
          id: treeView
          anchors { left: parent.left; top: reason.bottom; topMargin: filter.height + Style.space(4); bottom: footer.top; bottomMargin: Style.space(8) }
          width: Math.round(parent.width * 0.44)
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: treeModel
          currentIndex: -1
          Connections {
            target: root
            function onTreeIndexChanged() {
              Qt.callLater(function() { if (root.treeIndex >= 0) treeView.positionViewAtIndex(root.treeIndex, ListView.Contain) })
            }
          }
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          Label {
            anchors.centerIn: parent
            visible: root.tree.length === 0
            color: root.dim
            text: strings.t("noMatch")
          }

          delegate: CursorSurface {
            id: line
            required property var model
            required property int index
            width: treeView.width
            height: texts.implicitHeight + Style.space(8)
            foreground: root.foreground
            current: index === root.treeIndex
            hasCursor: current && !root.inDetails
            opacity: model.gone || !model.match ? 0.45 : 1

            readonly property bool troubled: usb.trouble !== null && usb.trouble.path === model.path
            readonly property var heights: Model.heights(usb.lastMinute, model.path)

            // A new device fades from the accent color to the normal one.
            readonly property real freshAt: model.freshAt
            property real glow: 0
            NumberAnimation { id: fade; target: line; property: "glow"; to: 0 }
            function mark() {
              fade.stop()
              var left = freshAt > 0 ? Math.max(0, 1 - (Date.now() - freshAt) / usb.freshMs) : 0
              glow = left
              fade.duration = Style.duration(Math.round(left * usb.freshMs))
              // with animations off it keeps the color until the mark goes
              if (fade.duration > 0) fade.start()
            }
            onFreshAtChanged: mark()
            Component.onCompleted: mark()

            Column {
              id: texts
              anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
              anchors.leftMargin: Style.space(8) + line.model.depth * Style.space(14)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(1)

              Item {
                width: parent.width
                height: name.implicitHeight
                Label {
                  id: name
                  anchors { left: parent.left; right: bars.visible ? bars.left : speed.left; rightMargin: Style.space(8) }
                  font.pixelSize: Style.font.body
                  font.strikeout: line.model.gone
                  color: line.troubled ? root.urgent : Util.mix(root.foreground, root.accent, line.glow)
                  text: line.model.name
                }
                // The last minute, a bar for every four seconds
                Row {
                  id: bars
                  anchors { right: speed.left; rightMargin: Style.space(8); bottom: parent.bottom; bottomMargin: Style.space(2) }
                  height: Style.space(12)
                  spacing: 1
                  visible: !line.model.gone && line.heights.length > 0
                  Repeater {
                    model: bars.visible ? line.heights : []
                    Rectangle {
                      required property real modelData
                      anchors.bottom: parent.bottom
                      width: Style.space(3)
                      height: Math.max(1, modelData * bars.height)
                      color: modelData > 0 ? colors.load[Math.round(modelData * 8) - 1] : Qt.alpha(root.foreground, 0.25)
                    }
                  }
                }
                Label {
                  id: speed
                  anchors { right: parent.right; baseline: name.baseline }
                  color: colors.of(line.model.tone, root.dim)
                  text: line.model.speed
                }
              }
              Row {
                width: parent.width
                spacing: Style.space(8)
                Label {
                  width: Math.min(implicitWidth, parent.width - (files.visible ? files.width + parent.spacing : 0) - (slow.visible ? slow.width + parent.spacing : 0))
                  color: root.dim
                  font.pixelSize: Style.font.caption
                  text: {
                    var d = line.model, parts = [d.path, d.id]
                    if (d.gone) parts.push(strings.t("gone"))
                    else if (d.fresh) parts.push(strings.t("new"))
                    if (d.overCurrent) parts.push(strings.t("overCurrent"))
                    if (d.kind === "device" && !d.gone) parts.push(d.drivers || strings.t("noDriver"))
                    return parts.join("  ")
                  }
                }
                Label {
                  id: slow
                  visible: line.model.canDo !== ""
                  color: colors.yellow
                  font.pixelSize: Style.font.caption
                  text: strings.t("canDo").arg(line.model.canDo)
                }
                Label {
                  id: files
                  visible: line.model.nodes !== ""
                  width: Math.min(implicitWidth, parent.width / 2)
                  color: colors.cyan
                  font.pixelSize: Style.font.caption
                  text: line.model.nodes
                }
              }
            }
            MouseArea {
              anchors.fill: parent
              onClicked: { root.inDetails = false; root.select(line.model.path) }
            }
          }
        }

        Rectangle {
          id: divider
          anchors { left: treeView.right; leftMargin: Style.space(8); top: reason.bottom; bottom: treeView.bottom }
          width: Style.spacing.hairline
          color: Qt.alpha(root.foreground, 0.15)
        }

        ListView {
          id: detailView
          anchors { left: divider.right; leftMargin: Style.space(8); right: parent.right; top: reason.bottom; bottom: treeView.bottom }
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          model: detailModel
          currentIndex: -1
          readonly property real rowHeight: Style.space(20)

          NumberAnimation { id: scroll; target: detailView; property: "contentY"; duration: Style.duration(180); easing.type: Easing.OutCubic }
          onMovementStarted: scroll.stop()

          Connections {
            target: root
            function onSelectedChanged() { scroll.stop(); Qt.callLater(detailView.positionViewAtBeginning) }
            function onDetailIndexChanged() {
              scroll.stop()
              if (root.detailIndex < detailView.count) detailView.positionViewAtIndex(root.detailIndex, ListView.Contain)
            }
            function onOpening(first, last) {
              detailView.forceLayout()
              var from = detailView.contentY - detailView.originY
              var to = Model.reveal(from, detailView.height, first * detailView.rowHeight, (last + 1) * detailView.rowHeight)
              if (to === from) return
              scroll.stop()
              scroll.to = detailView.originY + to
              scroll.start()
            }
          }
          ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

          delegate: CursorSurface {
            id: fact
            required property var model
            required property int index
            readonly property bool head: model.type === "head"
            width: detailView.width
            height: detailView.rowHeight
            foreground: root.foreground
            hasCursor: root.inDetails && index === root.detailIndex

            Label {
              id: key
              x: Style.space(6) + fact.model.depth * Style.space(12)
              anchors.verticalCenter: parent.verticalCenter
              width: fact.head ? implicitWidth : Math.max(0, Style.space(190) - x)
              color: !fact.head ? root.dim : fact.model.depth === 0 ? root.accent : root.foreground
              font.bold: fact.head && fact.model.depth === 0
              text: (fact.head ? (fact.model.open ? "▾ " : "▸ ") : "") + fact.model.label
            }
            Label {
              anchors { left: key.right; leftMargin: Style.space(8); right: parent.right; rightMargin: Style.space(10); verticalCenter: parent.verticalCenter }
              color: fact.model.warning ? root.urgent : fact.head ? root.dim : colors.of(fact.model.tone, root.foreground)
              text: fact.model.warning || fact.model.value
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
