import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "components"
import "lib/Layout.js" as Layout

// hypr-layout in the bar: click the monitor icon and arrange your displays.
//
// Everything is a draft until Apply. Applying changes every monitor in one
// step, then asks whether to keep it and puts the old layout back by itself
// if nobody answers, so a black screen fixes itself. Kept layouts go to
// Omarchy's own monitor settings, and, when "Switch automatically" is on, to a
// profile for this exact set of monitors that the service brings back
// whenever they are plugged in again.
BarWidget {
  id: root
  moduleName: "io.github.nsumbadze.hypr-layout"

  readonly property int confirmSeconds: Math.max(5, Math.min(60, Number(setting("confirmSeconds", 15)) || 15))

  property bool panelOpen: false
  property var drafts: []
  property string selected: ""
  // "", "applying", "confirm"
  property string phase: ""
  property int countdown: 0
  property bool remember: true
  property bool showConfig: false
  property string message: ""
  // The drafts last applied, to keep or revert.
  property var appliedDrafts: []

  readonly property var current: displays.current
  readonly property var changes: Layout.changes(drafts, current)
  readonly property int changeCount: Layout.changeCount(drafts, current)
  readonly property var problems: Layout.problems(drafts)
  readonly property bool blocked: problems.some(function(p) { return p !== "problem.gap" })
  readonly property var selectedDraft: Layout.find(drafts, selected)
  readonly property bool hasInternal: drafts.some(function(d) { return d.internal })
  readonly property var autoProfile: Layout.autoProfileFor(profiles.profiles, current)

  function open() {
    root.message = ""
    root.showConfig = false
    displays.refresh()
    if (root.phase === "") root.reset()
    root.panelOpen = true
  }
  function close() { root.panelOpen = false }
  function toggle() { root.panelOpen ? root.close() : root.open() }

  function reset() {
    root.drafts = Layout.clone(displays.current)
    if (!Layout.find(root.drafts, root.selected)) {
      var on = Layout.placed(root.drafts)
      root.selected = on.length ? on[0].name : (root.drafts.length ? root.drafts[0].name : "")
    }
  }

  // Changes one field of the selected monitor.
  function edit(field, value) {
    var next = Layout.clone(root.drafts)
    var d = Layout.find(next, root.selected)
    if (!d) return
    var wasPlaced = d.enabled && !d.mirror
    d[field] = value
    if (field === "mode") { d.width = value.width; d.height = value.height; d.refresh = value.refresh; delete d.mode; d.scale = Layout.fitScale(d) }
    if (field === "enabled" && !value) {
      // Whatever mirrored it goes back to showing its own desktop.
      for (var i = 0; i < next.length; i++) if (next[i].mirror === d.name) next[i].mirror = ""
    }
    var placedNow = d.enabled && !d.mirror
    // A monitor coming into the layout goes to the right-hand end; a size
    // change keeps everyone touching.
    if (placedNow && !wasPlaced) {
      var order = Layout.spatialOrder(root.drafts).filter(function(n) { return n !== d.name })
      order.push(d.name)
      next = Layout.arrange(next, "right", order)
    } else if (["mode", "scale", "transform"].indexOf(field) !== -1 || wasPlaced !== placedNow) {
      next = Layout.snap(next, d.name, d.x, d.y)
    }
    root.drafts = next
  }

  function usePreset(kind) {
    root.drafts = Layout.preset(root.drafts, kind)
    var d = Layout.find(root.drafts, root.selected)
    if (!d || !d.enabled) {
      var on = Layout.placed(root.drafts)
      if (on.length) root.selected = on[0].name
    }
  }

  function loadProfile(name) {
    var p = profiles.byName(name)
    if (p) root.drafts = Layout.applyProfile(p, root.drafts)
  }

  function saveProfile(name) {
    var clean = String(name || "").trim().slice(0, 48)
    if (!clean) return
    profiles.save(Layout.toProfile(clean, root.drafts, false))
    root.message = tr.t("profile.saved").arg(clean)
  }

  function apply() {
    if (root.blocked || root.phase !== "" || root.changeCount === 0) return
    root.phase = "applying"
    root.message = ""
    root.appliedDrafts = Layout.clone(root.drafts)
    displays.apply(root.drafts, true)
  }

  function keep() {
    if (root.phase !== "confirm") return
    tick.stop()
    root.phase = ""
    displays.persist(root.appliedDrafts)
    if (root.remember) {
      var existing = Layout.autoProfileFor(profiles.profiles, root.appliedDrafts)
      var name = existing ? existing.name : tr.t("profile.autoName").arg(Layout.placed(root.appliedDrafts).length)
      profiles.save(Layout.toProfile(name, root.appliedDrafts, true))
    }
    root.message = tr.t("apply.kept")
  }

  function revert() {
    if (root.phase !== "confirm") return
    tick.stop()
    root.phase = ""
    displays.revert()
    root.message = tr.t("apply.reverted")
    revertSettle.restart()
  }

  function selectNext(step) {
    var names = root.drafts.map(function(d) { return d.name })
    if (!names.length) return
    var i = names.indexOf(root.selected)
    root.selected = names[(i + step + names.length) % names.length]
  }

  function handleKey(event) {
    if (root.phase === "confirm") {
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Y) { root.keep(); event.accepted = true }
      else if (event.key === Qt.Key_Escape || event.key === Qt.Key_N || event.key === Qt.Key_Backspace) { root.revert(); event.accepted = true }
      return
    }
    var dir = null
    switch (event.key) {
      case Qt.Key_Left: case Qt.Key_H: dir = [-1, 0]; break
      case Qt.Key_Right: case Qt.Key_L: dir = [1, 0]; break
      case Qt.Key_Up: case Qt.Key_K: dir = [0, -1]; break
      case Qt.Key_Down: case Qt.Key_J: dir = [0, 1]; break
    }
    if (dir) {
      if (Commons.I18n.rightToLeft) dir = [-dir[0], dir[1]]
      root.drafts = Layout.nudge(root.drafts, root.selected, dir[0], dir[1])
    } else if (event.key === Qt.Key_Tab) root.selectNext(1)
    else if (event.key === Qt.Key_Backtab) root.selectNext(-1)
    else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
      var n = event.key - Qt.Key_1
      if (n < root.drafts.length) root.selected = root.drafts[n].name
    } else if (event.key === Qt.Key_Space && root.selectedDraft) root.edit("enabled", !root.selectedDraft.enabled)
    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.apply()
    else if (event.key === Qt.Key_I) identify.show()
    else if (event.key === Qt.Key_R) root.reset()
    else if (event.key === Qt.Key_Escape) root.close()
    else return
    event.accepted = true
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Commons.Translations { id: tr; directory: Qt.resolvedUrl("i18n") }

  Displays {
    id: displays
    onRefreshed: if (root.phase === "" && root.changeCount === 0 || root.drafts.length === 0) root.reset()
    onApplied: function(ok) {
      if (root.phase !== "applying") return
      if (ok) {
        root.phase = "confirm"
        root.countdown = root.confirmSeconds
        tick.restart()
      } else {
        root.phase = ""
        root.message = tr.t("apply.failed").arg(displays.lastError || "?")
      }
    }
  }

  Profiles { id: profiles; monitors: displays.current }

  // omarchy-shell hypr-layout <command>, for keybindings:
  //   toggle | open | close | identify | keep | revert
  //   preset <extend|stack|mirror|laptop|external>   apply a preset
  //   profile <name>                                 apply a saved profile
  // preset and profile open the panel on the keep-or-revert countdown.
  ShellIpc {
    target: "hypr-layout"
    function toggle(): void { root.toggle() }
    function open(): void { root.open() }
    function close(): void { root.close() }
    function identify(): void { identify.show() }
    function keep(): void { root.keep() }
    function revert(): void { root.revert() }
    function preset(kind: string): void {
      if (["extend", "stack", "mirror", "laptop", "external"].indexOf(kind) === -1 || root.phase !== "") return
      root.open()
      root.usePreset(kind)
      root.apply()
    }
    function profile(name: string): void {
      if (!profiles.byName(name) || root.phase !== "") return
      root.open()
      root.loadProfile(name)
      root.apply()
    }
  }

  Identify { id: identify; order: root.drafts.map(function(d) { return d.name }) }

  // Counts down while the new layout waits to be kept, then puts the old one back.
  Timer {
    id: tick
    interval: 1000
    repeat: true
    onTriggered: {
      root.countdown -= 1
      if (root.countdown <= 0) root.revert()
    }
  }

  Timer {
    id: revertSettle
    interval: 900
    onTriggered: root.reset()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // md-monitor_multiple, md-monitor
    text: root.current.filter(function(d) { return d.enabled }).length > 1 ? "\u{F037A}" : "\u{F0379}"
    active: root.phase === "confirm"
    tooltipText: root.phase === "confirm" ? tr.t("apply.question").arg(root.countdown) : tr.t("bar.tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) identify.show()
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.panelOpen
    centerOnBar: false
    focusTarget: panel.loadedContent ? panel.loadedContent.keys : null
    contentWidth: panel.fittedContentWidth(Style.space(600) + panel.verticalContentInset)
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: Column {
      id: content
      property alias keys: keys
      width: Style.space(600)
      spacing: Style.space(12)

      // Takes the keys while nothing else has them: see handleKey().
      Item {
        id: keys
        width: 0; height: 0
        focus: true
        Keys.onPressed: function(event) { root.handleKey(event) }
      }

      // ---------------------------------------------------------- header
      Item {
        width: parent.width
        height: Math.max(titleColumn.implicitHeight, headerButtons.implicitHeight)

        Column {
          id: titleColumn
          anchors { left: parent.left; verticalCenter: parent.verticalCenter }
          spacing: Style.space(2)
          Text {
            textFormat: Text.PlainText
            text: tr.t("title")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.heading
            font.bold: true
          }
          Text {
            textFormat: Text.PlainText
            text: root.autoProfile
              ? tr.tn("subtitle.withProfile", root.current.length).arg(root.current.length).arg(root.autoProfile.name)
              : tr.tn("subtitle", root.current.length).arg(root.current.length)
            color: Commons.Util.alpha(Commons.Color.popups.text, 0.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Row {
          id: headerButtons
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          spacing: Style.space(6)
          Button {
            text: tr.t("action.identify")
            iconText: "\u{F13B4}"
            tooltipText: tr.t("action.identifyHint")
            onClicked: identify.show()
          }
          Button {
            text: tr.t("action.config")
            selected: root.showConfig
            onClicked: root.showConfig = !root.showConfig
          }
        }
      }

      // --------------------------------------------------------- presets
      ButtonGroup {
        id: presets
        focusable: false
        value: ""
        options: {
          var out = [
            { value: "extend", label: tr.t("preset.extend"), icon: "\u{F0379}" },
            { value: "stack", label: tr.t("preset.stack") },
            { value: "mirror", label: tr.t("preset.mirror"), icon: "\u{F11FD}" }
          ]
          if (root.hasInternal && root.drafts.length > 1) {
            out.push({ value: "laptop", label: tr.t("preset.laptop") })
            out.push({ value: "external", label: tr.t("preset.external") })
          }
          return out
        }
        onChanged: function(value) { root.usePreset(value); presets.value = "" }
      }

      // ---------------------------------------------------- arrangement
      Arrangement {
        width: parent.width
        height: Style.space(230)
        drafts: root.drafts
        changes: root.changes
        selected: root.selected
        strings: tr
        onPicked: function(name) { root.selected = name; keys.forceActiveFocus() }
        onDropped: function(name, x, y) { root.drafts = Layout.snap(root.drafts, name, x, y) }
        onSwitchedOn: function(name) { root.selected = name; root.edit("enabled", true) }
      }

      Text {
        width: parent.width
        visible: root.problems.length > 0
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: root.problems.map(function(p) { return tr.t(p) }).join("  ·  ")
        color: root.blocked ? Commons.Color.urgent : Commons.Color.warning
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      // ------------------------------------------------ selected monitor
      MonitorSettings {
        width: parent.width
        visible: !!root.selectedDraft && !root.showConfig
        draft: root.selectedDraft
        drafts: root.drafts
        changed: root.changes[root.selected] || ({})
        number: root.drafts.map(function(d) { return d.name }).indexOf(root.selected) + 1
        strings: tr
        onEdited: function(field, value) { root.edit(field, value) }
      }

      // What would be written, for dotfiles.
      Rectangle {
        width: parent.width
        visible: root.showConfig
        height: configText.implicitHeight + Style.space(20)
        radius: Style.cornerRadius
        color: Commons.Util.alpha(Commons.Color.popups.text, 0.05)
        TextEdit {
          id: configText
          anchors { fill: parent; margins: Style.space(10) }
          readOnly: true
          selectByMouse: true
          wrapMode: TextEdit.WrapAnywhere
          textFormat: TextEdit.PlainText
          text: {
            try { return "-- monitors.lua\n" + Layout.toLua(root.drafts) + "\n\n# monitors.conf\n" + Layout.toConf(root.drafts) }
            catch (e) { return String(e.message || e) }
          }
          color: Commons.Color.popups.text
          font.family: "monospace"
          font.pixelSize: Style.font.caption
        }
      }

      PanelSeparator { width: parent.width }

      // -------------------------------------------------------- profiles
      ProfileBar {
        width: parent.width
        profiles: profiles
        autoProfile: root.autoProfile
        remember: root.remember
        strings: tr
        onLoad: function(name) { root.loadProfile(name) }
        onSave: function(name) { root.saveProfile(name) }
        onRemove: function(name) { profiles.remove(name) }
        onRememberToggled: root.remember = !root.remember
        onDone: keys.forceActiveFocus()
      }

      // ---------------------------------------------------------- footer
      Item {
        width: parent.width
        height: Math.max(status.implicitHeight, footerButtons.implicitHeight)

        Text {
          id: status
          anchors { left: parent.left; right: footerButtons.left; rightMargin: Style.space(10); verticalCenter: parent.verticalCenter }
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          text: root.phase === "confirm" ? tr.t("apply.question").arg(root.countdown)
            : root.phase === "applying" ? tr.t("apply.applying")
            : root.message !== "" ? root.message
            : root.changeCount > 0 ? tr.tn("changes", root.changeCount).arg(root.changeCount)
            : tr.t("keys.hint")
          color: root.phase === "confirm" ? Commons.Color.accent : Commons.Util.alpha(Commons.Color.popups.text, 0.65)
          font.family: Style.font.family
          font.pixelSize: root.phase === "confirm" ? Style.font.body : Style.font.caption
          font.bold: root.phase === "confirm"
        }

        Row {
          id: footerButtons
          anchors { right: parent.right; verticalCenter: parent.verticalCenter }
          spacing: Style.space(6)

          Button {
            visible: root.phase !== "confirm"
            text: tr.t("action.reset")
            enabled: root.changeCount > 0
            onClicked: root.reset()
          }
          Button {
            visible: root.phase !== "confirm"
            text: tr.t("action.apply")
            bordered: true
            active: root.changeCount > 0 && !root.blocked
            enabled: root.changeCount > 0 && !root.blocked && root.phase === ""
            onClicked: root.apply()
          }
          Button {
            visible: root.phase === "confirm"
            text: tr.t("action.revert")
            onClicked: root.revert()
          }
          Button {
            visible: root.phase === "confirm"
            text: tr.t("action.keep")
            bordered: true
            active: true
            onClicked: root.keep()
          }
        }
      }
    }
  }
}
