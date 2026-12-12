// The rollback marker (scripts/pending.sh, scripts/persist.sh) and the startup
// recovery steps (lib/Rollback.js): node --test test/
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync, mkdtempSync, writeFileSync, chmodSync, readdirSync, existsSync, mkdirSync, rmSync } from "node:fs"
import { spawnSync } from "node:child_process"
import { tmpdir } from "node:os"
import { join } from "node:path"

const root = new URL("..", import.meta.url).pathname
const layoutSrc = readFileSync(join(root, "lib/Layout.js"), "utf8").replace(/^\.pragma library\s*$/m, "")
const Layout = new Function(layoutSrc + "return { parseMonitors, serializePending, parsePending, toLua, safeFor, signature, placed }")()
const rollbackSrc = readFileSync(join(root, "lib/Rollback.js"), "utf8").replace(/^\.(pragma|import).*$/gm, "")
const Rollback = new Function("Layout", rollbackSrc + "return { step, canChange, saveOutcome, revertOutcome }")(Layout)

const monitors = Layout.parseMonitors(JSON.stringify([
  { name: "DP-1", description: "Acme MONITOR 27Q A0000001", width: 2560, height: 1440, refreshRate: 165, x: 0, y: 0,
    scale: 1, transform: 0, disabled: false, availableModes: ["2560x1440@165.00Hz"], vrr: false, mirrorOf: "none" }
]))
const marker = Layout.serializePending(monitors)

function pending(state, ...args) {
  return spawnSync("bash", [join(root, "scripts/pending.sh"), ...args], { env: { ...process.env, XDG_STATE_HOME: state }, encoding: "utf8" })
}
const fresh = () => mkdtempSync(join(tmpdir(), "hypr-layout-"))

test("first use: save creates the state folder and the marker reads back", () => {
  const state = join(fresh(), "not-yet")
  assert.equal(pending(state, "read").stdout, "")
  assert.equal(pending(state, "save", marker).status, 0)
  assert.equal(pending(state, "read").stdout, marker)
  assert.equal(pending(state, "clear").status, 0)
  assert.equal(pending(state, "read").stdout, "")
})

test("storage failure: save reports it and leaves nothing half-written", () => {
  const base = fresh()
  const blocked = join(base, "file")
  writeFileSync(blocked, "")                    // the state folder can't be created
  assert.notEqual(pending(blocked, "save", marker).status, 0)

  const state = fresh()
  assert.equal(pending(state, "save", marker).status, 0)
  const dir = join(state, "hypr-layout")
  chmodSync(dir, 0o500)                          // read-only: the new marker can't be written
  try {
    assert.notEqual(pending(state, "save", Layout.serializePending([])).status, 0)
    assert.equal(pending(state, "read").stdout, marker)   // the earlier marker is untouched
    assert.deepEqual(readdirSync(dir).filter(f => f.startsWith(".pending")), [])
  } finally { chmodSync(dir, 0o700) }
})

test("persist.sh reports a monitor that wasn't saved", () => {
  const bin = fresh()
  const fake = join(bin, "omarchy-hyprland-monitor-persist")
  const run = () => spawnSync("bash", [join(root, "scripts/persist.sh"), "DP-1", "1", "2560x1440@165", "0x0", "0"],
    { env: { ...process.env, PATH: bin + ":/usr/bin:/bin" } })
  writeFileSync(fake, "#!/bin/sh\nexit 0\n"); chmodSync(fake, 0o755)
  assert.equal(run().status, 0)
  writeFileSync(fake, "#!/bin/sh\nexit 1\n")
  assert.equal(run().status, 1)
})

test("recovery: nothing to do without a marker", () => {
  assert.deepEqual(Rollback.step("read", { text: "" }), { state: "done", run: "none" })
})

test("recovery: restore, then save, then remove the marker, in that order", () => {
  let s = Rollback.step("read", { text: marker, connected: monitors })
  assert.equal(s.run, "apply"); assert.deepEqual(s.drafts, JSON.parse(marker).monitors)
  s = Rollback.step(s.state, { ok: true }); assert.equal(s.run, "persist")
  s = Rollback.step(s.state, { ok: true }); assert.equal(s.run, "clear")
  s = Rollback.step(s.state, { ok: true }); assert.deepEqual(s, { state: "done", run: "notify-reverted" })
})

test("recovery: any failed step keeps the marker for the next start", () => {
  for (const failAt of ["apply", "persist", "clear"]) {
    let s = Rollback.step("read", { text: marker, connected: monitors })
    const runs = []
    while (s.state !== "done" && s.state !== "failed") {
      s = Rollback.step(s.state, { ok: s.state !== failAt })
      runs.push(s.run)
    }
    assert.equal(s.state, "failed")
    assert.equal(s.run, "notify-failed")
    if (failAt !== "clear") assert.ok(!runs.includes("clear"), `marker cleared after ${failAt} failed`)
  }
})

test("recovery: an interrupted restore runs again from the marker at next start", () => {
  const state = fresh()
  assert.equal(pending(state, "save", marker).status, 0)
  // First start: read and apply begin, then the shell is killed before persist.
  let s = Rollback.step("read", { text: pending(state, "read").stdout, connected: monitors })
  assert.equal(s.run, "apply")
  // Next start: the marker is still there and recovery begins again.
  s = Rollback.step("read", { text: pending(state, "read").stdout, connected: monitors })
  assert.equal(s.run, "apply")
})

test("recovery: an unreadable marker is set aside, never applied", () => {
  const state = fresh()
  mkdirSync(join(state, "hypr-layout"), { recursive: true })
  writeFileSync(join(state, "hypr-layout", "pending.json"), '{"version":1,"monitors":[{"name":"DP-1\\" }) os.execute(\\"rm","enabled":true}]}')
  const s = Rollback.step("read", { text: pending(state, "read").stdout, connected: monitors })
  assert.deepEqual(s, { state: "failed", run: "discard" })
  assert.equal(pending(state, "discard").status, 0)
  assert.ok(existsSync(join(state, "hypr-layout", "pending.json.bad")))
  assert.equal(pending(state, "read").stdout, "")
  rmSync(state, { recursive: true })
})

test("recovery: a snapshot saved for other monitors is set aside, never applied", () => {
  const other = monitors.map(d => ({ ...d, name: "HDMI-A-9", description: "Other" }))
  assert.deepEqual(Rollback.step("read", { text: marker, connected: other }), { state: "failed", run: "discard" })
  assert.deepEqual(Rollback.step("read", { text: marker, connected: [] }), { state: "failed", run: "discard" })
})

test("a failed revert followed by another change keeps the known-good marker", () => {
  const state = fresh()
  const good = monitors
  const unconfirmed = monitors.map(d => ({ ...d, refresh: 60 }))
  assert.equal(pending(state, "save", Layout.serializePending(good)).status, 0)   // before the change

  // The revert fails: the known-good layout stays the snapshot, and changes wait for Keep or Revert.
  const r = Rollback.revertOutcome(good, false)
  assert.deepEqual(r, { snapshot: good, stuck: true, clear: false })
  assert.equal(Rollback.canChange({ revertTarget: null, confirmWaiting: "", stuck: r.stuck }), false)
  assert.equal(Rollback.canChange({ revertTarget: null, confirmWaiting: "", stuck: false }), true)

  // Even if a change got through (a restart lost the panel's state), its save can't replace the marker.
  const save = pending(state, "save", Layout.serializePending(unconfirmed))
  assert.equal(save.status, 3)
  assert.equal(Rollback.saveOutcome(save.status), "adopt")
  assert.equal(pending(state, "read").stdout, Layout.serializePending(good))
  assert.deepEqual(readdirSync(join(state, "hypr-layout")).filter(f => f.startsWith(".pending")), [])

  // Restore at the next start still goes back to the known-good layout.
  assert.deepEqual(Rollback.step("read", { text: pending(state, "read").stdout, connected: monitors }).drafts, Layout.parsePending(Layout.serializePending(good)))

  // An explicit Keep removes it; the next change saves a fresh marker.
  assert.equal(pending(state, "clear").status, 0)
  assert.equal(pending(state, "save", Layout.serializePending(unconfirmed)).status, 0)
  assert.equal(Rollback.saveOutcome(0), "run")
  assert.equal(Rollback.saveOutcome(1), "abort")
})
