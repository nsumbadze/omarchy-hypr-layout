import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// A big number in the corner of every screen for a few seconds, matching the
// numbers on the arrangement, so you can tell which box is which monitor.
Scope {
  id: root

  // Port names in the panel's order.
  property var order: []
  property bool shown: false

  function show() {
    root.shown = true
    hide.restart()
  }

  Timer {
    id: hide
    interval: 3000
    onTriggered: root.shown = false
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: window
      required property var modelData
      screen: modelData
      visible: root.shown
      color: "transparent"
      anchors { top: true; left: true }
      margins { top: Style.space(48); left: Style.space(48) }
      implicitWidth: card.width
      implicitHeight: card.height
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "hypr-layout-identify"

      readonly property int number: root.order.indexOf(modelData.name) + 1

      Rectangle {
        id: card
        width: column.implicitWidth + Style.space(56)
        height: column.implicitHeight + Style.space(36)
        radius: Style.cornerRadius * 2
        color: Commons.Color.popups.background
        border.width: Math.max(2, Style.space(3))
        border.color: Commons.Color.accent
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.96
        Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        Column {
          id: column
          anchors.centerIn: parent
          spacing: Style.space(2)
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: window.number > 0 ? String(window.number) : "?"
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.space(96)
            font.bold: true
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: window.modelData.name
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.heading
            font.bold: true
          }
          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            textFormat: Text.PlainText
            text: String(window.modelData.model || "").slice(0, 60)
            color: Commons.Util.alpha(Commons.Color.popups.text, 0.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }
}
