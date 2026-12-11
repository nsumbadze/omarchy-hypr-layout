import QtQuick
import qs.Commons
import qs.Commons as Commons

// A setting's name, with an accent dot while it differs from what runs now.
Row {
  id: label
  property alias text: labelText.text
  property bool marked: false
  spacing: Style.space(6)

  Rectangle {
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(5); height: width; radius: width / 2
    color: Commons.Color.accent
    opacity: label.marked ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }
  }
  Text {
    id: labelText
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    color: label.marked ? Commons.Color.popups.text : Commons.Util.alpha(Commons.Color.popups.text, 0.7)
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }
}
