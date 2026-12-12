.pragma library
.import "Layout.js" as Layout

// The panel's side. A change may start only when nothing is waiting to be
// answered: not a countdown's Keep/Revert, not a revert under way, and not a
// revert that failed (its known-good layout must stay the one on disk).
function canChange(s) {
  return !s.revertTarget && !s.confirmWaiting && !s.stuck
}

// After pending.sh save: run the change, or take over a marker that is already
// there (a failed revert or restore) instead of replacing it, or give up.
function saveOutcome(code) {
  return code === 0 ? "run" : code === 3 ? "adopt" : "abort"
}

// After a revert: done, or the known-good layout stays the snapshot and Keep
// and Revert are asked again.
function revertOutcome(target, ok) {
  return ok ? { snapshot: null, stuck: false, clear: true } : { snapshot: target, stuck: true, clear: false }
}


// Bringing back a display change that was never kept, when the shell starts.
// Each step runs only after the one before it succeeded, and the marker is
// removed only once the old arrangement is back on screen and saved, so a
// failure or an interruption anywhere leaves it for the next start.
//
// step(state, result) -> { state, run }
//   state: "read" | "apply" | "persist" | "clear" | "done" | "failed"
//   run:   what to do next: "apply" (with drafts), "persist", "clear",
//          "discard", "notify-reverted", "notify-failed" or "none"
//   result: { text, connected } for "read" (connected = monitors now),
//           { ok } for the others
function step(state, result) {
  switch (state) {
  case "read": {
    var text = String(result.text || "").trim()
    if (!text) return { state: "done", run: "none" }
    var drafts = Layout.parsePending(text)
    // Unreadable, or saved for other monitors than are connected now (it
    // could turn the only screen off): set aside, never applied.
    if (!drafts || !Layout.safeFor(drafts, result.connected || [])) return { state: "failed", run: "discard" }
    return { state: "apply", run: "apply", drafts: drafts }
  }
  case "apply":
    return result.ok ? { state: "persist", run: "persist" } : { state: "failed", run: "notify-failed" }
  case "persist":
    return result.ok ? { state: "clear", run: "clear" } : { state: "failed", run: "notify-failed" }
  case "clear":
    return result.ok ? { state: "done", run: "notify-reverted" } : { state: "failed", run: "notify-failed" }
  default:
    return { state: state, run: "none" }
  }
}
