// Every string the plugin shows has an English text: node --test test/
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync, readdirSync } from "node:fs"
import { join } from "node:path"

const root = new URL("..", import.meta.url).pathname
const en = JSON.parse(readFileSync(join(root, "i18n/en.json"), "utf8"))
const qml = ["Panel.qml", "Service.qml", ...readdirSync(join(root, "components")).map(f => "components/" + f)]
  .filter(f => f.endsWith(".qml"))
  .map(f => readFileSync(join(root, f), "utf8"))
  .join("\n")

test("i18n: every tr.t key in the QML is in en.json", () => {
  const keys = [...qml.matchAll(/\btr\.t\("([^"]+)"\)/g)].map(m => m[1])
  assert.ok(keys.length > 10)
  for (const key of keys) assert.equal(typeof en[key], "string", key)
})

test("i18n: keys built at run time are in en.json", () => {
  const built = [
    ...["extend", "stack", "mirror", "only"].flatMap(k => ["preset." + k, "preset." + k + "Hint"]),
    ...["revert", "keep"].map(k => "confirm." + k),
    ...["cancel", "delete"].map(k => "profile." + k),
    "vrr.off", "vrr.on", "vrr.fullscreen"
  ]
  for (const key of built) assert.equal(typeof en[key], "string", key)
})

test("i18n: a text with a placeholder starts with fixed words", () => {
  // Notification bodies and labels never open with a name someone typed. The
  // countdown's seconds are a number.
  const numbers = ["confirm.seconds"]
  for (const [key, text] of Object.entries(en))
    if (text.includes("%1") && !numbers.includes(key)) assert.ok(!text.startsWith("%"), key)
})
