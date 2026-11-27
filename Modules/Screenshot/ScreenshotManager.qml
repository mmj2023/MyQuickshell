import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services

Item {
  id: root

  Variants {
    model: Quickshell.screens

    delegate: Component {
      ScreenshotOverlay {
        required property var modelData
        targetScreen: modelData
      }
    }
  }

  IpcHandler {
    target: "screenshot"

    function capture(): string {
      ScreenshotService.start()
      return "Started MyQuickshell screenshot capture"
    }
  }

  PanelWindow {
    screen: Quickshell.screens[0]
    anchors {
      top: true
      right: true
    }
    margins {
      top: Theme.spaceM
      right: Theme.spaceM
    }
    visible: ScreenshotService.resultMessage !== ""
    focusable: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    implicitWidth: Math.min(
      420, Math.max(1, (Quickshell.screens[0]
        ? Quickshell.screens[0].width : 420) - Theme.spaceL * 2)
    )
    implicitHeight: resultLabel.implicitHeight + Theme.spaceL * 2

    Rectangle {
      anchors.fill: parent
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      Text {
        id: resultLabel
        anchors.fill: parent
        anchors.margins: Theme.spaceL
        text: ScreenshotService.resultMessage
        color: Theme.surfaceText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
      }
    }
  }
}
