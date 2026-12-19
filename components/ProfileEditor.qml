import QtQuick
import QtQuick.Controls
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "../lib/Layout.js" as Layout

Item {
  id: editor
  required property var strings
  required property var initialDrafts
  property var drafts: []
  required property string originalName
  required property bool duplicate
  property int selected: 0
  readonly property var display: drafts[selected] || null
  readonly property string proposedName: nameField.text.trim()
  readonly property string errorKey: duplicate ? "profile.duplicate" : (Layout.problems(drafts)[0] || "")
  signal save(string name)
  signal cancel()
  implicitHeight: form.implicitHeight + footer.height + Style.spacing.md
  Keys.onEscapePressed: editor.cancel()

  // Dropdown writes its value on selection. Keep it in sync when switching
  // displays, including after an earlier manual selection.
  component EditorDropdown: Dropdown {
    required property string currentValue
    onCurrentValueChanged: value = currentValue
    Component.onCompleted: value = currentValue
  }

  function change(field, value) {
    editor.drafts = Layout.editDisplay(drafts, selected, field, value)
  }

  onVisibleChanged: if (visible) {
    drafts = initialDrafts
    selected = 0
    nameField.text = originalName
    scroll.contentItem.contentY = 0
    nameField.forceActiveFocus()
  }

  ScrollView {
    id: scroll
    anchors.fill: parent
    anchors.bottomMargin: footer.height + Style.spacing.md
    clip: true
    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
    readonly property real gutter: effectiveScrollBarWidth > 0 ? effectiveScrollBarWidth + Style.spacing.sm : 0
    leftPadding: mirrored ? gutter : 0
    rightPadding: mirrored ? 0 : gutter

    Column {
      id: form
      width: scroll.availableWidth
      spacing: Style.spacing.sm

      PanelSectionHeader {
        text: editor.originalName ? editor.strings.t("profile.editTitle") : editor.strings.t("profile.newTitle")
        foreground: Commons.Color.accent
        fontFamily: Style.font.family
      }
      TextField {
        id: nameField
        width: parent.width
        maximumLength: 48
        placeholderText: editor.strings.t("profile.name")
        onAccepted: if (saveButton.enabled) editor.save(editor.proposedName)
      }
      EditorDropdown {
        width: parent.width
        label: editor.strings.t("profile.display")
        options: editor.drafts.map(function(d, i) { return { value: String(i), label: d.name + " · " + d.description } })
        currentValue: String(editor.selected)
        onChanged: value => editor.selected = Number(value)
      }
      EditorDropdown {
        width: parent.width
        label: editor.strings.t("profile.output")
        options: [
          { value: "on", label: editor.strings.t("profile.on") },
          { value: "off", label: editor.strings.t("profile.off") }
        ].concat(editor.drafts.filter(function(d) {
          return d.name !== editor.display.name && d.enabled && !d.mirror
        }).map(function(d) { return { value: "mirror:" + d.name, label: editor.strings.t("profile.mirror").arg(d.name) } }))
        currentValue: !editor.display || !editor.display.enabled ? "off" : editor.display.mirror ? "mirror:" + editor.display.mirror : "on"
        onChanged: value => editor.change("output", value)
      }
      EditorDropdown {
        width: parent.width
        label: editor.strings.t("profile.mode")
        options: editor.display ? editor.display.modes.map(function(m) {
          return { value: Layout.modeKey(m), label: m.width + "×" + m.height + " · " + m.refresh + " Hz" }
        }) : []
        currentValue: editor.display ? Layout.modeKey(editor.display) : ""
        onChanged: value => editor.change("mode", value)
      }
      Row {
        width: parent.width
        spacing: Style.spacing.sm
        EditorDropdown {
          width: (parent.width - parent.spacing) / 2
          label: editor.strings.t("profile.scale")
          options: editor.display ? Layout.scalesFor(editor.display).map(function(s) {
            return { value: String(s), label: Math.round(s * 100) + "%" }
          }) : []
          currentValue: editor.display ? String(editor.display.scale) : ""
          onChanged: value => editor.change("scale", value)
        }
        EditorDropdown {
          width: (parent.width - parent.spacing) / 2
          label: editor.strings.t("profile.rotation")
          options: [0, 1, 2, 3].map(function(i) { return { value: String(i), label: (90 * i) + "°" } })
          currentValue: editor.display ? String(editor.display.transform & 3) : "0"
          onChanged: value => editor.change("transform", (editor.display.transform & 4) | Number(value))
        }
      }
      EditorDropdown {
        width: parent.width
        label: editor.strings.t("vrr")
        options: ["vrr.off", "vrr.on", "vrr.fullscreen"].map(function(k, i) {
          return { value: String(i), label: editor.strings.t(k) }
        })
        currentValue: editor.display ? String(editor.display.vrr) : ""
        onChanged: value => editor.change("vrr", value)
      }
      Row {
        visible: Layout.placed(editor.drafts).length > 1
        width: parent.width
        spacing: Style.spacing.xs
        Repeater {
          model: ["extend", "stack"]
          Button {
            required property string modelData
            width: (parent.width - parent.spacing) / 2
            bordered: true
            focusable: true
            text: editor.strings.t("preset." + modelData)
            onClicked: editor.drafts = Layout.arrange(editor.drafts, modelData === "stack" ? "down" : "right", Layout.spatialOrder(editor.drafts))
          }
        }
      }
    }
  }

  Column {
    id: footer
    anchors.bottom: parent.bottom
    width: parent.width
    spacing: Style.spacing.sm
    Text {
      width: parent.width
      wrapMode: Text.Wrap
      textFormat: Text.PlainText
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      color: editor.errorKey ? Commons.Color.accent : Commons.Color.foreground
      text: editor.strings.t(editor.errorKey || "profile.applyHint")
    }
    Row {
      width: parent.width
      spacing: Style.spacing.xs
      Button {
        width: (parent.width - parent.spacing) / 2
        focusable: true
        bordered: true
        text: editor.strings.t("profile.cancel")
        onClicked: editor.cancel()
      }
      Button {
        id: saveButton
        width: (parent.width - parent.spacing) / 2
        focusable: true
        enabled: !!editor.proposedName && !editor.errorKey
        opacity: enabled ? 1 : 0.5
        active: enabled
        bordered: true
        text: editor.strings.t("profile.create")
        onClicked: editor.save(editor.proposedName)
      }
    }
  }
}
