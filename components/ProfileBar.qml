import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Saved layouts: load one into the draft, save the draft under a name, and
// whether a kept layout becomes this set of monitors' automatic profile.
Column {
  id: root

  property var profiles: null
  property var autoProfile: null
  property bool remember: true
  property var strings: null

  signal load(string name)
  signal save(string name)
  signal remove(string name)
  signal rememberToggled()
  signal done()

  property string chosen: ""
  spacing: Style.space(8)

  readonly property var options: {
    var list = root.profiles ? root.profiles.all : []
    return list.map(function(p) {
      var tag = p.auto ? "  ·  " + root.strings.t("profile.autoTag") : p.legacy ? "  ·  " + root.strings.t("profile.legacyTag") : ""
      return { value: p.name, label: p.name + tag }
    })
  }

  onOptionsChanged: {
    var names = root.options.map(function(o) { return o.value })
    if (names.indexOf(root.chosen) === -1) root.chosen = root.autoProfile ? root.autoProfile.name : (names[0] || "")
  }

  Row {
    width: parent.width
    spacing: Style.space(6)

    Dropdown {
      id: picker
      width: Style.space(230)
      showLabel: false
      visible: root.options.length > 0
      options: root.options
      value: root.chosen
      onChanged: function(value) { root.chosen = value }
    }
    Button {
      visible: root.options.length > 0
      text: root.strings ? root.strings.t("profile.load") : ""
      onClicked: { root.load(root.chosen); root.done() }
    }
    Button {
      visible: root.options.length > 0 && !!root.profiles && !!root.profiles.byName(root.chosen) && !root.profiles.byName(root.chosen).legacy
      text: "\u{F0A7A}"
      tooltipText: root.strings ? root.strings.t("profile.delete") : ""
      onClicked: root.remove(root.chosen)
    }
    Text {
      visible: root.options.length === 0
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.strings ? root.strings.t("profile.none") : ""
      color: Commons.Util.alpha(Commons.Color.popups.text, 0.55)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }
  }

  Row {
    width: parent.width
    spacing: Style.space(6)

    TextField {
      id: nameField
      width: Style.space(230)
      placeholderText: root.strings ? root.strings.t("profile.namePlaceholder") : ""
      maximumLength: 48
      onAccepted: { root.save(text); text = ""; root.done() }
    }
    Button {
      text: root.strings ? root.strings.t("profile.save") : ""
      enabled: nameField.text.trim().length > 0
      onClicked: { root.save(nameField.text); nameField.text = ""; root.done() }
    }
  }

  Toggle {
    width: parent.width
    label: root.strings ? root.strings.t("profile.remember") : ""
    description: root.strings ? root.strings.t("profile.rememberHint") : ""
    checked: root.remember
    onClicked: root.rememberToggled()
  }
}
