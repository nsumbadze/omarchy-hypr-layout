// Workspaces on each display (lib/Workspaces.js): node --test test/
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { join } from "node:path"

const root = new URL("..", import.meta.url).pathname
const src = readFileSync(join(root, "lib/Workspaces.js"), "utf8").replace(/^\.pragma library\s*$/m, "")
const W = new Function(src + "return { parseBlocks, byMonitor, blockOf }")()

test("blocks: connector -> block from Omarchy's state file", () => {
  const text = "0\tDP-1\tAcme A 1\n1\tHDMI-A-2\tAcme A 2\n2\t\tAcme Gone\n"
  assert.deepEqual(W.parseBlocks(text), { "DP-1": 0, "HDMI-A-2": 1 })
  // Unplugged (no connector), malformed or odd lines are skipped.
  assert.deepEqual(W.parseBlocks("x\tDP-1\tA\n3\tDP 1\tA\n4\tDP-2\n-1\tDP-3\tA\n\n"), {})
  assert.deepEqual(W.parseBlocks(""), {})
  assert.deepEqual(W.parseBlocks(undefined), {})
  // Only the first 256 lines are read.
  assert.equal(Object.keys(W.parseBlocks(Array.from({ length: 300 }, (_, i) => `${i}\tDP-${i}\tA`).join("\n"))).length, 256)
})

test("blocks of ten: 1-10, 11-20, ...", () => {
  assert.deepEqual([1, 10, 11, 20, 21].map(W.blockOf), [0, 0, 1, 1, 2])
})

test("each display holds its own block, the shown one marked, visitors after", () => {
  const blocks = { "DP-1": 0, "HDMI-A-2": 1 }
  const held = W.byMonitor(blocks, [
    { id: 13, monitor: "HDMI-A-2", active: false },
    { id: 2, monitor: "DP-1", active: true },
    { id: 11, monitor: "HDMI-A-2", active: true },
    { id: 1, monitor: "DP-1", active: false },
    { id: 21, monitor: "DP-1", active: false },     // from an unplugged display's block
    { id: -98, monitor: "DP-1", active: false },    // special workspace
    { id: 4, monitor: "", active: false }           // no monitor
  ])
  assert.deepEqual(held["DP-1"], {
    block: 0, first: 1, last: 10,
    chips: [{ id: 1, own: true, active: false }, { id: 2, own: true, active: true }, { id: 21, own: false, active: false }]
  })
  assert.deepEqual(held["HDMI-A-2"], {
    block: 1, first: 11, last: 20,
    chips: [{ id: 11, own: true, active: true }, { id: 13, own: true, active: false }]
  })
})

test("before Omarchy writes the file, the shown workspace names the block", () => {
  const held = W.byMonitor({}, [{ id: 12, monitor: "DP-1", active: true }, { id: 3, monitor: "DP-1", active: false }])
  assert.equal(held["DP-1"].block, 1)
  assert.deepEqual(held["DP-1"].chips.map(c => [c.id, c.own]), [[12, true], [3, false]])
  // No file and nothing shown: no block, the workspaces still listed.
  const none = W.byMonitor({}, [{ id: 5, monitor: "DP-2", active: false }])
  assert.deepEqual(none["DP-2"], { block: -1, first: 0, last: 0, chips: [{ id: 5, own: false, active: false }] })
  // A display in the file with no workspaces yet.
  assert.deepEqual(W.byMonitor({ "DP-3": 2 }, [])["DP-3"], { block: 2, first: 21, last: 30, chips: [] })
})

test("odd workspace data is skipped", () => {
  const held = W.byMonitor({}, [null, { id: "x", monitor: "DP-1" }, { id: 1.5, monitor: "DP-1" }, { id: 2, monitor: "DP 1" }])
  assert.deepEqual(held, {})
  assert.deepEqual(W.byMonitor(undefined, undefined), {})
})
