import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Services

Rectangle {
  id: root

  property var target: null
  readonly property bool available: NotificationFocusService.canFocus(root.target)

  visible: available
  implicitWidth: focusLabel.implicitWidth + Theme.spaceM * 2
  implicitHeight: focusLabel.implicitHeight + Theme.spaceS
  radius: Theme.hoverRadius
  color: Theme.withAlpha(Theme.primary, focusMouse.containsMouse ? 0.2 : 0.1)

  Text {
    id: focusLabel
    anchors.centerIn: parent
    text: qsTr("Focus")
    color: Theme.surfaceText
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeSmall
  }

  MouseArea {
    id: focusMouse
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: NotificationFocusService.focus(root.target)
  }
}
