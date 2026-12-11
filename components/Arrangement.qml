import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../lib/Layout.js" as Layout

// The monitors drawn to scale, as Hyprland will place them. Drag one and drop
// it anywhere: it lands against the nearest free side of another monitor,
// lined up when its edges come close. A monitor that mirrors another shows as
// a badge on that one; monitors switched off wait in the row underneath.
Item {
  id: root

  property var drafts: []
  property var changes: ({})
  property string selected: ""
  property var strings: null

  signal picked(string name)
  signal dropped(string name, real x, real y)
  signal switchedOn(string name)

  readonly property var placedList: Layout.placed(drafts)
  readonly property var offList: drafts.filter(function(d) { return !d.enabled })

  readonly property real pad: Style.space(14)
  readonly property real trayHeight: offList.length ? Style.space(30) : 0
  readonly property var bounds: {
    var minX = 0, minY = 0, maxX = 1, maxY = 1
    for (var i = 0; i < placedList.length; i++) {
      var r = Layout.rect(placedList[i])
      if (i === 0) { minX = r.x; minY = r.y; maxX = r.x + r.w; maxY = r.y + r.h; continue }
      minX = Math.min(minX, r.x); minY = Math.min(minY, r.y)
      maxX = Math.max(maxX, r.x + r.w); maxY = Math.max(maxY, r.y + r.h)
    }
    return { x: minX, y: minY, w: Math.max(1, maxX - minX), h: Math.max(1, maxY - minY) }
  }
  // Logical pixels to panel pixels, leaving room to drag past the edges.
  readonly property real k: Math.min((width - pad * 2) / (bounds.w * 1.35), (height - trayHeight - pad * 2) / (bounds.h * 1.25))
  readonly property real originX: (width - bounds.w * k) / 2
  readonly property real originY: (height - trayHeight - bounds.h * k) / 2

  function mirrorsOf(name) {
    return drafts.filter(function(d) { return d.enabled && d.mirror === name }).map(function(d) { return d.name })
  }

  function indexOf(name) {
    for (var i = 0; i < drafts.length; i++) if (drafts[i].name === name) return i
    return -1
  }

  Rectangle {
    anchors.fill: parent
    anchors.bottomMargin: root.trayHeight
    radius: Style.cornerRadius
    color: Commons.Util.alpha(Commons.Color.popups.text, 0.035)
    border.width: 1
    border.color: Commons.Util.alpha(Commons.Color.popups.text, 0.08)

    // A faint grid, so the scale reads as space rather than a picture.
    Canvas {
      anchors.fill: parent
      opacity: 0.5
      onPaint: {
        var ctx = getContext("2d")
        ctx.clearRect(0, 0, width, height)
        ctx.fillStyle = Commons.Util.alpha(Commons.Color.popups.text, 0.12)
        var step = Style.space(16)
        for (var x = step / 2; x < width; x += step)
          for (var y = step / 2; y < height; y += step) ctx.fillRect(x, y, 1, 1)
      }
    }
  }

  Repeater {
    model: root.placedList

    delegate: Item {
      id: tile
      required property var modelData
      readonly property var r: Layout.rect(modelData)
      readonly property bool isSelected: modelData.name === root.selected
      readonly property bool changed: !!root.changes[modelData.name]
      readonly property var mirrors: root.mirrorsOf(modelData.name)
      readonly property real homeX: root.originX + (r.x - root.bounds.x) * root.k
      readonly property real homeY: root.originY + (r.y - root.bounds.y) * root.k

      x: homeX
      y: homeY
      width: Math.max(Style.space(24), r.w * root.k)
      height: Math.max(Style.space(18), r.h * root.k)
      z: drag.drag.active ? 10 : (isSelected ? 2 : 1)

      Behavior on x { enabled: !drag.drag.active; NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
      Behavior on y { enabled: !drag.drag.active; NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
      Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
      Behavior on height { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }

      Rectangle {
        anchors.fill: parent
        radius: Math.max(2, Style.cornerRadius)
        color: tile.isSelected ? Commons.Util.alpha(Commons.Color.accent, 0.22) : Commons.Util.alpha(Commons.Color.popups.text, 0.08)
        border.width: tile.isSelected ? 2 : 1
        border.color: tile.isSelected ? Commons.Color.accent : Commons.Util.alpha(Commons.Color.popups.text, drag.containsMouse ? 0.5 : 0.25)
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        // The top edge, where the bar sits on a real screen.
        Rectangle {
          anchors { top: parent.top; left: parent.left; right: parent.right; margins: 2 }
          height: Math.max(2, parent.height * 0.05)
          radius: 1
          color: Commons.Util.alpha(tile.isSelected ? Commons.Color.accent : Commons.Color.popups.text, 0.35)
          rotation: 0
          visible: tile.modelData.transform === 0
        }

        Column {
          anchors.centerIn: parent
          width: parent.width - Style.space(8)
          spacing: Style.space(1)

          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: String(root.indexOf(tile.modelData.name) + 1)
            color: tile.isSelected ? Commons.Color.accent : Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Math.min(Style.font.display, Math.max(Style.font.body, tile.height * 0.3))
            font.bold: true
          }
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: tile.modelData.name + (tile.changed ? " •" : "")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            visible: tile.height > Style.space(44)
          }
          Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: tile.modelData.width + "×" + tile.modelData.height + " · " + Math.round(tile.modelData.refresh) + " Hz" + (tile.modelData.scale !== 1 ? " · " + tile.modelData.scale + "×" : "")
            color: Commons.Util.alpha(Commons.Color.popups.text, 0.6)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            visible: tile.height > Style.space(60) && tile.width > Style.space(90)
          }
        }

        // Monitors showing this one.
        Rectangle {
          visible: tile.mirrors.length > 0
          anchors { right: parent.right; bottom: parent.bottom; margins: Style.space(4) }
          radius: height / 2
          height: mirrorText.implicitHeight + Style.space(4)
          width: mirrorText.implicitWidth + Style.space(10)
          color: Commons.Color.accent
          Text {
            id: mirrorText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F11FD} " + tile.mirrors.join(", ")
            color: Commons.Color.popups.background
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }
      }

      MouseArea {
        id: drag
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: drag.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        drag.target: tile
        drag.threshold: 4
        onPressed: root.picked(tile.modelData.name)
        onReleased: {
          if (!drag.drag.active && tile.x === tile.homeX && tile.y === tile.homeY) return
          var lx = (tile.x - root.originX) / root.k + root.bounds.x
          var ly = (tile.y - root.originY) / root.k + root.bounds.y
          root.dropped(tile.modelData.name, lx, ly)
          // The binding comes back with the new drafts; until then go home.
          tile.x = Qt.binding(function() { return tile.homeX })
          tile.y = Qt.binding(function() { return tile.homeY })
        }
      }
    }
  }

  // Monitors that are off: click one to switch it on at the end of the row.
  Row {
    anchors { left: parent.left; bottom: parent.bottom }
    height: root.trayHeight
    spacing: Style.space(6)
    visible: root.offList.length > 0

    Text {
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: root.strings ? root.strings.t("arrange.off") : "Off"
      color: Commons.Util.alpha(Commons.Color.popups.text, 0.55)
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    Repeater {
      model: root.offList
      delegate: Rectangle {
        required property var modelData
        anchors.verticalCenter: parent.verticalCenter
        height: Style.space(22)
        width: offLabel.implicitWidth + Style.space(16)
        radius: Style.cornerRadius
        color: modelData.name === root.selected ? Commons.Util.alpha(Commons.Color.accent, 0.2) : "transparent"
        border.width: 1
        border.color: modelData.name === root.selected ? Commons.Color.accent : Commons.Util.alpha(Commons.Color.popups.text, 0.3)
        Text {
          id: offLabel
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: (root.indexOf(parent.modelData.name) + 1) + "  " + parent.modelData.name
          color: Commons.Util.alpha(Commons.Color.popups.text, 0.75)
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(parent.modelData.name)
          onDoubleClicked: root.switchedOn(parent.modelData.name)
        }
      }
    }
  }
}
