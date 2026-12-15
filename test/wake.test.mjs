// Waking from sleep and the lid (lib/Wake.js): node --test test/
import { test } from "node:test"
import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import { join } from "node:path"

const root = new URL("..", import.meta.url).pathname
const src = readFileSync(join(root, "lib/Wake.js"), "utf8").replace(/^\.pragma library\s*$/m, "")
const Wake = new Function(src + "return { logindEvent, retryDelay, MAX_RETRIES }")()

test("logind: the end of a suspend and a lid change are events, the rest is not", () => {
  const at = "/org/freedesktop/login1: "
  assert.equal(Wake.logindEvent(at + "org.freedesktop.login1.Manager.PrepareForSleep (false,)"), "resume")
  assert.equal(Wake.logindEvent(at + "org.freedesktop.login1.Manager.PrepareForSleep (true,)"), "")
  assert.equal(Wake.logindEvent(at + "org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Manager', {'LidClosed': <true>}, @as [])"), "lid")
  assert.equal(Wake.logindEvent(at + "org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Manager', {'LidClosed': <false>}, @as [])"), "lid")
  // Other properties, and other interfaces, are not.
  assert.equal(Wake.logindEvent(at + "org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Manager', {'IdleHint': <true>}, @as [])"), "")
  assert.equal(Wake.logindEvent(at + "org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Session', {'LidClosed': <true>}, @as [])"), "")
  assert.equal(Wake.logindEvent(at + "org.freedesktop.login1.Manager.PrepareForShutdown (false,)"), "")
  assert.equal(Wake.logindEvent("Monitoring signals on object /org/freedesktop/login1 owned by org.freedesktop.login1"), "")
  assert.equal(Wake.logindEvent("The name org.freedesktop.login1 is owned by :1.5"), "")
  assert.equal(Wake.logindEvent(""), "")
  assert.equal(Wake.logindEvent(undefined), "")
})

test("logind monitor restarts back off and then stop", () => {
  assert.deepEqual([0, 1, 2, 3, 4, 5].map(Wake.retryDelay), [1000, 2000, 4000, 8000, 16000, 32000])
  assert.equal(Wake.retryDelay(Wake.MAX_RETRIES), -1)
  assert.equal(Wake.retryDelay(100), -1)
  for (let i = 0; i < Wake.MAX_RETRIES; i++) assert.ok(Wake.retryDelay(i) <= 60000)
})
