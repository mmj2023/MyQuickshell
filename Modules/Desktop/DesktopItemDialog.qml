import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Item {
  id: root

  Variants {
    model: Quickshell.screens

    delegate: Component {
      PanelWindow {
        id: itemDialogWindow
        required property var modelData

        screen: modelData
        visible: DesktopService.itemDialogOpen
          && DesktopService.itemDialogScreen === modelData
        anchors {
          top: true
          bottom: true
          left: true
          right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        surfaceFormat.opaque: false
        WlrLayershell.namespace: "myquickshell-desktop-item-dialog"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible
          && (DesktopService.itemDialogMode === "rename"
            || DesktopService.itemDialogMode === "delete"
            || DesktopService.itemDialogMode === "icon-size")
          ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        onVisibleChanged: itemDialogWindow.focusRenameInput()

        function focusRenameInput() {
          if (!itemDialogWindow.visible
              || (DesktopService.itemDialogMode !== "rename"
                && DesktopService.itemDialogMode !== "icon-size"))
            return
          Qt.callLater(function() {
            renameInput.text = DesktopService.itemDialogValue
            renameInput.forceActiveFocus()
            renameInput.selectAll()
          })
        }

        function submitTextInput(value) {
          if (DesktopService.itemDialogMode === "rename")
            DesktopService.submitRename(value)
          else if (DesktopService.itemDialogMode === "icon-size")
            DesktopService.submitIconSize(value)
        }

        Connections {
          target: DesktopService
          function onItemDialogOpenChanged() {
            itemDialogWindow.focusRenameInput()
          }
          function onItemDialogModeChanged() {
            itemDialogWindow.focusRenameInput()
          }
        }

        Item {
          id: dialogContent
          anchors.fill: parent
          focus: itemDialogWindow.visible
            && (DesktopService.itemDialogMode === "rename"
              || DesktopService.itemDialogMode === "delete"
              || DesktopService.itemDialogMode === "icon-size")

          Keys.onEscapePressed: DesktopService.closeItemDialog()
          Keys.onReturnPressed: {
            if (DesktopService.itemDialogMode === "delete")
              DesktopService.deleteSelectionPermanently()
            else
              itemDialogWindow.submitTextInput(renameInput.text)
          }

          Rectangle {
            anchors.fill: parent
            color: Theme.withAlpha(Theme.scrim, 0.48)

            MouseArea {
              anchors.fill: parent
              onClicked: DesktopService.closeItemDialog()
            }
          }

          Rectangle {
            id: dialogCard
            anchors.centerIn: parent
            width: Math.min(
              Theme.spaceXL * 24, dialogContent.width - Theme.spaceXL * 2
            )
            height: DesktopService.itemDialogMode === "properties"
              ? Math.min(
                Theme.spaceXL * 20,
                dialogContent.height - Theme.spaceXL * 2
              ) : Theme.spaceXL * 11
            radius: Theme.cornerRadius
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Theme.withAlpha(Theme.outlineVariant, 0.8)

            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.LeftButton | Qt.RightButton
            }

            Column {
              anchors.fill: parent
              anchors.margins: Theme.spaceL
              spacing: Theme.spaceM

              Text {
                width: parent.width
                text: DesktopService.itemDialogMode === "rename"
                  ? qsTr("Rename")
                  : DesktopService.itemDialogMode === "icon-size"
                    ? qsTr("Desktop Icon Size")
                  : DesktopService.itemDialogMode === "delete"
                    ? qsTr("Delete Permanently")
                    : qsTr("Properties")
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                elide: Text.ElideRight
              }

              Text {
                visible: DesktopService.itemDialogMode === "rename"
                width: parent.width
                text: DesktopService.itemDialogPath
                color: Theme.surfaceVariantText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideMiddle
              }

              Text {
                visible: DesktopService.itemDialogMode === "icon-size"
                width: parent.width
                text: qsTr("Enter an icon size in pixels (%1-%2).")
                  .arg(DesktopService.minimumIconSize)
                  .arg(DesktopService.maximumIconSize)
                color: Theme.surfaceVariantText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
              }

              Rectangle {
                visible: DesktopService.itemDialogMode === "rename"
                  || DesktopService.itemDialogMode === "icon-size"
                width: parent.width
                height: Theme.spaceXL * 2
                radius: Theme.hoverRadius
                color: Theme.surfaceContainerHigh
                border.width: 1
                border.color: Theme.outlineVariant

                TextInput {
                  id: renameInput
                  anchors.fill: parent
                  anchors.margins: Theme.spaceS
                  text: DesktopService.itemDialogValue
                  color: Theme.surfaceText
                  selectionColor: Theme.primary
                  selectedTextColor: Theme.primaryText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  verticalAlignment: TextInput.AlignVCenter
                  selectByMouse: true
                  inputMethodHints: DesktopService.itemDialogMode === "icon-size"
                    ? Qt.ImhDigitsOnly : Qt.ImhNone
                  onAccepted: itemDialogWindow.submitTextInput(text)
                  Keys.onEscapePressed: DesktopService.closeItemDialog()
                }
              }

              Text {
                visible: DesktopService.itemDialogMode === "delete"
                width: parent.width
                text: qsTr("This action cannot be undone. Delete %1?")
                  .arg(DesktopService.itemDialogPath)
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
              }

              Text {
                visible: DesktopService.itemDialogMode === "properties"
                width: parent.width
                text: DesktopService.itemDialogPath
                color: Theme.surfaceVariantText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
              }

              Flickable {
                id: propertiesScroller
                visible: DesktopService.itemDialogMode === "properties"
                width: parent.width
                height: Theme.spaceXL * 10
                contentWidth: width
                contentHeight: propertiesText.implicitHeight
                clip: true

                Text {
                  id: propertiesText
                  width: propertiesScroller.width
                  text: DesktopService.itemDialogInfo
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  wrapMode: Text.Wrap
                }
              }

              Text {
                visible: DesktopService.itemDialogError !== ""
                width: parent.width
                text: DesktopService.itemDialogError
                color: Theme.error
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
              }

              Item {
                width: 1
                height: Theme.spaceXS
              }

              Row {
                anchors.right: parent.right
                spacing: Theme.spaceS

                Repeater {
                  model: DesktopService.itemDialogMode === "rename"
                    || DesktopService.itemDialogMode === "icon-size"
                    ? [
                      { label: qsTr("Cancel"), action: "cancel" },
                      {
                        label: DesktopService.itemDialogMode === "rename"
                          ? qsTr("Rename") : qsTr("Apply"),
                        action: "submit"
                      }
                    ]
                    : DesktopService.itemDialogMode === "delete"
                      ? [
                        { label: qsTr("Cancel"), action: "cancel" },
                        { label: qsTr("Delete"), action: "delete" }
                      ]
                      : [{ label: qsTr("Close"), action: "cancel" }]

                  delegate: Item {
                    id: buttonDelegate
                    required property var modelData
                    width: dialogButton.implicitWidth + Theme.spaceM * 2
                    height: Theme.spaceXL * 2

                    Rectangle {
                      id: dialogButton
                      anchors.fill: parent
                      radius: Theme.hoverRadius
                      color: buttonMouse.containsMouse
                        ? Theme.withAlpha(
                          buttonDelegate.modelData.action === "delete"
                            ? Theme.error : Theme.primary, 0.85
                        )
                        : buttonDelegate.modelData.action === "delete"
                          ? Theme.withAlpha(Theme.error, 0.22)
                          : Theme.withAlpha(Theme.primary, 0.18)
                      implicitWidth: buttonLabel.implicitWidth
                      border.width: 1
                      border.color: buttonDelegate.modelData.action === "delete"
                        ? Theme.error : Theme.withAlpha(Theme.primary, 0.4)

                      Text {
                        id: buttonLabel
                        anchors.centerIn: parent
                        text: buttonDelegate.modelData.label
                        color: buttonDelegate.modelData.action === "delete"
                          ? Theme.error : Theme.surfaceText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                      }

                      MouseArea {
                        id: buttonMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                          if (buttonDelegate.modelData.action === "submit")
                            itemDialogWindow.submitTextInput(renameInput.text)
                          else if (buttonDelegate.modelData.action === "delete")
                            DesktopService.deleteSelectionPermanently()
                          else
                            DesktopService.closeItemDialog()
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
    }
  }
}
