import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Common
import qs.Services
import qs.Modules.Bar.Widgets

PanelWindow {
  id: root

  property var parentScreen: null
  property real barHeight: Theme.barHeight + Theme.space2() * 2

  readonly property string targetScreenName: Hyprland.focusedMonitor
    ? Hyprland.focusedMonitor.name
    : Quickshell.screens.length > 0 ? Quickshell.screens[0].name : ""
  readonly property bool isTargetScreen:
    root.parentScreen && root.parentScreen.name === root.targetScreenName

  screen: root.parentScreen
  visible: root.isTargetScreen && MediaControlsService.osdType !== ""
  anchors {
    top: true
    left: true
  }
  margins {
    top: root.barHeight + Theme.spaceXS
    left: Math.max(
      Theme.spaceS,
      Math.round(((root.parentScreen ? root.parentScreen.width : 340)
        - root.width) / 2)
    )
  }
  implicitWidth: Math.max(1, Math.min(
    340,
    (root.parentScreen ? root.parentScreen.width : 340) - Theme.spaceM * 2
  ))
  implicitHeight: osdSurface.implicitHeight
  color: "transparent"
  surfaceFormat.opaque: false
  exclusionMode: ExclusionMode.Ignore
  WlrLayershell.namespace: "myquickshell-media-osd"
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

  Rectangle {
    id: osdSurface
    width: root.width
    implicitHeight: osdContent.implicitHeight + Theme.spaceM * 2
    radius: Theme.cornerRadius
    color: Theme.withAlpha(
      Theme.surfaceContainer,
      typeof SettingsData !== "undefined" ? SettingsData.popupTransparency : 0.6
    )
    border.width: 1
    border.color: Theme.withAlpha(Theme.outline, 0.35)

    Row {
      id: osdContent
      anchors.fill: parent
      anchors.margins: Theme.spaceM
      spacing: Theme.spaceM

      DmsIcon {
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.iconSizeLarge
        height: Theme.iconSizeLarge
        name: MediaControlsService.osdIcon
        color: Theme.primary
      }

      Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - Theme.iconSizeLarge - parent.spacing
        spacing: Theme.spaceXS

        Text {
          width: parent.width
          text: MediaControlsService.osdTitle
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeMedium
          font.weight: Font.DemiBold
          elide: Text.ElideRight
        }

        Text {
          width: parent.width
          visible: MediaControlsService.osdDetail !== ""
          text: MediaControlsService.osdDetail
          color: Theme.surfaceVariantText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          elide: Text.ElideRight
        }

        Rectangle {
          width: parent.width
          height: Theme.spaceXS
          visible: MediaControlsService.osdValue >= 0
          radius: Theme.pillRadius
          color: Theme.withAlpha(Theme.surfaceText, 0.16)

          Rectangle {
            width: parent.width * Math.max(
              0, Math.min(100, MediaControlsService.osdValue)
            ) / 100
            height: parent.height
            radius: Theme.pillRadius
            color: Theme.primary
          }
        }
      }
    }
  }
}
