import QtQuick
import Quickshell
import qs.Common
import qs.Services

Item {
  id: root

  required property var instanceData
  required property var screen
  required property bool editing
  required property var editorWindow

  readonly property var instance: instanceData && typeof instanceData === "object"
    ? instanceData : null
  readonly property var config: instance && instance.config
    && typeof instance.config === "object" ? instance.config : ({})
  readonly property var definition: instance
    ? DesktopWidgetRegistry.getWidget(instance.widgetType) : null
  readonly property real minWidth: Math.min(parent ? parent.width : 0,
    definition && definition.minWidth ? definition.minWidth : Theme.spaceXL * 6)
  readonly property real minHeight: Math.min(parent ? parent.height : 0,
    definition && definition.minHeight ? definition.minHeight : Theme.spaceXL * 4)
  property real editX: 0
  property real editY: 0
  property real editWidth: 0
  property real editHeight: 0
  property bool contextMenuOpen: false
  property real contextMenuX: 0
  property real contextMenuY: 0

  readonly property var contextActions: [
    {
      label: qsTr("Run command now"),
      action: "run",
      visible: instance && instance.widgetType === "systemInfo"
    },
    {
      label: instance && instance.enabled === false ? qsTr("Show widget") : qsTr("Hide widget"),
      action: "toggle"
    },
    {
      label: config.clickThrough === false ? qsTr("Enable click-through") : qsTr("Enable input"),
      action: "input"
    },
    { label: qsTr("Remove widget"), action: "remove" },
    { label: qsTr("Finish editing"), action: "finish" }
  ].filter(item => item.visible !== false)

  function normalizedValue(key, fallback) {
    const value = Number(config[key])
    return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : fallback
  }

  function initializeEditGeometry() {
    if (!instance)
      return
    const availableWidth = parent && parent.width > 0 ? parent.width : 1
    const availableHeight = parent && parent.height > 0 ? parent.height : 1
    editX = normalizedValue("x", 0.1)
    editY = normalizedValue("y", 0.1)
    editWidth = Math.min(1, Math.max(minWidth / availableWidth,
      normalizedValue("width", 0.2)))
    editHeight = Math.min(1, Math.max(minHeight / availableHeight,
      normalizedValue("height", 0.2)))
  }

  function saveGeometry() {
    if (!instance)
      return
    DesktopWidgetRegistry.updateGeometry(instance.id, {
      x: editX,
      y: editY,
      width: editWidth,
      height: editHeight
    })
  }

  function openContextMenu(x, y) {
    DesktopWidgetRegistry.selectedInstanceId = instance ? instance.id : ""
    contextMenuX = root.x + x
    contextMenuY = root.y + y
    contextMenuOpen = true
  }

  function activateContextAction(action) {
    if (!instance)
      return
    contextMenuOpen = false
    if (action === "run") {
      if (widgetContent.item && typeof widgetContent.item.runCommand === "function")
        widgetContent.item.runCommand()
      else
        console.error("DesktopWidgetItem: this widget has no runCommand action")
    } else if (action === "toggle") {
      DesktopWidgetRegistry.setEnabled(instance.id, instance.enabled === false)
    } else if (action === "input") {
      DesktopWidgetRegistry.setClickThrough(instance.id, config.clickThrough === false)
    } else if (action === "remove") {
      DesktopWidgetRegistry.removeInstance(instance.id)
    } else if (action === "finish") {
      DesktopWidgetRegistry.editing = false
    }
  }

  function clampPosition(x, y) {
    editX = Math.max(0, Math.min(x, 1 - editWidth))
    editY = Math.max(0, Math.min(y, 1 - editHeight))
  }

  visible: definition !== null && (editing || instance.enabled !== false)
  opacity: instance && instance.enabled === false ? 0.48 : 1
  z: editing
    ? (instance && DesktopWidgetRegistry.selectedInstanceId === instance.id ? 2 : 1) : 0
  x: (editing ? editX : normalizedValue("x", 0.1)) * parent.width
  y: (editing ? editY : normalizedValue("y", 0.1)) * parent.height
  width: Math.min(parent.width, Math.max(minWidth,
    (editing ? editWidth : normalizedValue("width", 0.2)) * parent.width))
  height: Math.min(parent.height, Math.max(minHeight,
    (editing ? editHeight : normalizedValue("height", 0.2)) * parent.height))

  Component.onCompleted: {
    if (instance)
      initializeEditGeometry()
  }
  onEditingChanged: {
    if (editing) {
      if (instance)
        initializeEditGeometry()
    } else {
      contextMenuOpen = false
      DesktopWidgetRegistry.dragging = false
    }
  }

  Loader {
    id: widgetContent
    anchors.fill: parent
    active: !!root.instance && (root.instance.enabled !== false || root.editing)
    source: root.definition ? root.definition.component : ""
    onLoaded: {
      if (item && item.previewMode !== undefined)
        item.previewMode = true
      if (item && item.screen !== undefined)
        item.screen = root.screen
      if (item && item.instanceData !== undefined)
        item.instanceData = Qt.binding(() => root.instanceData)
    }
  }

  MouseArea {
    id: dragArea
    anchors.fill: parent
    enabled: root.editing
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    property point startPointer
    property real startX
    property real startY
    preventStealing: true

    onPressed: mouse => {
      if (mouse.button !== Qt.LeftButton)
        return
      if (!root.instance)
        return
      DesktopWidgetRegistry.selectedInstanceId = root.instance.id
      DesktopWidgetRegistry.dragging = true
      startPointer = mapToItem(root.parent, mouse.x, mouse.y)
      startX = root.editX
      startY = root.editY
    }

    onClicked: mouse => {
      if (mouse.button === Qt.RightButton)
        root.openContextMenu(mouse.x, mouse.y)
    }

    onPositionChanged: mouse => {
      if (!pressed || !root.parent || root.parent.width <= 0 || root.parent.height <= 0)
        return
      const current = mapToItem(root.parent, mouse.x, mouse.y)
      root.clampPosition(
        startX + (current.x - startPointer.x) / root.parent.width,
        startY + (current.y - startPointer.y) / root.parent.height
      )
    }

    onReleased: mouse => {
      if (mouse.button !== Qt.LeftButton)
        return
      DesktopWidgetRegistry.dragging = false
      root.saveGeometry()
    }
    onCanceled: DesktopWidgetRegistry.dragging = false
  }

  Rectangle {
    anchors.fill: parent
    visible: root.editing
    color: root.editing ? Theme.withAlpha(Theme.primary, 0.035) : "transparent"
    border.width: Theme.spaceXXS
    border.color: Theme.primary
    radius: Theme.cornerRadius
  }

  Rectangle {
    visible: root.editing
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    height: Theme.spaceXL * 2
    radius: Theme.cornerRadius
    color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.96)

    Row {
      anchors.fill: parent
      anchors.leftMargin: Theme.spaceS
      anchors.rightMargin: Theme.spaceXS
      spacing: Theme.spaceXS

      Text {
        width: Math.max(0, parent.width - Theme.spaceXL * 7)
        height: parent.height
        text: root.instance
          ? (root.instance.name || (root.definition ? root.definition.name : qsTr("Widget")))
          : qsTr("Widget")
        color: Theme.surfaceText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
      }

      Rectangle {
        width: Theme.spaceXL * 2
        height: Theme.spaceXL
        anchors.verticalCenter: parent.verticalCenter
        radius: Theme.hoverRadius
        color: Theme.withAlpha(Theme.primary, 0.18)
        Text {
          anchors.centerIn: parent
          text: root.instance && root.instance.enabled === false
            ? qsTr("Show") : qsTr("Hide")
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
        }
        MouseArea {
          anchors.fill: parent
          onClicked: DesktopWidgetRegistry.setEnabled(
            root.instance.id, root.instance.enabled === false
          )
        }
      }

      Rectangle {
        width: Theme.spaceXL * 2
        height: Theme.spaceXL
        anchors.verticalCenter: parent.verticalCenter
        radius: Theme.hoverRadius
        color: Theme.withAlpha(Theme.primary, 0.18)
        Text {
          anchors.centerIn: parent
          text: root.config.clickThrough === false ? qsTr("Input") : qsTr("Pass")
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
        }
        MouseArea {
          anchors.fill: parent
          onClicked: DesktopWidgetRegistry.setClickThrough(
            root.instance.id, root.config.clickThrough === false
          )
        }
      }

      Rectangle {
        width: Theme.spaceXL
        height: Theme.spaceXL
        anchors.verticalCenter: parent.verticalCenter
        radius: Theme.hoverRadius
        color: Theme.withAlpha(Theme.error, 0.18)
        Text {
          anchors.centerIn: parent
          text: "x"
          color: Theme.error
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeMedium
        }
        MouseArea {
          anchors.fill: parent
          onClicked: {
            if (root.instance)
              DesktopWidgetRegistry.removeInstance(root.instance.id)
          }
        }
      }
    }
  }

  Rectangle {
    visible: root.editing
    anchors.left: parent.left
    anchors.bottom: parent.bottom
    anchors.leftMargin: Theme.spaceXS
    anchors.bottomMargin: Theme.spaceXS
    width: geometryText.implicitWidth + Theme.spaceM
    height: geometryText.implicitHeight + Theme.spaceXS
    radius: Theme.hoverRadius
    color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.96)
    border.width: 1
    border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

    Text {
      id: geometryText
      anchors.centerIn: parent
      text: qsTr("x %1  y %2  %3 × %4")
        .arg(Math.round(root.x))
        .arg(Math.round(root.y))
        .arg(Math.round(root.width))
        .arg(Math.round(root.height))
      color: Theme.surfaceText
      font.family: Theme.monoFontFamily
      font.pixelSize: Theme.fontSizeSmall
    }
  }

  Rectangle {
    visible: root.editing
    width: Theme.spaceXL
    height: width
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    radius: Theme.hoverRadius
    color: Theme.primary

    MouseArea {
      id: resizeArea
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.SizeFDiagCursor
      property point startPointer
      property real startWidth
      property real startHeight
      preventStealing: true

      onPressed: mouse => {
        if (!root.parent || root.parent.width <= 0 || root.parent.height <= 0)
          return
        DesktopWidgetRegistry.selectedInstanceId = root.instance
          ? root.instance.id : ""
        DesktopWidgetRegistry.dragging = true
        startPointer = mapToItem(root.parent, mouse.x, mouse.y)
        startWidth = root.width
        startHeight = root.height
      }

      onPositionChanged: mouse => {
        if (!pressed || !root.parent
            || root.parent.width <= 0 || root.parent.height <= 0)
          return
        const current = mapToItem(root.parent, mouse.x, mouse.y)
        const nextWidth = Math.max(root.minWidth, startWidth
          + current.x - startPointer.x)
        const nextHeight = Math.max(root.minHeight, startHeight
          + current.y - startPointer.y)
        root.editWidth = Math.min(1 - root.editX, nextWidth / root.parent.width)
        root.editHeight = Math.min(1 - root.editY, nextHeight / root.parent.height)
      }

      onReleased: {
        DesktopWidgetRegistry.dragging = false
        root.saveGeometry()
      }
      onCanceled: DesktopWidgetRegistry.dragging = false

      Text {
        anchors.centerIn: parent
        text: "↘"
        color: Theme.primaryText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
      }
    }
  }

  PopupWindow {
    id: widgetContextMenu
    anchor.window: root.editorWindow
    anchor.rect.x: Math.max(Theme.spaceS, Math.min(
      root.editorWindow.width - implicitWidth - Theme.spaceS,
      root.contextMenuX
    ))
    anchor.rect.y: Math.max(Theme.spaceS, Math.min(
      root.editorWindow.height - implicitHeight - Theme.spaceS,
      root.contextMenuY
    ))
    visible: root.contextMenuOpen && root.editing
    grabFocus: true
    color: "transparent"
    surfaceFormat.opaque: false
    implicitWidth: Theme.spaceXL * 11
    implicitHeight: contextMenuColumn.implicitHeight + Theme.spaceS * 2

    Rectangle {
      anchors.fill: parent
      radius: Theme.cornerRadius
      color: Theme.surfaceContainer
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      Column {
        id: contextMenuColumn
        anchors.fill: parent
        anchors.margins: Theme.spaceS
        spacing: Theme.spaceXS

        Repeater {
          model: root.contextActions

          delegate: Item {
            required property var modelData
            width: contextMenuColumn.width
            height: Theme.spaceXL + Theme.spaceS

            Rectangle {
              anchors.fill: parent
              radius: Theme.hoverRadius
              color: optionMouse.containsMouse
                ? Theme.withAlpha(Theme.primary, 0.16) : "transparent"

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Theme.spaceS
                anchors.verticalCenter: parent.verticalCenter
                text: modelData.label
                color: modelData.action === "remove" ? Theme.error : Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }
            }

            MouseArea {
              id: optionMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.activateContextAction(modelData.action)
            }
          }
        }
      }
    }
  }
}
