import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/Layout.js" as Layout

// The arrangement to go back to while a change waits for Keep, kept on disk.
// Omarchy's monitor commands save what they set right away, so without this a
// shell restart or logout during the countdown would keep an unconfirmed
// layout. The service reverts to it when the shell starts.
Item {
  id: root

  readonly property string dir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hypr-layout"
  // What the file held when it was read: monitors to go back to, or null.
  property var stored: null
  property bool ready: false

  // Written before the risky command runs (blockWrites), so it is on disk first.
  function save(drafts) { file.setText(Layout.serializePending(drafts)) }
  function clear() { file.setText("") }

  FileView {
    id: file
    path: root.dir + "/pending.json"
    printErrors: false
    atomicWrites: true
    blockWrites: true
    onLoaded: { root.stored = Layout.parsePending(text()); root.ready = true }
    onLoadFailed: { root.stored = null; root.ready = true }
  }

  Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", root.dir])
}
