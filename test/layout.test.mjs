// Runs lib/Layout.js (a QML .pragma library) under node: node --test test/
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"

const source = readFileSync(new URL("../lib/Layout.js", import.meta.url), "utf8").replace(/^\.pragma library\s*$/m, "")
const L = new Function(source + `
return { parseMonitors, logicalSize, arrange, preset, snap, nudge, problems, toLua, toConf, changes,
  changeCount, scalesFor, toProfile, applyProfile, autoProfileFor, parseLegacyProfile, parseProfiles,
  profileDrafts, editDisplay, upsertProfile, persistArgs, signature, vrrLua, matchingProfile, serializePending, parsePending, safeFor, isInternal, keepInternalOff, parseProfilesStrict, autoName }`)()

const hyprctl = JSON.stringify([
  { name: "eDP-1", description: "BOE 0x0BCA", width: 2880, height: 1800, refreshRate: 120.0, x: 0, y: 0, scale: 2,
    transform: 0, vrr: false, disabled: false, mirrorOf: "none", availableModes: ["2880x1800@120.00Hz", "2880x1800@60.00Hz"] },
  { name: "DP-1", description: "Acme MONITOR 27Q A0000001", width: 2560, height: 1440, refreshRate: 164.999, x: 1440, y: 0,
    scale: 1, transform: 0, vrr: true, disabled: false, mirrorOf: "none",
    availableModes: ["2560x1440@165.00Hz", "2560x1440@59.95Hz", "1920x1080@60.00Hz", "2560x1440@165.00Hz"] },
  { name: "HDMI-A-2", description: "Acme MONITOR 27Q A0000002", width: 2560, height: 1440, refreshRate: 59.951, x: 4000, y: 0,
    scale: 1, transform: 0, vrr: false, disabled: true, mirrorOf: "none", availableModes: ["2560x1440@59.95Hz"] }
])

test("reads hyprctl monitors, dedupes and sorts modes", () => {
  const m = L.parseMonitors(hyprctl)
  assert.equal(m.length, 3)
  assert.equal(m[0].internal, true)
  assert.equal(m[1].vrr, 1)
  assert.equal(m[2].enabled, false)
  assert.equal(m[1].modes[0].refresh, 165)
  assert.equal(new Set(m[1].modes.map(x => `${x.width}x${x.height}@${x.refresh}`)).size, m[1].modes.length)
})

test("drops monitors with names that could not be written safely", () => {
  const bad = JSON.stringify([{ name: "DP-1\"}) os.execute(\"x", width: 100, height: 100 }])
  assert.deepEqual(L.parseMonitors(bad), [])
  assert.deepEqual(L.parseMonitors("not json"), [])
})

test("logical size follows scale and a quarter turn", () => {
  assert.deepEqual(L.logicalSize({ width: 2880, height: 1800, scale: 2, transform: 0 }), { w: 1440, h: 900 })
  assert.deepEqual(L.logicalSize({ width: 2560, height: 1440, scale: 1, transform: 1 }), { w: 1440, h: 2560 })
})

test("extend lines monitors up side by side, in logical pixels", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "extend")
  const pos = Object.fromEntries(d.map(x => [x.name, [x.x, x.y, x.enabled]]))
  assert.deepEqual(pos["eDP-1"], [0, 0, true])
  assert.deepEqual(pos["DP-1"], [1440, 0, true])
  assert.deepEqual(pos["HDMI-A-2"], [4000, 0, true])
  assert.deepEqual(L.problems(d), [])
})

test("stack puts them one under the next", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "stack")
  assert.deepEqual(d.map(x => x.y), [0, 900, 2340])
})

test("laptop and external presets", () => {
  const m = L.parseMonitors(hyprctl)
  assert.deepEqual(L.preset(m, "laptop").map(x => x.enabled), [true, false, false])
  assert.deepEqual(L.preset(m, "external").map(x => x.enabled), [false, true, true])
})

test("mirror copies the internal monitor", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "mirror")
  assert.deepEqual(d.map(x => x.mirror), ["", "eDP-1", "eDP-1"])
  assert.match(L.toLua(d), /mirror = "eDP-1"/)
})

test("a dropped monitor snaps against the nearest edge, never on top", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "extend")
  // Drop DP-1 roughly under the laptop.
  const s = L.snap(d, "DP-1", 100, 950)
  const dp = s.find(x => x.name === "DP-1")
  const edp = s.find(x => x.name === "eDP-1")
  assert.equal(dp.y - edp.y, 900)
  assert.deepEqual(L.problems(s).filter(p => p === "problem.overlap"), [])
})

test("keyboard nudges move a monitor to the other side", () => {
  let d = L.arrange(L.parseMonitors(hyprctl).map(x => ({ ...x, enabled: x.name !== "HDMI-A-2" })), "right")
  d = L.nudge(d, "eDP-1", 1, 0)
  d = L.nudge(d, "eDP-1", 1, 0)
  const edp = d.find(x => x.name === "eDP-1")
  const dp = d.find(x => x.name === "DP-1")
  assert.ok(edp.x >= dp.x + 2560, `laptop should sit right of DP-1, got ${edp.x}`)
})

test("left moves a monitor beside its neighbour, not onto its top edge", () => {
  const two = L.parseMonitors(hyprctl).filter(x => x.name !== "eDP-1").map(x => ({ ...x, enabled: true }))
  let d = L.arrange(two, "right", ["HDMI-A-2", "DP-1"])
  d = L.nudge(d, "DP-1", -1, 0)
  const dp = d.find(x => x.name === "DP-1"), hdmi = d.find(x => x.name === "HDMI-A-2")
  assert.deepEqual([dp.x, dp.y, hdmi.x, hdmi.y], [0, 0, 2560, 0])
  d = L.nudge(d, "DP-1", 0, -1)
  const up = d.find(x => x.name === "DP-1"), h2 = d.find(x => x.name === "HDMI-A-2")
  assert.equal(h2.y - up.y, 1440)
})

test("problems: overlap, gap, nothing on, bad mirror", () => {
  const m = L.parseMonitors(hyprctl).map(x => ({ ...x, enabled: true }))
  m[1].x = 100
  assert.ok(L.problems(m).includes("problem.overlap"))
  const gap = L.arrange(m, "right")
  gap[2].x += 500
  assert.ok(L.problems(gap).includes("problem.gap"))
  assert.ok(L.problems(m.map(x => ({ ...x, enabled: false }))).includes("problem.noneOn"))
  const mir = L.arrange(m, "right")
  mir[1].mirror = "HDMI-A-2"; mir[2].enabled = false
  assert.ok(L.problems(mir).includes("problem.mirrorSource"))
})

test("lua output turns on before it turns off and refuses unsafe values", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "external")
  const lua = L.toLua(d).split("\n")
  assert.match(lua[0], /^hl\.monitor\(\{ output = "DP-1", mode = "2560x1440@165", position = "0x0", scale = 1, transform = 0, vrr = 1 \}\)$/)
  assert.equal(lua.at(-1), 'hl.monitor({ output = "eDP-1", disabled = true })')
  const evil = d.map(x => ({ ...x }))
  evil[1].name = 'DP-1" }) os.execute("rm'
  assert.throws(() => L.toLua(evil))
  evil[1].name = "DP-1"; evil[1].scale = "1; os.exit()"
  assert.throws(() => L.toLua(evil))
})

test("conf output matches hypr-layout's classic syntax", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "external")
  d[1].transform = 1
  assert.match(L.toConf(d), /monitor = DP-1, 2560x1440@165, 0x0, 1, transform, 1, vrr, 1/)
  assert.match(L.toConf(d), /monitor = eDP-1, disable/)
})

test("changes marks only what differs", () => {
  const cur = L.parseMonitors(hyprctl)
  const d = JSON.parse(JSON.stringify(cur))
  d[1].scale = 1.25; d[2].enabled = true
  assert.deepEqual(L.changes(d, cur), { "DP-1": { scale: true }, "HDMI-A-2": { enabled: true } })
  assert.equal(L.changeCount(cur, cur), 0)
})

test("scales offered divide the mode evenly", () => {
  const s = L.scalesFor({ width: 2560, height: 1440, scale: 1 })
  assert.ok(s.includes(1) && s.includes(1.25) && s.includes(1.6) && s.includes(2))
  assert.ok(!s.includes(1.75))
})

test("profiles follow the monitor, not the port", () => {
  const cur = L.parseMonitors(hyprctl)
  const p = L.toProfile("Desk", L.preset(cur, "external"), true)
  // The dock renamed the ports.
  const moved = cur.map(x => ({ ...x, name: x.name === "DP-1" ? "DP-5" : x.name === "HDMI-A-2" ? "DP-6" : x.name }))
  const applied = L.applyProfile(p, moved)
  assert.deepEqual(applied.map(x => [x.name, x.enabled, x.x]), [["eDP-1", false, 0], ["DP-5", true, 0], ["DP-6", true, 2560]])
  assert.equal(L.autoProfileFor([p], moved), p)
  assert.equal(L.autoProfileFor([p], moved.slice(1)), null)
})

test("mirror sources survive a port rename", () => {
  const cur = L.parseMonitors(hyprctl)
  const p = L.toProfile("Present", L.preset(cur, "mirror"), false)
  const moved = cur.map(x => ({ ...x, name: x.name === "eDP-1" ? "eDP-2" : x.name }))
  assert.deepEqual(L.applyProfile(p, moved).map(x => x.mirror), ["", "eDP-2", "eDP-2"])
})

test("old TUI profiles are read", () => {
  const cur = L.parseMonitors(hyprctl)
  const text = "# direction: left-right\nmonitor = DP-1, 2560x1440@165, 0x0, 1, transform, 1, vrr, 2\nmonitor = eDP-1, disable\n"
  const p = L.parseLegacyProfile("work", text, cur)
  assert.equal(p.monitors.length, 2)
  assert.equal(p.monitors[0].description, "Acme MONITOR 27Q A0000001")
  assert.equal(p.monitors[0].transform, 1)
  assert.equal(p.monitors[0].vrr, 2)
  assert.equal(p.monitors[1].enabled, false)
  assert.equal(L.parseLegacyProfile("x", "nothing here", cur), null)
})

test("profile store is bounded and upserts", () => {
  assert.deepEqual(L.parseProfiles("{"), [])
  const cur = L.parseMonitors(hyprctl)
  const a = L.toProfile("A", cur, true)
  const b = L.toProfile("B", cur, true)
  const list = L.upsertProfile(L.upsertProfile([], a), b)
  assert.deepEqual(list.map(p => p.name), ["B"])
})

test("mirror and only follow the chosen source", () => {
  const m = L.parseMonitors(hyprctl)
  assert.deepEqual(L.preset(m, "mirror", "DP-1").map(x => [x.name, x.mirror]), [["eDP-1", "DP-1"], ["DP-1", ""], ["HDMI-A-2", "DP-1"]])
  assert.deepEqual(L.preset(m, "only", "HDMI-A-2").map(x => x.enabled), [false, false, true])
})

test("vrr lua and matching profile", () => {
  assert.equal(L.vrrLua("DP-1", 2), 'hl.monitor({ output = "DP-1", vrr = 2 })')
  assert.throws(() => L.vrrLua('x" })', 1))
  const cur = L.parseMonitors(hyprctl)
  const p = L.toProfile("Now", cur, false)
  assert.equal(L.matchingProfile([L.toProfile("Other", L.preset(cur, "mirror"), false), p], cur).name, "Now")
})

test("persist args skip off and mirrored monitors", () => {
  const d = L.preset(L.parseMonitors(hyprctl), "mirror")
  assert.deepEqual(L.persistArgs(d), [["eDP-1", "2", "2880x1800@120", "0x0", "0"]])
})

test("pending snapshot round-trips and refuses anything unsafe", () => {
  const cur = L.parseMonitors(hyprctl)
  const back = L.parsePending(L.serializePending(cur))
  assert.deepEqual(back, JSON.parse(JSON.stringify(cur)).map(({ modes, ...d }) => d))
  assert.equal(L.parsePending(""), null)
  assert.equal(L.parsePending("not json"), null)
  assert.equal(L.parsePending(JSON.stringify({ version: 2, monitors: cur })), null)
  assert.equal(L.parsePending(JSON.stringify({ version: 1, monitors: [] })), null)
  const allOff = cur.map(d => ({ ...d, enabled: false }))
  assert.equal(L.parsePending(L.serializePending(allOff)), null)
  const evil = JSON.parse(JSON.stringify(cur))
  evil[0].name = 'DP-1" }) os.execute("rm'
  assert.equal(L.parsePending(L.serializePending(evil)), null)
})

test("snapshots apply only to the same connected monitors, with one left on", () => {
  const cur = L.parseMonitors(hyprctl)
  assert.equal(L.safeFor(cur, cur), true)
  assert.equal(L.safeFor([], cur), false)
  assert.equal(L.safeFor(cur.slice(1), cur), false)            // a monitor was plugged in or out since
  assert.equal(L.safeFor(cur.map(d => ({ ...d, enabled: false })), cur), false)
  assert.ok(!JSON.parse(L.serializePending(cur)).monitors.some(d => "modes" in d))
})

test("auto-switch leaves a laptop panel off when it is off now", () => {
  const cur = L.parseMonitors(hyprctl)
  const lap = cur.find(d => L.isInternal(d.name))
  if (!lap) return
  const now = cur.map(d => d.name === lap.name ? { ...d, enabled: false } : d)
  const target = cur.map(d => ({ ...d, enabled: true }))
  assert.equal(L.keepInternalOff(target, now).find(d => d.name === lap.name).enabled, false)
  assert.equal(L.isInternal("DP-1"), false)
})

test("a profiles file that doesn't parse is never treated as empty", () => {
  assert.deepEqual(L.parseProfilesStrict(""), [])
  assert.equal(L.parseProfilesStrict("{ broken"), null)
  assert.equal(L.parseProfilesStrict('{"other": 1}'), null)
  assert.deepEqual(L.parseProfilesStrict('{"profiles": []}'), [])
  const cur = L.parseMonitors(hyprctl)
  assert.match(L.autoName(cur), /^Auto /)
  assert.notEqual(L.autoName(cur), L.autoName(cur.slice(1)))
})

test("profile editing keeps disconnected outputs and leaves the original untouched", () => {
  const live = L.parseMonitors(hyprctl)
  const saved = L.toProfile("Desk", live, false)
  const drafts = L.profileDrafts(saved, [live[1]])
  const edited = L.editDisplay(drafts, 1, "mode", "1920x1080@60")
  assert.equal(edited[1].height, 1080)
  assert.equal(saved.monitors[1].height, 1440)
  assert.equal(live[1].height, 1440)
  assert.equal(drafts[1].height, 1440)
  assert.equal(edited[0].modes.length, 1)
  assert.equal(edited[2].enabled, false)
  const other = L.toProfile("Other", live, false)
  const renamed = L.toProfile("Home", edited, false)
  assert.deepEqual(L.upsertProfile([saved, other], renamed, "Desk"), [renamed, other])
})

test("profile edits repair spacing and catch invalid output choices", () => {
  const drafts = L.parseMonitors(hyprctl)
  const scaled = L.editDisplay(drafts, 0, "scale", "1")
  assert.equal(scaled[1].x, 2880)
  assert.deepEqual(L.problems(scaled), [])
  const mirror = L.editDisplay(scaled, 1, "output", "mirror:eDP-1")
  const restored = L.profileDrafts(L.toProfile("Mirror", mirror, false), [])
  assert.equal(restored[1].mirror, "eDP-1")
  const off = L.editDisplay(restored, 0, "output", "off")
  assert.ok(L.problems(off).includes("problem.noneOn"))
  assert.ok(L.problems(off).includes("problem.mirrorSource"))
})
