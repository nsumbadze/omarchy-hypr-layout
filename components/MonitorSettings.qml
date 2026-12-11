import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "../lib/Layout.js" as Layout

// The selected monitor's settings, one row each, every row starting at what
// the monitor runs now. A changed row gets an accent mark, so the marks are
// exactly what Apply will change.
Column {
  id: root

  property var draft: null
  property var drafts: []
  property var changed: ({})
  property int number: 0
  property var strings: null

  signal edited(string field, var value)

  spacing: Style.space(8)

  readonly property bool on: !!draft && draft.enabled
  readonly property real labelWidth: Style.space(130)

  readonly property var resolutions: {
    if (!draft) return []
    var seen = {}
    var out = []
    for (var i = 0; i < draft.modes.length; i++) {
      var key = draft.modes[i].width + "x" + draft.modes[i].height
      if (seen[key]) continue
      seen[key] = true
      out.push({ value: key, label: draft.modes[i].width + " × " + draft.modes[i].height })
    }
    return out
  }

  readonly property var rates: {
    if (!draft) return []
    var out = []
    for (var i = 0; i < draft.modes.length; i++) {
      var m = draft.modes[i]
      if (m.width === draft.width && m.height === draft.height)
        out.push({ value: String(m.refresh), label: Commons.I18n.formatNumber(m.refresh, m.refresh % 1 ? 2 : 0) + " Hz" })
    }
    return out
  }

  readonly property var scales: draft ? Layout.scalesFor(draft).map(function(s) {
    return { value: String(s), label: Commons.I18n.formatNumber(s, s % 1 ? 2 : 0) + "×" }
  }) : []

  readonly property var mirrorOptions: {
    var out = [{ value: "", label: strings ? strings.t("mirror.none") : "None" }]
    for (var i = 0; i < drafts.length; i++) {
      var d = drafts[i]
      if (draft && d.name !== draft.name && d.enabled && !d.mirror) out.push({ value: d.name, label: d.name })
    }
    return out
  }

  function modeFor(width, height, refresh) {
    var best = null
    for (var i = 0; i < draft.modes.length; i++) {
      var m = draft.modes[i]
      if (m.width !== width || m.height !== height) continue
      if (!best || Math.abs(m.refresh - refresh) < Math.abs(best.refresh - refresh)) best = m
    }
    return best
  }

  // ------------------------------------------------------------- header
  Item {
    width: parent.width
    height: Math.max(headerText.implicitHeight, onSwitch.implicitHeight)

    Row {
      id: headerText
      anchors { left: parent.left; verticalCenter: parent.verticalCenter }
      spacing: Style.space(8)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: String(root.number)
        color: Commons.Color.accent
        font.family: Style.font.family
        font.pixelSize: Style.font.heading
        font.bold: true
      }
      Column {
        anchors.verticalCenter: parent.verticalCenter
        Text {
          textFormat: Text.PlainText
          text: root.draft ? root.draft.name : ""
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
        Text {
          textFormat: Text.PlainText
          text: root.draft ? root.draft.description : ""
          elide: Text.ElideRight
          width: Math.min(implicitWidth, root.width - root.labelWidth - Style.space(80))
          color: Commons.Util.alpha(Commons.Color.popups.text, 0.55)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }
    }

    Row {
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      spacing: Style.space(8)
      Text {
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.strings ? root.strings.t(root.on ? "monitor.on" : "monitor.off") : ""
        color: root.changed.enabled ? Commons.Color.accent : Commons.Util.alpha(Commons.Color.popups.text, 0.7)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
      ToggleSwitch {
        id: onSwitch
        anchors.verticalCenter: parent.verticalCenter
        checked: root.on
        onToggled: root.edited("enabled", !root.on)
      }
    }
  }

  // --------------------------------------------------------------- rows
  Grid {
    width: parent.width
    columns: 2
    columnSpacing: Style.space(10)
    rowSpacing: Style.space(6)
    visible: root.on
    verticalItemAlignment: Grid.AlignVCenter

    SettingLabel { width: root.labelWidth; text: root.strings ? root.strings.t("monitor.resolution") : ""; marked: !!root.changed.mode }
    Row {
      spacing: Style.space(6)
      Dropdown {
        width: Style.space(170)
        showLabel: false
        options: root.resolutions
        value: root.draft ? root.draft.width + "x" + root.draft.height : ""
        onChanged: function(value) {
          var p = value.split("x")
          var m = root.modeFor(Number(p[0]), Number(p[1]), root.draft.refresh)
          if (m) root.edited("mode", m)
        }
      }
      Dropdown {
        width: Style.space(120)
        showLabel: false
        options: root.rates
        value: root.draft ? String(root.draft.refresh) : ""
        onChanged: function(value) {
          var m = root.modeFor(root.draft.width, root.draft.height, Number(value))
          if (m) root.edited("mode", m)
        }
      }
    }

    SettingLabel { width: root.labelWidth; text: root.strings ? root.strings.t("monitor.scale") : ""; marked: !!root.changed.scale }
    Dropdown {
      width: Style.space(120)
      showLabel: false
      options: root.scales
      value: root.draft ? String(Layout.round3(root.draft.scale)) : ""
      onChanged: function(value) { root.edited("scale", Number(value)) }
    }

    SettingLabel { width: root.labelWidth; text: root.strings ? root.strings.t("monitor.rotation") : ""; marked: !!root.changed.transform }
    ButtonGroup {
      focusable: false
      value: root.draft ? String(root.draft.transform) : "0"
      options: [
        { value: "0", label: "0°" }, { value: "1", label: "90°" },
        { value: "2", label: "180°" }, { value: "3", label: "270°" }
      ]
      onChanged: function(value) { root.edited("transform", Number(value)) }
    }

    SettingLabel { width: root.labelWidth; text: root.strings ? root.strings.t("monitor.vrr") : ""; marked: !!root.changed.vrr }
    ButtonGroup {
      focusable: false
      value: root.draft ? String(root.draft.vrr) : "0"
      options: [
        { value: "0", label: root.strings ? root.strings.t("vrr.off") : "Off" },
        { value: "1", label: root.strings ? root.strings.t("vrr.on") : "On" },
        { value: "2", label: root.strings ? root.strings.t("vrr.fullscreen") : "Fullscreen" }
      ]
      onChanged: function(value) { root.edited("vrr", Number(value)) }
    }

    SettingLabel { width: root.labelWidth; text: root.strings ? root.strings.t("monitor.mirror") : ""; marked: !!root.changed.mirror; visible: root.drafts.length > 1 }
    Dropdown {
      visible: root.drafts.length > 1
      width: Style.space(170)
      showLabel: false
      options: root.mirrorOptions
      value: root.draft ? root.draft.mirror : ""
      onChanged: function(value) { root.edited("mirror", value) }
    }
  }
}
