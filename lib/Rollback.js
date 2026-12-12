.pragma library
.import "Layout.js" as Layout

// Bringing back a display change that was never kept, when the shell starts.
// Each step runs only after the one before it succeeded, and the marker is
// removed only once the old arrangement is back on screen and saved, so a
// failure or an interruption anywhere leaves it for the next start.
//
// step(state, result) -> { state, run }
//   state: "read" | "apply" | "persist" | "clear" | "done" | "failed"
//   run:   what to do next: "apply" (with drafts), "persist", "clear",
//          "discard", "notify-reverted", "notify-failed" or "none"
function step(state, result) {
  switch (state) {
  case "read": {
    var text = String(result.text || "").trim()
    if (!text) return { state: "done", run: "none" }
    var drafts = Layout.parsePending(text)
    if (!drafts) return { state: "failed", run: "discard" }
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
