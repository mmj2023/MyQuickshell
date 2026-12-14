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

    function prepareForShutdown(): string {
      return ScreenshotService.prepareForShutdown()
    }
  }

  IpcHandler {
    target: "annotation"

    function toggle(): string {
      return ScreenshotService.toggleLiveAnnotation()
        ? "Toggled MyQuickshell live annotation"
        : "Could not start live annotation while another capture is active"
    }

    function passthrough(): string {
      return ScreenshotService.togglePassthrough()
        ? "Toggled live annotation pointer passthrough"
        : "Pointer passthrough is unavailable or live annotation is inactive"
    }
  }

  PanelWindow {
    screen: ScreenshotService.selectedScreen || Quickshell.screens[0]
    anchors {
      bottom: true
      right: true
    }
    margins {
      bottom: Theme.spaceM
      right: Theme.spaceM
    }
    visible: ScreenshotService.liveAnnotationActive
      && ScreenshotService.passthroughEnabled
    focusable: false
    WlrLayershell.namespace: "myquickshell-annotation-passthrough"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    implicitWidth: Theme.spaceXL
    implicitHeight: Theme.spaceXL

    Rectangle {
      anchors.fill: parent
      radius: Theme.pillRadius
      color: resumeMouse.containsMouse
        ? Theme.withAlpha(Theme.primary, 0.2) : "transparent"
    }

    Rectangle {
      anchors.centerIn: parent
      width: Theme.spaceM
      height: Theme.spaceM
      radius: Theme.pillRadius
      color: Theme.primary
      border.width: 1
      border.color: Theme.surface

    }

    MouseArea {
      id: resumeMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: ScreenshotService.togglePassthrough()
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

  Loader {
    active: true
    source: Qt.resolvedUrl("ScreenshotResultThumbnail.qml")
  }
}
