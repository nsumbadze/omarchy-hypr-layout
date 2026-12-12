import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons as Commons
import "components"
import "lib/Layout.js" as Layout
import "lib/Rollback.js" as Rollback

// Brings back the automatic profile for whatever set of monitors is plugged
// in: dock at the desk and the laptop screen goes off and the two externals
// line up; undock and the laptop comes back on its own. It runs when the shell
// starts and whenever a monitor comes or goes, and does nothing when no
// profile is saved for exactly these monitors, or when they already match it.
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
    onApplied: function(ok) { if (root.recoveryState === "apply") root.advance({ ok: ok }) }
    onPersisted: function(ok) { if (root.recoveryState === "persist") root.advance({ ok: ok }) }
  }

  Pending {
    id: unconfirmed
    onReadDone: function(text, ok) { if (root.recoveryState === "read") root.advance({ text: ok ? text : "" }) }
    onCleared: function(ok) { if (root.recoveryState === "clear") root.advance({ ok: ok }) }
  }

  function advance(result) {
    var next = Rollback.step(root.recoveryState, result)
    root.recoveryState = next.state
    if (next.run === "apply") { root.recoveryTarget = next.drafts; displays.apply(next.drafts, false) }
    else if (next.run === "persist") displays.persistChecked(root.recoveryTarget)
    else if (next.run === "clear") unconfirmed.clear()
    else if (next.run === "discard") { unconfirmed.discard(); notify(tr.t("notify.markerUnreadable"), true) }
    else if (next.run === "notify-reverted") notify(tr.t("notify.reverted"), false)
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

  function check() {
    var profile = Layout.autoProfileFor(profiles.profiles, displays.current)
    if (!profile) return
    var target = Layout.applyProfile(profile, displays.current)
    if (Layout.changeCount(target, displays.current) === 0) return
    var issues = Layout.problems(target).filter(function(p) { return p !== "problem.gap" })
    if (issues.length) return
    displays.apply(target, false)
    Quickshell.execDetached(["omarchy-notification-send", "-g", "\u{F037A}", "hypr-layout", profile.name])
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "monitoraddedv2" || name === "monitorremovedv2") root.pending = true
    }
  }
}
