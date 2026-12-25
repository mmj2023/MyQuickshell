import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

// Launcher button. Left click opens the built-in launcher; right click opens power actions.
BasePill {
  id: root

  property var barWindow: null
  property var parentScreen: null
  property bool powerMenuOpen: false
  property int powerMenuX: 0
  property int powerMenuY: 0

  onClicked: LauncherService.toggle()

  onRightClicked: {
    if (root.powerMenuOpen) {
      root.powerMenuOpen = false
      return
    }
    if (!root.barWindow)
      return
    if (!LockScreenService.powerActionPending) {
      LockScreenService.powerActionMessage = ""
      LockScreenService.statusMessage = ""
    }

    const point = root.mapToItem(root.barWindow.contentItem, 0, 0)
    const menuWidth = powerPopup.implicitWidth
    const menuHeight = powerPopup.implicitHeight
    const screenWidth = root.parentScreen
      ? root.parentScreen.width : root.barWindow.width
    const screenHeight = root.parentScreen
      ? root.parentScreen.height : root.barWindow.height
    root.powerMenuX = Math.round(Math.max(
      Theme.spaceS,
      Math.min(screenWidth - menuWidth - Theme.spaceS,
        point.x + root.width / 2 - menuWidth / 2)
    ))
    const below = point.y + root.height + Theme.spaceXS
    root.powerMenuY = Math.round(below + menuHeight <= screenHeight
      ? below : Math.max(Theme.spaceXS, point.y - menuHeight - Theme.spaceXS))
    root.powerMenuOpen = true
  }

  content: Component {
    Item {
      implicitWidth: 28
    implicitHeight: 22

    IconImage {
      id: archLogo
      anchors.centerIn: parent
      width: 22
      height: 22
      source: "file:///usr/share/pixmaps/archlinux-logo.svg"
      asynchronous: true
      layer.enabled: true
      layer.effect: MultiEffect {
        saturation: 0
        colorization: 1
        colorizationColor: Theme.primary
        brightness: 0.5
        contrast: 1
      }
    }
  }
  }

  PopupWindow {
    id: powerPopup
    anchor.window: root.barWindow
    anchor.rect.x: root.powerMenuX
    anchor.rect.y: root.powerMenuY
    visible: root.powerMenuOpen && !ScreenshotService.liveAnnotationActive
    grabFocus: true
    color: "transparent"
    surfaceFormat.opaque: false
    implicitWidth: Math.min(320,
      (root.parentScreen ? root.parentScreen.width : 320) - Theme.spaceL * 2)
    implicitHeight: powerMenuColumn.implicitHeight + Theme.spaceM * 2
    onVisibleChanged: {
      if (visible)
        Qt.callLater(powerMenuColumn.forceActiveFocus)
      else if (!ScreenshotService.liveAnnotationActive)
        root.powerMenuOpen = false
    }
  }

  PanelWindow {
    id: powerOverlay
    screen: root.parentScreen || Quickshell.screens[0]
    anchors {
      top: true
      left: true
    }
    margins {
      top: root.powerMenuY
      left: root.powerMenuX
    }
    visible: root.powerMenuOpen && ScreenshotService.liveAnnotationActive
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "myquickshell-power-menu"
    WlrLayershell.layer: ScreenshotService.liveAnnotationActive
      ? WlrLayer.Top : WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    implicitWidth: powerPopup.implicitWidth
    implicitHeight: powerPopup.implicitHeight
  }

  Rectangle {
    parent: ScreenshotService.liveAnnotationActive
      ? powerOverlay.contentItem : powerPopup.contentItem
      anchors.fill: parent
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.widgetBaseBackgroundColor, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outline, 0.35)

      Column {
        id: powerMenuColumn
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS
        focus: powerPopup.visible

        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            root.powerMenuOpen = false
            event.accepted = true
          }
        }

        Text {
          width: parent.width
          text: qsTr("Power")
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeMedium
          font.weight: Font.DemiBold
          horizontalAlignment: Text.AlignHCenter
        }

        Grid {
          id: powerMenuGrid
          width: parent.width
          columns: 2
          spacing: Theme.spaceS

          Repeater {
            model: [
              { label: qsTr("Lock"), action: "lock", icon: "lock" },
              { label: qsTr("Log out"), action: "logout", icon: "logout" },
              { label: qsTr("Suspend"), action: "suspend", icon: "bedtime" },
              { label: qsTr("Restart"), action: "reboot", icon: "restart_alt" },
              { label: qsTr("Power off"), action: "poweroff", icon: "power_settings_new" }
            ]

            delegate: Rectangle {
              required property var modelData
              width: (powerMenuGrid.width - powerMenuGrid.spacing) / 2
              height: Theme.spaceXL * 3
              radius: Theme.cornerRadius
              color: actionMouse.containsMouse
                ? Theme.withAlpha(Theme.primary, 0.18)
                : Theme.withAlpha(Theme.surfaceContainerHigh, 0.72)
              border.width: 1
              border.color: Theme.withAlpha(Theme.outline, 0.25)

              Column {
                anchors.centerIn: parent
                spacing: Theme.spaceXS

                DmsIcon {
                  anchors.horizontalCenter: parent.horizontalCenter
                  name: modelData.icon
                  size: Theme.spaceXL
                  color: modelData.action === "poweroff"
                    ? Theme.error : Theme.primary
                }

                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  text: modelData.label
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                }
              }

              MouseArea {
                id: actionMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (modelData.action === "lock") {
                    root.powerMenuOpen = false
                    LockScreenService.activate()
                  } else {
                    LockScreenService.powerAction(modelData.action)
                  }
                }
            }
          }
        }

        Text {
          width: parent.width
          visible: LockScreenService.powerActionPending
            || LockScreenService.powerActionMessage !== ""
          text: LockScreenService.powerActionPending
            ? qsTr("Please wait…") : LockScreenService.powerActionMessage
          color: LockScreenService.powerActionPending
            ? Theme.surfaceVariantText : Theme.error
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          wrapMode: Text.Wrap
          horizontalAlignment: Text.AlignHCenter
        }

        Connections {
          target: LockScreenService

          function onPowerActionPendingChanged() {
            if (!LockScreenService.powerActionPending
                && LockScreenService.powerActionMessage === "")
              root.powerMenuOpen = false
          }
        }
      }
    }
  }
}
