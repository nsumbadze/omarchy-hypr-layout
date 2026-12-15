.pragma library

// Which workspaces each monitor holds, for the layout map. Omarchy gives every
// monitor its own block of ten (default/hypr/monitor-workspaces.lua): block 0
// is workspaces 1-10, block 1 is 11-20, and so on. The block belongs to the
// physical monitor and is kept in ~/.local/state/omarchy/monitors/workspaces,
// one "block<TAB>connector<TAB>identity" line per monitor ever seen, the
// connector empty while it is unplugged.

var SLOTS = 10
var NAME_RE = /^[A-Za-z0-9._-]+$/

// The state file -> { connector: block } for the monitors plugged in now.
function parseBlocks(text) {
  var out = {}
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length && i < 256; i++) {
    var fields = lines[i].split("\t")
    if (fields.length < 3 || !/^\d{1,4}$/.test(fields[0]) || !NAME_RE.test(fields[1])) continue
    out[fields[1]] = parseInt(fields[0], 10)
  }
  return out
}

function blockOf(id) {
  return Math.floor((id - 1) / SLOTS)
}

// blocks: from parseBlocks. workspaces: [{ id, monitor, active }], monitor the
// connector it is on, active when it is the one that monitor shows.
// -> { connector: { block, first, last, chips: [{ id, own, active }] } }
// block is -1 when neither the file nor the shown workspace says (then first
// and last are 0). The monitor's own workspaces come first, then those only
// visiting from an unplugged monitor's block, each in order; special
// workspaces (id below 1) are left out.
function byMonitor(blocks, workspaces) {
  var out = {}
  var list = Array.prototype.slice.call(workspaces || [])
  function entry(name) {
    if (!out[name]) out[name] = { block: -1, first: 0, last: 0, chips: [] }
    return out[name]
  }
  for (var name in (blocks || {})) entry(name).block = blocks[name]
  for (var i = 0; i < list.length; i++) {
    var w = list[i]
    var id = Number(w && w.id)
    var monitor = w ? String(w.monitor || "") : ""
    if (!(id >= 1) || Math.floor(id) !== id || !NAME_RE.test(monitor)) continue
    var e = entry(monitor)
    e.chips.push({ id: id, own: false, active: !!w.active })
  }
  for (var key in out) {
    var m = out[key]
    // Until Hyprland has written the file, the shown workspace is in the
    // monitor's own block, as Omarchy's bar takes it.
    if (m.block < 0) {
      for (var j = 0; j < m.chips.length; j++) if (m.chips[j].active) m.block = blockOf(m.chips[j].id)
    }
    if (m.block >= 0) { m.first = m.block * SLOTS + 1; m.last = m.first + SLOTS - 1 }
    for (var k = 0; k < m.chips.length; k++) m.chips[k].own = m.block >= 0 && blockOf(m.chips[k].id) === m.block
    m.chips.sort(function(a, b) { return a.own !== b.own ? (a.own ? -1 : 1) : a.id - b.id })
  }
  return out
}
