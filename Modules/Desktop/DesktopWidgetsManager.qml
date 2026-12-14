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
      Item {
        id: screenWidgets
        required property var modelData
        width: modelData.width
        height: modelData.height

        Repeater {
          model: ScriptModel {
            objectProp: "id"
            values: SettingsData.desktopWidgetInstances || []
          }
          delegate: Item {
            id: widgetDelegate
            required property var modelData
            required property int index
            readonly property var liveInstanceData: {
              const instances = SettingsData.desktopWidgetInstances || []
              const source = modelData
              const sourceId = source && typeof source === "object" ? source.id : source
              const match = instances.find(instance => String(instance.id) === String(sourceId))
              if (match)
                return match
              if (source && typeof source === "object")
                return source
              return instances[index] || null
            }
            width: screenWidgets.width
            height: screenWidgets.height

            DesktopWidgetSurface {
              anchors.fill: parent
              instanceData: widgetDelegate.liveInstanceData
              screen: screenWidgets.modelData
            }
          }
        }
      }
    }
  }

  Variants {
    model: Quickshell.screens
    delegate: Component {
      PanelWindow {
        id: editorPanel
        required property var modelData
        screen: modelData
        visible: DesktopWidgetRegistry.editing
        anchors {
          top: true
          bottom: true
          left: true
          right: true
        }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        surfaceFormat.opaque: false
        WlrLayershell.namespace: "myquickshell-desktop-widget-editor"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible
          ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        FocusScope {
          anchors.fill: parent
          focus: editorPanel.visible
          Keys.onEscapePressed: DesktopWidgetRegistry.editing = false
          Component.onCompleted: if (focus) forceActiveFocus()
          onVisibleChanged: if (visible) forceActiveFocus()

          Rectangle {
            visible: DesktopWidgetRegistry.dragging
            x: parent.width / 2
            width: Theme.spaceXXS
            height: parent.height
            color: Theme.withAlpha(Theme.primary, 0.28)
          }

          Rectangle {
            visible: DesktopWidgetRegistry.dragging
            y: parent.height / 2
            width: parent.width
            height: Theme.spaceXXS
            color: Theme.withAlpha(Theme.primary, 0.28)
          }

          Repeater {
            model: ScriptModel {
              objectProp: "id"
              values: SettingsData.desktopWidgetInstances || []
            }
            delegate: Item {
              id: widgetDelegate
              required property var modelData
              required property int index
              readonly property var liveInstanceData: {
                const instances = SettingsData.desktopWidgetInstances || []
                const source = modelData
                const sourceId = source && typeof source === "object" ? source.id : source
                const match = instances.find(instance =>
                  String(instance.id) === String(sourceId))
                if (match)
                  return match
                if (source && typeof source === "object")
                  return source
                return instances[index] || null
              }
              width: parent.width
              height: parent.height

              DesktopWidgetItem {
                instanceData: widgetDelegate.liveInstanceData
                screen: editorPanel.screen
                editing: true
                editorWindow: editorPanel
              }
            }
          }

          Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.spaceL
            width: editorControls.implicitWidth + Theme.spaceL * 2
            height: Theme.spaceXL * 2
            radius: Theme.cornerRadius
            color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.96)
            border.width: 1
            border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

            Row {
              id: editorControls
              anchors.centerIn: parent
              spacing: Theme.spaceS

              Repeater {
                model: [
                  { id: "clock", label: qsTr("Add clock") },
                  { id: "systemInfo", label: qsTr("Add system info") }
                ]

                Rectangle {
                  required property var modelData
                  width: addLabel.implicitWidth + Theme.spaceM * 2
                  height: Theme.spaceXL + Theme.spaceXS
                  anchors.verticalCenter: parent.verticalCenter
                  radius: Theme.hoverRadius
                  color: Theme.withAlpha(Theme.primary, 0.18)
                  Text {
                    id: addLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: Theme.surfaceText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                  }
                  MouseArea {
                    anchors.fill: parent
                    onClicked: DesktopWidgetRegistry.createInstance(modelData.id)
                  }
                }
              }

              Rectangle {
                width: doneLabel.implicitWidth + Theme.spaceM * 2
                height: Theme.spaceXL + Theme.spaceXS
                anchors.verticalCenter: parent.verticalCenter
                radius: Theme.hoverRadius
                color: Theme.primary
                Text {
                  id: doneLabel
                  anchors.centerIn: parent
                  text: qsTr("Done")
                  color: Theme.primaryText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                }
                MouseArea {
                  anchors.fill: parent
                  onClicked: DesktopWidgetRegistry.editing = false
                }
              }
            }
          }

          Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.spaceXL * 4
            text: qsTr("Drag widgets to move - drag the corner to resize - Esc to finish")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }
        }
      }
    }
  }
}
