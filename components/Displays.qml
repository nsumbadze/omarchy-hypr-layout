import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../lib/Layout.js" as Layout

// The monitors Hyprland has, and the only place that changes them. Applying
// is one `hyprctl eval` of hl.monitor() calls built by Layout.toLua, run as
// argv with no shell. Values that could carry code never reach it: names,
// modes and positions are checked against strict patterns there.
Item {
  id: root

  // What runs now, as drafts (see lib/Layout.js).
  property var current: []
  property bool loaded: false
  // The arrangement before the last apply, kept until it is kept or reverted.
  property var previous: []
  property string lastError: ""

  signal refreshed()
  signal applied(bool ok)
  signal persisted(bool ok)

  readonly property string pluginDir: Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "")

  function refresh() {
    if (!reader.running) reader.running = true
  }

  // Turns `drafts` on. `remember` keeps the old arrangement for revert().
  function apply(drafts, remember) {
    var lua = ""
    try {
      lua = Layout.toLua(drafts)
    } catch (e) {
      root.lastError = String(e.message || e)
      root.applied(false)
      return
    }
    if (remember) root.previous = Layout.clone(root.current)
    root.lastError = ""
    writer.output = ""
    writer.command = ["hyprctl", "eval", lua]
    writer.running = true
  }

  function revert() {
    if (root.previous.length === 0) return
    var back = root.previous
    root.previous = []
    root.apply(back, false)
  }

  // Hands the kept arrangement to Omarchy's own per-monitor settings, so its
  // display panel and the next login agree with it.
  function persist(drafts) {
    root.previous = []
    var args = Layout.persistArgs(drafts)
    var argv = [root.pluginDir + "/scripts/persist.sh"]
    for (var i = 0; i < args.length; i++) argv = argv.concat(args[i])
    if (args.length) Quickshell.execDetached(argv)
  }

  // persist(), reporting whether every monitor was saved.
  function persistChecked(drafts) {
    var args = Layout.persistArgs(drafts)
    var argv = [root.pluginDir + "/scripts/persist.sh"]
    for (var i = 0; i < args.length; i++) argv = argv.concat(args[i])
    persistProc.command = argv
    persistProc.running = true
  }

  Process {
    id: persistProc
    onExited: function(code) { root.persisted(code === 0) }
  }

  Process {
    id: reader
    command: ["hyprctl", "monitors", "all", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        var list = Layout.parseMonitors(text)
        if (list.length) {
          root.current = list
          root.loaded = true
          root.refreshed()
        }
      }
    }
  }

  Process {
    id: writer
    property string output: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: writer.output = text }
    stderr: StdioCollector { waitForEnd: true; onStreamFinished: if (text.trim()) root.lastError = text.trim().slice(0, 300) }
    onExited: function(code) {
      // `hyprctl eval` prints "ok" on success and the Lua error otherwise.
      var ok = code === 0 && !/error/i.test(writer.output)
      if (!ok && !root.lastError) root.lastError = writer.output.trim().slice(0, 300)
      root.applied(ok)
      settle.restart()
    }
  }

  // Hyprland takes a moment to bring a monitor up; read again after it has.
  Timer {
    id: settle
    interval: 600
    onTriggered: root.refresh()
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "monitoraddedv2" || name === "monitorremovedv2" || name === "configreloaded") settle.restart()
    }
  }

  Component.onCompleted: refresh()
}
