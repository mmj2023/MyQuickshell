import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Item {
  id: root

  PanelWindow {
    id: resultWindow

    screen: Quickshell.screens[0]
    anchors {
      bottom: true
      right: true
    }
    margins {
      bottom: Theme.spaceM
      right: Theme.spaceM
    }
    visible: ScreenshotService.screenshotResultPath !== ""
    focusable: false
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "myquickshell-screenshot-result"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    implicitWidth: Math.min(
      360, Math.max(1, (Quickshell.screens[0]
        ? Quickshell.screens[0].width : 360) - Theme.spaceL * 2)
    )
    implicitHeight: resultCard.implicitHeight

    Rectangle {
      id: resultCard
      width: resultWindow.width
      implicitHeight: resultColumn.implicitHeight + Theme.spaceM * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      Column {
        id: resultColumn
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS

        Text {
          width: parent.width
          text: {
            const path = ScreenshotService.screenshotResultPath
            return path.slice(path.lastIndexOf("/") + 1)
          }
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          elide: Text.ElideMiddle
        }

        Image {
          width: parent.width
          height: Math.min(200, Math.max(100, parent.width * 0.56))
          source: ScreenshotService.screenshotResultPath
            ? ScreenshotService.urlForPath(ScreenshotService.screenshotResultPath)
            : ""
          fillMode: Image.PreserveAspectFit
          asynchronous: true
          cache: false
          smooth: true
        }

        Row {
          spacing: Theme.spaceXS

          Repeater {
            model: [
              { label: qsTr("Open"), action: "open" },
              { label: qsTr("Copy"), action: "copy" },
              { label: qsTr("Folder"), action: "reveal" },
              { label: qsTr("Trash"), action: "trash" },
              { label: qsTr("Close"), action: "close" }
            ]

            delegate: Rectangle {
              id: resultActionButton
              required property var modelData
              width: resultActionLabel.implicitWidth + Theme.spaceM
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: resultActionMouse.containsMouse
                ? Theme.withAlpha(
                  modelData.action === "trash" ? Theme.error : Theme.primary,
                  0.2
                )
                : "transparent"

              Text {
                id: resultActionLabel
                anchors.centerIn: parent
                text: resultActionButton.modelData.label
                color: resultActionButton.modelData.action === "trash"
                  ? Theme.error : Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }

              MouseArea {
                id: resultActionMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: !ScreenshotService.screenshotResultActionPending
                onClicked: {
                  switch (resultActionButton.modelData.action) {
                  case "open":
                    ScreenshotService.openScreenshotResult()
                    break
                  case "copy":
                    ScreenshotService.copyScreenshotResult()
                    break
                  case "reveal":
                    ScreenshotService.revealScreenshotResult()
                    break
                  case "trash":
                    ScreenshotService.trashScreenshotResult()
                    break
                  default:
                    ScreenshotService.closeScreenshotResult()
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
