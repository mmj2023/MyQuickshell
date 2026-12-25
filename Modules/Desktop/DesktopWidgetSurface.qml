import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Item {
  id: root

  required property var instanceData
  required property var screen

  readonly property var instance: instanceData && typeof instanceData === "object"
    ? instanceData : null
  readonly property var config: instance && instance.config
    && typeof instance.config === "object" ? instance.config : ({})
  readonly property var definition: instance
    ? DesktopWidgetRegistry.getWidget(instance.widgetType) : null
  readonly property bool clickThrough: config.clickThrough !== false
    && !(instance && instance.widgetType === "systemInfo"
      && config.interactiveTerminal === true)

  function normalizedValue(key, fallback) {
    const value = Number(config[key])
    return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : fallback
  }

  readonly property real widgetX: normalizedValue("x", 0.1) * width
  readonly property real widgetY: normalizedValue("y", 0.1) * height
  readonly property real widgetWidth: Math.min(width - widgetX,
    Math.max(definition && definition.minWidth ? definition.minWidth : Theme.spaceXL * 6,
      normalizedValue("width", 0.2) * width))
  readonly property real widgetHeight: Math.min(height - widgetY,
    Math.max(definition && definition.minHeight ? definition.minHeight : Theme.spaceXL * 4,
      normalizedValue("height", 0.2) * height))

  visible: definition !== null && instance.enabled !== false
  width: screen ? screen.width : 0
  height: screen ? screen.height : 0

  PanelWindow {
    id: widgetWindow
    screen: root.screen
    visible: root.visible && !DesktopWidgetRegistry.editing
    color: "transparent"
    surfaceFormat.opaque: false
    exclusionMode: ExclusionMode.Ignore

    anchors {
      left: true
      top: true
    }

    implicitWidth: root.widgetWidth
    implicitHeight: root.widgetHeight

    WlrLayershell.namespace: "myquickshell-desktop-widget:"
      + (root.instance ? root.instance.id : "invalid")
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.margins {
      left: root.widgetX
      top: root.widgetY
    }
    WlrLayershell.keyboardFocus: !root.clickThrough
      && content.item && content.item.acceptsKeyboardFocus === true
      ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Region {
      id: emptyInputRegion
    }

    mask: root.clickThrough ? emptyInputRegion : null

    Loader {
      id: content
      anchors.fill: parent
      active: root.visible
      source: root.definition ? root.definition.component : ""
      onLoaded: {
        if (item && item.screen !== undefined)
          item.screen = root.screen
        if (item && item.instanceData !== undefined)
          item.instanceData = Qt.binding(() => root.instanceData)
      }
    }

    MouseArea {
      anchors.fill: parent
      enabled: !root.clickThrough
      acceptedButtons: Qt.RightButton
      onClicked: DesktopWidgetRegistry.editing = true
    }
  }
}
