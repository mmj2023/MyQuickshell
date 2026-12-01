import QtQuick
import qs.Common
import qs.Services

Rectangle {
  id: root

  property var target: null
  readonly property var action: NotificationFocusService.defaultAction(root.target)
  signal invoked(var action)

  visible: action !== null
  implicitWidth: openLabel.implicitWidth + Theme.spaceM * 2
  implicitHeight: openLabel.implicitHeight + Theme.spaceS
  radius: Theme.hoverRadius
  color: Theme.withAlpha(Theme.primary, openMouse.containsMouse ? 0.2 : 0.1)

  Text {
    id: openLabel
    anchors.centerIn: parent
    text: root.action && String(root.action.text || "").trim()
      ? root.action.text : qsTr("Open")
    color: Theme.surfaceText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeSmall
  }

  MouseArea {
    id: openMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: {
      if (root.action)
        root.invoked(root.action)
    }
  }
}
