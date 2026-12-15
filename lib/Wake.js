.pragma library

// What logind says on the system bus, as `gdbus monitor --dest
// org.freedesktop.login1` prints it, one signal per line. Service.qml checks
// the monitors again after each of these, the same check a hotplug runs:
//   "resume" - a suspend or hibernate has ended (PrepareForSleep false)
//   "lid"    - the lid opened or closed (LidClosed changed)
// Anything else, the start of a suspend included, is "".
function logindEvent(line) {
  var text = String(line || "")
  if (/\.login1\.Manager\.PrepareForSleep \(false,/.test(text)) return "resume"
  if (/\.DBus\.Properties\.PropertiesChanged \('org\.freedesktop\.login1\.Manager',/.test(text) && /'LidClosed'/.test(text))
    return "lid"
  return ""
}

// How long to wait before starting the monitor again after it stopped, by how
// many times in a row it stopped without printing anything: 1s, 2s, 4s ... up
// to a minute, or -1 to stop trying (gdbus missing, or no system bus).
var MAX_RETRIES = 6

function retryDelay(failures) {
  if (failures >= MAX_RETRIES) return -1
  return Math.min(60000, 1000 * Math.pow(2, Math.max(0, failures)))
}
