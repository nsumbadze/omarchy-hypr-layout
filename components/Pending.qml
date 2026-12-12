import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/Layout.js" as Layout

// The rollback marker on disk (scripts/pending.sh). Every operation reports
// whether it worked, so callers can wait for success before going on.
Item {
  id: root

  readonly property string pluginDir: Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "")
  readonly property string script: pluginDir + "/scripts/pending.sh"

  // code: 0 saved, 3 a marker is already there (left as it is), else failed.
  signal saved(int code)
  signal cleared(bool ok)
  signal readDone(string text, bool ok)
  signal discarded(bool ok)

  function save(drafts) { saveProc.command = [root.script, "save", Layout.serializePending(drafts)]; saveProc.running = true }
  function clear() { clearProc.running = true }
  function read() { readProc.running = true }
  function discard() { discardProc.running = true }

  Process { id: saveProc; onExited: function(code) { root.saved(code) } }
  Process { id: clearProc; command: [root.script, "clear"]; onExited: function(code) { root.cleared(code === 0) } }
  Process { id: discardProc; command: [root.script, "discard"]; onExited: function(code) { root.discarded(code === 0) } }
  Process {
    id: readProc
    command: [root.script, "read"]
    property string output: ""
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: readProc.output = text }
    onExited: function(code) { root.readDone(readProc.output, code === 0) }
  }
}
