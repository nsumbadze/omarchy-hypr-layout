import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/Layout.js" as Layout

// Saved layouts, in ~/.config/hypr-layout/profiles.json: the same folder the
// hypr-layout TUI kept its profiles in. The TUI's *.conf profiles are read
// alongside, once, and shown until saved over.
Item {
  id: root

  property var profiles: []
  property var legacy: []
  // Monitors as they are now, to resolve the TUI's port names to monitors.
  property var monitors: []
  property bool ready: false
  // Set when profiles.json holds text that isn't a profile list: nothing is
  // written over it until it is fixed by hand.
  property bool unreadable: false
  property bool dirMade: false

  readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/hypr-layout"
  readonly property string pluginDir: Qt.resolvedUrl("..").toString().replace(/^file:\/\//, "")

  // Everything there is to pick, saved ones first.
  readonly property var all: {
    var names = {}
    var out = []
    for (var i = 0; i < profiles.length; i++) { names[profiles[i].name] = true; out.push(profiles[i]) }
    for (var j = 0; j < legacy.length; j++) {
      var p = Layout.parseLegacyProfile(legacy[j].name, legacy[j].text, root.monitors)
      if (p && !names[p.name]) { p.legacy = true; out.push(p) }
    }
    return out
  }

  function byName(name) {
    for (var i = 0; i < root.all.length; i++) if (root.all[i].name === name) return root.all[i]
    return null
  }

  function save(profile) {
    root.profiles = Layout.upsertProfile(root.profiles, profile)
    write()
  }

  function remove(name) {
    root.profiles = root.profiles.filter(function(p) { return p.name !== name })
    write()
  }

  function setAuto(name, auto) {
    var p = byName(name)
    if (!p) return
    var copy = JSON.parse(JSON.stringify(p))
    copy.auto = auto
    delete copy.legacy
    root.save(copy)
  }

  function write() {
    if (!root.ready || root.unreadable) return
    if (!root.dirMade) { mkdir.running = true; return }
    file.setText(Layout.serializeProfiles(root.profiles))
  }

  // The folder is made the first time a profile is saved, not at start.
  Process {
    id: mkdir
    command: ["mkdir", "-p", root.dir]
    onExited: function(code) { if (code === 0) { root.dirMade = true; root.write() } }
  }

  FileView {
    id: file
    path: root.dir + "/profiles.json"
    printErrors: false
    watchChanges: true
    atomicWrites: true
    onFileChanged: reload()
    onLoaded: {
      var list = Layout.parseProfilesStrict(text())
      root.unreadable = list === null
      root.profiles = list || []
      root.dirMade = true
      root.ready = true
    }
    onLoadFailed: { root.profiles = []; root.unreadable = false; root.ready = true }
  }


  Process {
    id: legacyReader
    running: true
    command: [root.pluginDir + "/scripts/legacy-profiles.sh"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var list = JSON.parse(text)
          root.legacy = Array.isArray(list) ? list.slice(0, 64).filter(function(x) {
            return x && typeof x.name === "string" && typeof x.text === "string"
          }) : []
        } catch (e) {
          root.legacy = []
        }
      }
    }
  }
}
