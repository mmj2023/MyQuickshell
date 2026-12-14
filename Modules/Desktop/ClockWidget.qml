import QtQuick
import qs.Common
import qs.Services

Item {
  id: root

  readonly property var timeParts: ClockService.timeWithSecondsString.split(":").map(Number)
  readonly property real clockSize: Math.min(width * 0.68, height * 0.68)
  readonly property real hourAngle: ((timeParts[0] || 0) % 12) * 30 + (timeParts[1] || 0) * 0.5
  readonly property real minuteAngle: (timeParts[1] || 0) * 6 + (timeParts[2] || 0) * 0.1

  Item {
    id: face
    width: root.clockSize
    height: root.clockSize
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.top
    anchors.topMargin: Theme.spaceM

    Rectangle {
      anchors.fill: parent
      radius: Theme.pillRadius
      color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.7)
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.5)
    }

    Repeater {
      model: 12

      Rectangle {
        required property int index
        readonly property real angle: index * 30 * Math.PI / 180
        width: Math.max(Theme.spaceXXS, face.width * 0.018)
        height: width
        radius: Theme.pillRadius
        x: face.width / 2 + Math.sin(angle) * face.width * 0.39 - width / 2
        y: face.height / 2 - Math.cos(angle) * face.height * 0.39 - height / 2
        color: Theme.withAlpha(Theme.surfaceText, 0.72)
      }
    }

    Rectangle {
      width: Math.max(Theme.spaceXS, face.width * 0.055)
      height: face.height * 0.27
      radius: Theme.pillRadius
      anchors.horizontalCenter: parent.horizontalCenter
      y: face.height * 0.23
      color: Theme.surfaceText
      transformOrigin: Item.Bottom
      rotation: root.hourAngle
    }

    Rectangle {
      width: Math.max(Theme.spaceXXS, face.width * 0.025)
      height: face.height * 0.36
      radius: Theme.pillRadius
      anchors.horizontalCenter: parent.horizontalCenter
      y: face.height * 0.14
      color: Theme.primary
      transformOrigin: Item.Bottom
      rotation: root.minuteAngle
    }

    Rectangle {
      width: Theme.spaceS
      height: width
      anchors.centerIn: parent
      radius: Theme.pillRadius
      color: Theme.primary
    }

    Text {
      width: face.width * 0.76
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: face.height * 0.18
      text: ClockService.dateString
      color: Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Math.min(Theme.fontSizeSmall, face.width * 0.075)
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.NoWrap
      elide: Text.ElideRight
    }
  }
}
