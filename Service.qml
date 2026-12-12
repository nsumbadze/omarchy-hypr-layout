import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons as Commons
import "components"
import "lib/Layout.js" as Layout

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

  Displays {
    id: displays
    onRefreshed: {
      if (root.recovering) { root.recover(); return }
      if (!root.pending || !profiles.ready) return
      root.pending = false
      root.check()
    }
  }

  Pending {
    id: unconfirmed
    onReadyChanged: if (ready && displays.loaded && root.recovering) root.recover()
  }

  function recover() {
    if (!unconfirmed.ready || !displays.loaded) return
    root.recovering = false
    var back = unconfirmed.stored
    if (!back) { root.pending = false; if (profiles.ready) root.check(); return }
    unconfirmed.clear()
    root.pending = false
    displays.apply(back, false)
    displays.persist(back)
    Quickshell.execDetached(["omarchy-notification-send", "-g", "\u{F037A}", "hypr-layout", tr.t("notify.reverted")])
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
