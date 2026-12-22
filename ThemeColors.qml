import QtQuick
import Quickshell.Io
import qs.Commons as Commons
import "Model.js" as Model

// The named colors of the theme, which the shell does not hand out. A theme that lacks one gets a color it does have.
Item {
  id: root

  property var named: ({})
  readonly property color blue: named.blue || Commons.Color.accent
  readonly property color cyan: named.cyan || Commons.Color.accent
  readonly property color green: named.green || Commons.Color.foreground
  readonly property color yellow: named.yellow || Commons.Color.warning
  readonly property color magenta: named.magenta || Commons.Color.accent

  // From a few transfers to many thousands, for the heights 1/8 to 8/8.
  readonly property var load: [blue, blue, cyan, cyan, green, green, yellow, magenta]

  // The color for a tone of the model, or `normal`.
  function of(tone, normal) {
    return { low: blue, high: green, super: magenta, node: cyan }[tone] || normal
  }

  function reload() { file.reload() }

  Connections {
    target: Commons.Color
    function onAccentChanged() { root.reload() }
    function onBackgroundChanged() { root.reload() }
  }

  FileView {
    id: file
    path: Commons.Color.currentThemePath + "/colors.toml"
    printErrors: false
    onLoaded: root.named = Model.themeColors(text())
  }
}
