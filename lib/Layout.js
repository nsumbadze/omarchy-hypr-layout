.pragma library

// The layout logic, kept apart from the QML so it can be tested under node
// (test/layout.test.mjs). Ported from hypr-layout's internal/layout package
// (https://github.com/nsumbadze/hypr-layout), with scale now taken into
// account: Hyprland places monitors in logical pixels, after scale.
//
// A "draft" is one monitor as the panel wants it:
//   { name, description, internal, modes, enabled, width, height, refresh,
//     x, y, scale, transform, vrr, mirror }
// x and y are logical pixels. mirror is the name of the monitor it copies, or "".

var NAME_RE = /^[A-Za-z0-9._-]+$/
var MODE_RE = /^(\d+)x(\d+)@(\d+(?:\.\d+)?)$/
var SCALES = [1, 1.25, 1.333333, 1.5, 1.6, 1.666667, 1.75, 2, 2.4, 2.5, 3]
// How close, in logical pixels, a dragged monitor has to come to an edge to stick to it.
var SNAP = 120

function isInternal(name) {
  return /^(eDP|LVDS|DSI)-/.test(String(name || ""))
}

function round3(value) {
  return Math.round(Number(value) * 1000) / 1000
}

// "2560x1440@59.95Hz" -> { width, height, refresh }
function parseMode(text) {
  var m = String(text || "").replace(/Hz$/, "").match(MODE_RE)
  if (!m) return null
  return { width: Number(m[1]), height: Number(m[2]), refresh: round3(m[3]) }
}

function modeKey(mode) {
  return mode.width + "x" + mode.height + "@" + round3(mode.refresh)
}

// Every mode once, biggest and fastest first.
function sortModes(modes) {
  var seen = {}
  var out = []
  for (var i = 0; i < modes.length; i++) {
    var key = modeKey(modes[i])
    if (seen[key]) continue
    seen[key] = true
    out.push(modes[i])
  }
  out.sort(function(a, b) {
    return (b.width * b.height - a.width * a.height) || (b.refresh - a.refresh)
  })
  return out
}

// `hyprctl monitors all -j` -> drafts that describe what is running now.
function parseMonitors(json) {
  var list = []
  try { list = JSON.parse(json) } catch (e) { return [] }
  if (!Array.isArray(list)) return []

  var out = []
  for (var i = 0; i < list.length && out.length < 16; i++) {
    var m = list[i]
    if (!m || !NAME_RE.test(String(m.name || ""))) continue
    var modes = []
    var available = Array.isArray(m.availableModes) ? m.availableModes.slice(0, 200) : []
    for (var j = 0; j < available.length; j++) {
      var mode = parseMode(available[j])
      if (mode) modes.push(mode)
    }
    var current = { width: Number(m.width) || 0, height: Number(m.height) || 0, refresh: round3(m.refreshRate || 60) }
    // hyprctl reports the running rate a hair off the listed one (164.999 for
    // 165.00): use the listed mode so it shows as chosen.
    for (var c = 0; c < modes.length; c++) {
      if (modes[c].width === current.width && modes[c].height === current.height && Math.abs(modes[c].refresh - current.refresh) < 0.5) {
        current.refresh = modes[c].refresh
        break
      }
    }
    if (current.width > 0) modes.push(current)
    modes = sortModes(modes)
    var mirror = String(m.mirrorOf || "none")
    out.push({
      name: String(m.name),
      description: String(m.description || m.name).slice(0, 120),
      internal: isInternal(m.name),
      modes: modes,
      enabled: !m.disabled,
      width: current.width || (modes[0] ? modes[0].width : 1920),
      height: current.height || (modes[0] ? modes[0].height : 1080),
      refresh: current.width ? current.refresh : (modes[0] ? modes[0].refresh : 60),
      x: Number(m.x) || 0,
      y: Number(m.y) || 0,
      scale: Number(m.scale) > 0 ? round3(m.scale) : 1,
      transform: (Number(m.transform) || 0) & 7,
      vrr: m.vrr ? 1 : 0,
      mirror: mirror !== "none" && NAME_RE.test(mirror) ? mirror : ""
    })
  }
  // Numbered as they sit, left to right, with monitors that are off last.
  out.sort(function(a, b) { return (b.enabled - a.enabled) || (a.x - b.x) || (a.y - b.y) })
  return out
}

function clone(drafts) {
  return JSON.parse(JSON.stringify(drafts))
}

function find(drafts, name) {
  for (var i = 0; i < drafts.length; i++) if (drafts[i].name === name) return drafts[i]
  return null
}

// The space a monitor takes in the layout: logical pixels, turned on its side
// by a quarter turn.
function logicalSize(d) {
  var w = Math.round(d.width / d.scale)
  var h = Math.round(d.height / d.scale)
  return d.transform % 2 === 1 ? { w: h, h: w } : { w: w, h: h }
}

// Monitors that take up their own space: on, and not copying another.
function placed(drafts) {
  return drafts.filter(function(d) { return d.enabled && !d.mirror })
}

function rect(d) {
  var s = logicalSize(d)
  return { x: d.x, y: d.y, w: s.w, h: s.h }
}

function overlaps(a, b) {
  return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h
}

// Scales that divide the mode into whole logical pixels, which Hyprland
// otherwise rounds and warns about, plus the one in use.
function scalesFor(d) {
  var out = []
  for (var i = 0; i < SCALES.length; i++) {
    var s = SCALES[i]
    var w = d.width / s
    var h = d.height / s
    if (Math.abs(w - Math.round(w)) < 0.01 && Math.abs(h - Math.round(h)) < 0.01 && w >= 640) out.push(round3(s))
  }
  if (out.indexOf(round3(d.scale)) === -1) out.push(round3(d.scale))
  out.sort(function(a, b) { return a - b })
  return out
}

// Hyprland's own pick for a mode that the scale no longer divides evenly.
function fitScale(d) {
  var options = scalesFor(d)
  var best = options[0]
  for (var i = 0; i < options.length; i++) {
    if (Math.abs(options[i] - d.scale) < Math.abs(best - d.scale)) best = options[i]
  }
  return best
}

// Line monitors up one after another in `order` (names), each starting where
// the last one ended. direction: right, left, down, up.
function arrange(drafts, direction, order) {
  var out = clone(drafts)
  var names = order && order.length ? order : placed(out).map(function(d) { return d.name })
  var x = 0
  var y = 0
  for (var i = 0; i < names.length; i++) {
    var d = find(out, names[i])
    if (!d || !d.enabled || d.mirror) continue
    var s = logicalSize(d)
    if (direction === "left") { x -= i > 0 ? s.w : 0; d.x = x; d.y = 0 }
    else if (direction === "up") { y -= i > 0 ? s.h : 0; d.x = 0; d.y = y }
    else if (direction === "down") { d.x = 0; d.y = y; y += s.h }
    else { d.x = x; d.y = 0; x += s.w }
  }
  return normalize(out)
}

// Shift everything so the layout starts at 0x0, which keeps the positions
// written out positive and readable.
function normalize(drafts) {
  var list = placed(drafts)
  if (list.length === 0) return drafts
  var minX = Infinity
  var minY = Infinity
  for (var i = 0; i < list.length; i++) {
    minX = Math.min(minX, list[i].x)
    minY = Math.min(minY, list[i].y)
  }
  for (var j = 0; j < drafts.length; j++) {
    if (!drafts[j].enabled || drafts[j].mirror) { drafts[j].x = 0; drafts[j].y = 0; continue }
    drafts[j].x -= minX
    drafts[j].y -= minY
  }
  return drafts
}

// The order monitors sit in, left to right then top to bottom.
function spatialOrder(drafts) {
  return placed(drafts).slice().sort(function(a, b) { return (a.x - b.x) || (a.y - b.y) })
    .map(function(d) { return d.name })
}

// The presets, applied around `source` (a port name; the internal monitor
// or the first one when not given):
//   extend    every monitor on, side by side in the order they sit now
//   stack     every monitor on, one above the next
//   mirror    every monitor showing `source`
//   only      only `source` on
//   laptop    only the internal monitor (the TUI's preset)
//   external  every monitor but the internal one
function preset(drafts, kind, source) {
  var out = clone(drafts)
  var internal = out.filter(function(d) { return d.internal })
  var src = find(out, source) || (internal.length ? internal[0] : out[0])
  if (kind === "laptop") src = internal.length ? internal[0] : out[0]
  for (var i = 0; i < out.length; i++) {
    var d = out[i]
    d.mirror = ""
    if (kind === "laptop" || kind === "only") d.enabled = !!src && d.name === src.name
    else if (kind === "external") d.enabled = !d.internal || internal.length === out.length
    else d.enabled = true
    if (kind === "mirror" && src && d.name !== src.name) d.mirror = src.name
  }
  var order = spatialOrder(drafts).filter(function(n) { var d = find(out, n); return d && d.enabled && !d.mirror })
  for (var j = 0; j < out.length; j++) {
    if (out[j].enabled && !out[j].mirror && order.indexOf(out[j].name) === -1) order.push(out[j].name)
  }
  return arrange(out, kind === "stack" ? "down" : "right", order)
}

// One field of one monitor, as a single hl.monitor() call. VRR is the only
// one the panel sets this way; the rest go through Omarchy's own commands.
function vrrLua(name, vrr) {
  return "hl.monitor({ output = " + luaString(name) + ", vrr = " + luaNumber(Math.max(0, Math.min(2, vrr | 0))) + " })"
}

// The profile that matches what runs now, if any.
function matchingProfile(profiles, drafts) {
  for (var i = 0; i < profiles.length; i++) {
    var p = profiles[i]
    if (p && Array.isArray(p.monitors) && changeCount(applyProfile(p, drafts), drafts) === 0) return p
  }
  return null
}

// Every free spot against another monitor's side, slid along it towards
// (x, y) and with edges lined up when they are close.
function spots(drafts, name, x, y) {
  var me = find(drafts, name)
  var size = logicalSize(me)
  var others = placed(drafts).filter(function(d) { return d.name !== name }).map(rect)
  var out = []
  for (var i = 0; i < others.length; i++) {
    var o = others[i]
    var sides = [
      { x: o.x - size.w, y: clamp(y, o.y - size.h + 1, o.y + o.h - 1) },
      { x: o.x + o.w, y: clamp(y, o.y - size.h + 1, o.y + o.h - 1) },
      { x: clamp(x, o.x - size.w + 1, o.x + o.w - 1), y: o.y - size.h },
      { x: clamp(x, o.x - size.w + 1, o.x + o.w - 1), y: o.y + o.h }
    ]
    for (var k = 0; k < sides.length; k++) {
      var spot = sides[k]
      if (k < 2) spot.y = align(spot.y, size.h, o.y, o.h)
      else spot.x = align(spot.x, size.w, o.x, o.w)
      var candidate = { x: spot.x, y: spot.y, w: size.w, h: size.h }
      var clear = true
      for (var j = 0; j < others.length; j++) if (overlaps(candidate, others[j])) { clear = false; break }
      if (clear) out.push({ x: Math.round(spot.x), y: Math.round(spot.y) })
    }
  }
  return out
}

// Where a monitor dropped at (x, y) should go: the nearest free spot against
// another monitor, never on top of one.
function snap(drafts, name, x, y) {
  var out = clone(drafts)
  var me = find(out, name)
  if (!me) return out
  if (placed(out).filter(function(d) { return d.name !== name }).length === 0) { me.x = 0; me.y = 0; return out }
  var best = null
  var list = spots(out, name, x, y)
  for (var i = 0; i < list.length; i++) {
    var distance = Math.abs(list[i].x - x) + Math.abs(list[i].y - y)
    if (!best || distance < best.distance) best = { x: list[i].x, y: list[i].y, distance: distance }
  }
  if (best) { me.x = best.x; me.y = best.y }
  return normalize(out)
}

function clamp(value, low, high) {
  return Math.max(low, Math.min(high, value))
}

function align(start, length, otherStart, otherLength) {
  var targets = [otherStart, otherStart + otherLength - length, otherStart + (otherLength - length) / 2]
  for (var i = 0; i < targets.length; i++) {
    if (Math.abs(start - targets[i]) <= SNAP) return Math.round(targets[i])
  }
  return Math.round(start)
}

// One step of keyboard movement: the selected monitor goes to the nearest
// free spot that way, so pressing right twice walks it past a neighbour.
function nudge(drafts, name, dx, dy) {
  var me = find(drafts, name)
  if (!me || !me.enabled || me.mirror) return drafts
  var size = logicalSize(me)
  var list = spots(drafts, name, me.x, me.y)
  var best = null
  for (var i = 0; i < list.length; i++) {
    var mx = list[i].x - me.x
    var my = list[i].y - me.y
    var ahead = dx !== 0 ? mx * dx : my * dy
    var aside = Math.abs(dx !== 0 ? my : mx)
    // Mostly the way the arrow points, and far enough to be a real move.
    if (ahead < (dx !== 0 ? size.w : size.h) * 0.25 || aside > ahead) continue
    var cost = ahead + 3 * aside
    if (!best || cost < best.cost) best = { x: list[i].x, y: list[i].y, cost: cost }
  }
  if (!best) return drafts
  var out = clone(drafts)
  var moved = find(out, name)
  moved.x = best.x
  moved.y = best.y
  return normalize(out)
}

// What is wrong with a layout, as translation keys; empty when it can be applied.
function problems(drafts) {
  var out = []
  var list = placed(drafts)
  if (list.length === 0) out.push("problem.noneOn")
  for (var i = 0; i < list.length; i++) {
    for (var j = i + 1; j < list.length; j++) {
      if (overlaps(rect(list[i]), rect(list[j]))) { out.push("problem.overlap"); i = list.length; break }
    }
  }
  for (var k = 0; k < drafts.length; k++) {
    var m = drafts[k].mirror
    if (!m) continue
    var src = find(drafts, m)
    if (!src || !src.enabled || src.mirror) { out.push("problem.mirrorSource"); break }
  }
  if (list.length > 1 && !connected(list)) out.push("problem.gap")
  return out
}

// Whether every monitor touches the rest, so the pointer can reach them all.
function connected(list) {
  var rects = list.map(rect)
  var seen = [0]
  var queue = [0]
  while (queue.length) {
    var a = rects[queue.shift()]
    for (var i = 0; i < rects.length; i++) {
      if (seen.indexOf(i) !== -1) continue
      var b = rects[i]
      var touching = a.x <= b.x + b.w && b.x <= a.x + a.w && a.y <= b.y + b.h && b.y <= a.y + a.h
      if (touching) { seen.push(i); queue.push(i) }
    }
  }
  return seen.length === rects.length
}

function luaString(value) {
  var text = String(value)
  if (!NAME_RE.test(text) && !/^\d+x\d+@[\d.]+$/.test(text) && !/^-?\d+x-?\d+$/.test(text)) {
    throw new Error("unsafe value: " + text)
  }
  return "\"" + text + "\""
}

function luaNumber(value) {
  var n = Number(value)
  if (!isFinite(n)) throw new Error("not a number: " + value)
  return String(round3(n))
}

// One hl.monitor() call per monitor. Applied together in one `hyprctl eval`,
// so Hyprland never passes through a half-moved arrangement. Monitors coming
// on go first and monitors going off go last, so there is always a screen.
function toLua(drafts) {
  var on = []
  var off = []
  for (var i = 0; i < drafts.length; i++) {
    var d = drafts[i]
    if (!d.enabled) {
      off.push("hl.monitor({ output = " + luaString(d.name) + ", disabled = true })")
      continue
    }
    var parts = [
      "output = " + luaString(d.name),
      "mode = " + luaString(modeKey(d)),
      "position = " + luaString(Math.round(d.x) + "x" + Math.round(d.y)),
      "scale = " + luaNumber(d.scale),
      "transform = " + luaNumber(d.transform & 7),
      "vrr = " + luaNumber(Math.max(0, Math.min(2, d.vrr | 0)))
    ]
    if (d.mirror) parts.push("mirror = " + luaString(d.mirror))
    on.push("hl.monitor({ " + parts.join(", ") + " })")
  }
  return on.concat(off).join("\n")
}

// The same layout as lines of the classic monitors.conf, for people who keep
// their monitors in dotfiles: shown under "Show config".
function toConf(drafts) {
  return drafts.map(function(d) {
    if (!d.enabled) return "monitor = " + d.name + ", disable"
    var line = "monitor = " + d.name + ", " + modeKey(d) + ", " + Math.round(d.x) + "x" + Math.round(d.y) + ", " + round3(d.scale)
    if (d.transform) line += ", transform, " + d.transform
    if (d.vrr) line += ", vrr, " + d.vrr
    if (d.mirror) line += ", mirror, " + d.mirror
    return line
  }).join("\n")
}

// What changed for one monitor, by field, so the panel can mark it.
function changes(drafts, current) {
  var out = {}
  for (var i = 0; i < drafts.length; i++) {
    var d = drafts[i]
    var c = find(current, d.name)
    var fields = {}
    if (!c) { fields.all = true; out[d.name] = fields; continue }
    if (d.enabled !== c.enabled) fields.enabled = true
    if (d.enabled) {
      if (modeKey(d) !== modeKey(c)) fields.mode = true
      if (round3(d.scale) !== round3(c.scale)) fields.scale = true
      if (d.transform !== c.transform) fields.transform = true
      if (d.vrr !== c.vrr) fields.vrr = true
      if (d.mirror !== c.mirror) fields.mirror = true
      if (!d.mirror && (Math.round(d.x) !== Math.round(c.x) || Math.round(d.y) !== Math.round(c.y))) fields.position = true
    }
    if (Object.keys(fields).length) out[d.name] = fields
  }
  return out
}

function changeCount(drafts, current) {
  var all = changes(drafts, current)
  var n = 0
  for (var k in all) n += Object.keys(all[k]).length
  return n
}

// ------------------------------------------------------------------ profiles

// The set of physical monitors connected, which an automatic profile is
// tied to. By description (make, model, serial) so a dock renaming its
// ports doesn't lose it.
function signature(drafts) {
  return drafts.map(function(d) { return d.description || d.name }).sort().join(" + ")
}

// A profile keeps each monitor by description, with everything the panel sets.
function toProfile(name, drafts, auto) {
  return {
    name: String(name).slice(0, 48),
    auto: !!auto,
    signature: signature(drafts),
    saved: new Date().toISOString(),
    monitors: drafts.map(function(d) {
      var byName = d.mirror ? find(drafts, d.mirror) : null
      return {
        description: d.description, name: d.name, enabled: d.enabled,
        width: d.width, height: d.height, refresh: d.refresh,
        x: Math.round(d.x), y: Math.round(d.y), scale: round3(d.scale),
        transform: d.transform, vrr: d.vrr,
        mirror: byName ? byName.description : ""
      }
    })
  }
}

// Lays a profile over the monitors connected now, matching by description
// first and port name second. Monitors the profile doesn't know keep their
// current settings.
function applyProfile(profile, drafts) {
  var out = clone(drafts)
  var saved = profile && Array.isArray(profile.monitors) ? profile.monitors : []
  var taken = {}
  function match(d) {
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < saved.length; i++) {
        if (taken[i]) continue
        var hit = pass === 0 ? saved[i].description === d.description : saved[i].name === d.name
        if (hit) { taken[i] = true; return saved[i] }
      }
    }
    return null
  }
  var descToName = {}
  for (var i = 0; i < out.length; i++) {
    var d = out[i]
    var p = match(d)
    if (!p) continue
    descToName[p.description] = d.name
    var mode = { width: Number(p.width), height: Number(p.height), refresh: round3(p.refresh) }
    if (mode.width > 0 && mode.height > 0) { d.width = mode.width; d.height = mode.height; d.refresh = mode.refresh }
    d.enabled = p.enabled !== false
    d.x = Number(p.x) || 0
    d.y = Number(p.y) || 0
    d.scale = Number(p.scale) > 0 ? round3(p.scale) : d.scale
    d.transform = (Number(p.transform) || 0) & 7
    d.vrr = Math.max(0, Math.min(2, Number(p.vrr) || 0))
    d._mirrorDesc = p.mirror || ""
  }
  for (var j = 0; j < out.length; j++) {
    var m = out[j]._mirrorDesc
    out[j].mirror = m && descToName[m] && descToName[m] !== out[j].name ? descToName[m] : ""
    delete out[j]._mirrorDesc
  }
  return out
}

// The automatic profile for exactly these monitors, if there is one.
function autoProfileFor(profiles, drafts) {
  var sig = signature(drafts)
  for (var i = 0; i < profiles.length; i++) {
    if (profiles[i] && profiles[i].auto && profiles[i].signature === sig) return profiles[i]
  }
  return null
}

// Reads hypr-layout's TUI profiles (classic `monitor = ...` lines) so they
// come along: ~/.config/hypr-layout/profiles/*.conf.
function parseLegacyProfile(name, text, drafts) {
  var monitors = []
  var lines = String(text || "").split("\n")
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].replace(/#.*/, "").trim()
    var m = line.match(/^monitor\s*=\s*(.+)$/)
    if (!m) continue
    var f = m[1].split(",").map(function(s) { return s.trim() })
    var output = f[0]
    var known = find(drafts, output)
    if (!NAME_RE.test(output)) continue
    if (f[1] === "disable") { monitors.push({ name: output, description: known ? known.description : output, enabled: false }); continue }
    var mode = parseMode(f[1])
    var pos = String(f[2] || "0x0").match(/^(-?\d+)x(-?\d+)$/)
    var entry = {
      name: output, description: known ? known.description : output, enabled: true,
      width: mode ? mode.width : (known ? known.width : 0), height: mode ? mode.height : (known ? known.height : 0),
      refresh: mode ? mode.refresh : (known ? known.refresh : 60),
      x: pos ? Number(pos[1]) : 0, y: pos ? Number(pos[2]) : 0, scale: Number(f[3]) || 1, transform: 0, vrr: 0, mirror: ""
    }
    for (var k = 4; k + 1 < f.length; k += 2) {
      if (f[k] === "transform") entry.transform = (Number(f[k + 1]) || 0) & 7
      else if (f[k] === "vrr") entry.vrr = Math.max(0, Math.min(2, Number(f[k + 1]) || 0))
      else if (f[k] === "mirror") { var src = find(drafts, f[k + 1]); entry.mirror = src ? src.description : f[k + 1] }
    }
    monitors.push(entry)
  }
  if (monitors.length === 0) return null
  return { name: String(name).slice(0, 48), auto: false, signature: "", saved: "", monitors: monitors }
}

// Profiles from disk, bounded and checked, never trusted as they are.
function parseProfiles(text) {
  var data = null
  try { data = JSON.parse(text) } catch (e) { return [] }
  var list = data && Array.isArray(data.profiles) ? data.profiles : []
  var out = []
  for (var i = 0; i < list.length && out.length < 64; i++) {
    var p = list[i]
    if (!p || typeof p.name !== "string" || !Array.isArray(p.monitors)) continue
    out.push({
      name: p.name.slice(0, 48), auto: !!p.auto, signature: String(p.signature || "").slice(0, 600),
      saved: String(p.saved || "").slice(0, 32), monitors: p.monitors.slice(0, 16)
    })
  }
  return out
}

function serializeProfiles(profiles) {
  return JSON.stringify({ version: 1, profiles: profiles }, null, 2) + "\n"
}

// Adds or replaces by name. An automatic profile replaces any other
// automatic one for the same monitors, so there's only ever one to pick.
function upsertProfile(profiles, profile, previousName) {
  var out = profiles.filter(function(p) {
    return p.name !== previousName && p.name !== profile.name && !(profile.auto && p.auto && p.signature === profile.signature)
  })
  out.push(profile)
  out.sort(function(a, b) { return a.name.localeCompare(b.name) })
  return out
}

// Arguments for omarchy-hyprland-monitor-persist, one list per monitor that is
// on and not mirroring, so Omarchy's own display panel keeps them too.
function persistArgs(drafts) {
  return placed(drafts).map(function(d) {
    return [d.name, String(round3(d.scale)), modeKey(d), Math.round(d.x) + "x" + Math.round(d.y), String(d.transform & 7)]
  })
}

// The arrangement to go back to while a change waits for Keep, as saved to
// ~/.local/state/hypr-layout/pending.json, so a shell restart or a logout
// during the countdown still reverts the change when the shell starts again.
function serializePending(drafts) {
  // Without each monitor's list of modes: only the one in use is needed.
  return JSON.stringify({ version: 1, monitors: drafts.map(function(d) {
    var copy = {}
    for (var key in d) if (key !== "modes") copy[key] = d[key]
    return copy
  }) })
}

// pending.json -> monitors to go back to, or null when there is nothing safe
// to apply (empty, cleared, unreadable or tampered with).
function parsePending(text) {
  var data
  try { data = JSON.parse(text) } catch (e) { return null }
  if (!data || data.version !== 1 || !Array.isArray(data.monitors)) return null
  var list = data.monitors
  if (list.length === 0 || list.length > 16) return null
  for (var i = 0; i < list.length; i++) {
    var d = list[i]
    if (!d || typeof d.name !== "string" || typeof d.enabled !== "boolean") return null
  }
  if (placed(list).length === 0) return null
  try { toLua(list) } catch (e) { return null }
  return list
}

// A saved arrangement may be applied only to the same monitors that are
// connected now, and only if it leaves at least one of them on. A snapshot
// taken while docked must never be applied undocked: it could turn the only
// screen off.
function safeFor(target, connected) {
  if (!Array.isArray(target) || target.length === 0 || !Array.isArray(connected) || connected.length === 0) return false
  if (signature(target) !== signature(connected)) return false
  return placed(target).length > 0
}

// Laptop panels: Omarchy turns these off when the lid shuts.
function isInternal(name) {
  return /^(eDP|LVDS|DSI)-/.test(String(name))
}

// Auto-switch never turns on a laptop panel that is off now: the lid may be
// shut, and Omarchy's clamshell handling would turn it straight off again.
function keepInternalOff(target, current) {
  return target.map(function(d) {
    var now = find(current, d.name)
    if (!now || !(now.internal || isInternal(d.name)) || now.enabled || !d.enabled) return d
    var copy = clone([d])[0]
    copy.enabled = false
    return copy
  })
}

// profiles.json as saved, or null when it has text that isn't a profile list:
// then nothing may be written over it, or a hand edit with a typo would be
// replaced by a single profile.
function parseProfilesStrict(text) {
  if (!String(text || "").trim()) return []
  var data = null
  try { data = JSON.parse(text) } catch (e) { return null }
  if (!data || !Array.isArray(data.profiles)) return null
  return parseProfiles(text)
}

// The name for an automatic profile: the connected monitors, so a second
// dock with the same number of screens doesn't replace the first one's.
function autoName(drafts) {
  return ("Auto " + drafts.map(function(d) { return d.name }).sort().join(" + ")).slice(0, 48)
}

// Use the saved set of outputs even when editing away from the dock. Only
// borrow advertised modes from the matching physical display.
function profileDrafts(profile, live) {
  var saved = clone(profile.monitors)
  var drafts = applyProfile(profile, saved)
  drafts.forEach(function(d) {
    var match = live.find(function(m) { return m.description === d.description })
    d.internal = isInternal(d.name)
    d.modes = sortModes((match ? match.modes : []).concat([
      { width: d.width, height: d.height, refresh: d.refresh }
    ]))
  })
  return drafts
}

// Keep custom placement unless the edit causes a gap or overlap.
function editDisplay(drafts, index, field, value) {
  var out = clone(drafts)
  var d = out[index]
  if (field === "mode") {
    var mode = d.modes.find(function(m) { return modeKey(m) === value })
    if (!mode) return drafts
    d.width = mode.width
    d.height = mode.height
    d.refresh = mode.refresh
    var options = scalesFor({ width: d.width, height: d.height, scale: 1 })
    d.scale = options.reduce(function(a, b) {
      return Math.abs(b - d.scale) < Math.abs(a - d.scale) ? b : a
    })
  } else if (field === "output") {
    d.enabled = value !== "off"
    d.mirror = value.indexOf("mirror:") === 0 ? value.slice(7) : ""
  } else if (field === "scale" || field === "transform" || field === "vrr") {
    d[field] = Number(value)
  }
  var issues = problems(out)
  if (issues.indexOf("problem.overlap") < 0 && issues.indexOf("problem.gap") < 0) return out
  var order = spatialOrder(drafts)
  if (order.indexOf(d.name) < 0) order.push(d.name)
  var active = placed(drafts)
  var vertical = active.length > 1 && active.every(function(m) { return m.x === active[0].x })
  return arrange(out, vertical ? "down" : "right", order)
}
