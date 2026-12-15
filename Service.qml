import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons as Commons
import "components"
import "lib/Layout.js" as Layout
import "lib/Rollback.js" as Rollback
import "lib/Wake.js" as Wake

// Brings back the automatic profile for whatever set of monitors is plugged
// in: dock at the desk and the laptop screen goes off and the two externals
// line up; undock and the laptop comes back on its own. It runs when the shell
// starts, whenever a monitor comes or goes, after a wake from sleep and when
// the lid opens or closes. It does nothing when no profile is saved for
// exactly these monitors, or when they already match it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // Set when a monitor came or went, so the next read decides.
  property bool pending: true
  // A change that was never kept or reverted (the shell restarted or the
  // session ended during the countdown) goes back first, once, at start.
  property bool recovering: true

  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  // Where recovery stands (lib/Rollback.js) and the monitors it restores.
  property string recoveryState: ""
  property var recoveryTarget: null

  Displays {
    id: displays
    onRefreshed: {
      if (root.recovering) {
        if (root.recoveryState === "") { root.recoveryState = "read"; unconfirmed.read() }
        return
      }
      if (!root.pending || !profiles.ready) return
      root.pending = false
      root.check()
    }
    onApplied: function(ok) {
      if (root.recoveryState === "apply") { root.advance({ ok: ok }); return }
      if (root.autoApplying) {
        var name = root.autoApplying
        root.autoApplying = ""
        if (ok) root.notify(tr.t("notify.profileApplied").arg(name), false)
      }
    }
    onPersisted: function(ok) { if (root.recoveryState === "persist") root.advance({ ok: ok }) }
  }

  Pending {
    id: unconfirmed
    onReadDone: function(text, ok) {
      if (root.recoveryState === "read") { root.advance({ text: ok ? text : "", connected: displays.current }); return }
      // Auto-switch gate: a change waiting for Keep (or its marker) wins.
      if (root.gateOpen) { root.gateOpen = false; if (ok && !String(text).trim()) root.applyAuto() }
    }
    onCleared: function(ok) { if (root.recoveryState === "clear") root.advance({ ok: ok }) }
  }

  function advance(result) {
    var next = Rollback.step(root.recoveryState, result)
    root.recoveryState = next.state
    if (next.run === "apply") { root.recoveryTarget = next.drafts; displays.apply(next.drafts, false) }
    else if (next.run === "persist") displays.persistChecked(root.recoveryTarget)
    else if (next.run === "clear") unconfirmed.clear()
    else if (next.run === "discard") { unconfirmed.discard(); notify(tr.t("notify.markerUnreadable"), true) }
    else if (next.run === "notify-reverted") {
      // What was just restored stays: no auto profile on top of it this start.
      root.lastSignature = Layout.signature(displays.current)
      notify(tr.t("notify.reverted"), false)
    }
    else if (next.run === "notify-failed") notify(tr.t("notify.recoveryFailed"), true)
    if (next.state === "done" || next.state === "failed") finishRecovery()
  }

  function finishRecovery() {
    root.recovering = false
    root.recoveryTarget = null
    if (root.recoveryState === "done" && profiles.ready) { root.pending = false; root.check() }
    else root.pending = false
  }

  function notify(text, critical) {
    var argv = ["omarchy-notification-send"]
    if (critical) argv = argv.concat(["-u", "critical"])
    Quickshell.execDetached(argv.concat(["-g", "\u{F037A}", "hypr-layout", text]))
  }

  Profiles {
    id: profiles
    monitors: displays.current
    onReadyChanged: if (ready && root.pending && !root.recovering && displays.loaded) { root.pending = false; root.check() }
  }

  // The Auto-switch setting from this plugin's bar entry (on unless turned off).
  readonly property bool autoSwitch: {
    var layout = root.shell && root.shell.barConfig ? root.shell.barConfig.layout : null
    var id = root.manifest && root.manifest.id ? root.manifest.id : "io.github.nsumbadze.hypr-layout"
    if (layout) for (var section in layout) {
      var entries = layout[section] || []
      for (var i = 0; i < entries.length; i++) {
        if (entries[i] && entries[i].id === id && entries[i].autoSwitch !== undefined && entries[i].autoSwitch !== null)
          return String(entries[i].autoSwitch) !== "false"
      }
    }
    return true
  }

  // The connected monitors at the last check: Hyprland also reports a monitor
  // as removed when it is only turned off, which must not count.
  property string lastSignature: ""
  property bool gateOpen: false
  property string autoApplying: ""

  function check() {
    var sig = Layout.signature(displays.current)
    if (sig === root.lastSignature) return
    root.lastSignature = sig
    if (!root.autoSwitch || !Layout.autoProfileFor(profiles.profiles, displays.current)) return
    root.gateOpen = true
    unconfirmed.read()
  }

  function applyAuto() {
    var profile = Layout.autoProfileFor(profiles.profiles, displays.current)
    if (!profile || !root.autoSwitch) return
    var target = Layout.keepInternalOff(Layout.applyProfile(profile, displays.current), displays.current)
    if (Layout.changeCount(target, displays.current) === 0) return
    if (!Layout.safeFor(target, displays.current)) return
    var issues = Layout.problems(target).filter(function(p) { return p !== "problem.gap" })
    if (issues.length) return
    root.autoApplying = profile.name
    displays.apply(target, false)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "monitoraddedv2" || name === "monitorremovedv2") root.pending = true
    }
  }

  // Waking from sleep and the lid opening or closing can change which monitors
  // are there without Hyprland reporting a hotplug in time, so each runs the
  // same check, once the monitors have had a moment to come back. logind tells
  // the system bus about both; this listens the way Omarchy's own
  // omarchy-hyprland-monitor-watch does, with no polling and no root.
  function recheck() {
    root.pending = true
    wakeSettle.restart()
  }

  Timer {
    id: wakeSettle
    interval: 3000
    onTriggered: displays.refresh()
  }

  property int logindFailures: 0
  Process {
    id: logind
    running: true
    command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
    environment: ({ LC_ALL: "C" })
    stdout: SplitParser {
      onRead: function(data) {
        root.logindFailures = 0
        if (Wake.logindEvent(data)) root.recheck()
      }
    }
    // Started again if it stops; given up on if it keeps stopping at once.
    onExited: {
      var delay = Wake.retryDelay(root.logindFailures)
      root.logindFailures++
      if (delay >= 0) { logindRestart.interval = delay; logindRestart.restart() }
    }
  }

  Timer {
    id: logindRestart
    onTriggered: logind.running = true
  }
}
