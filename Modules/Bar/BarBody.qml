import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Modules.Bar.Widgets

// The bar's visual body: a transparent canvas laying out bar widgets into
// left / center / right groups, driven by the SettingsData widget lists.
// Widgets that have no component yet are skipped. Each widget id maps to an
// inline Component over the registered widget type. The bar surface wraps this
// and supplies the screen.
Item {
  id: root

  property QtObject screen: null
  property QtObject barWindow: null

  readonly property int spacing: typeof SettingsData !== "undefined" ? SettingsData.barSpacing : 0
  readonly property int innerPadding: typeof SettingsData !== "undefined" ? SettingsData.barInnerPadding : 0

  Component { id: launcherButtonComp; LauncherButton {} }
  Component { id: submapComp; SubmapWidget {} }
  Component { id: workspaceSwitcherComp; WorkspacesWidget {} }
  Component { id: runningAppsComp; RunningAppsWidget {} }
  Component { id: focusedWindowComp; FocusedWindowWidget {} }
  Component { id: playerComp; PlayerWidget {} }
  Component { id: clockComp; ClockWidget {} }
  Component { id: systemTrayComp; SystemTrayWidget {} }
  Component { id: notificationComp; NotificationWidget {} }
  Component { id: cpuUsageComp; CpuWidget {} }
  Component { id: cpuTemperatureComp; TemperatureWidget {} }
  Component { id: memUsageComp; RamWidget {} }
  Component { id: diskUsageComp; DiskWidget {} }
  Component { id: batteryComp; BatteryWidget {} }
  Component { id: settingsComp; SettingsWidget {} }
  Component { id: notepadComp; NotesWidget {} }
  Component { id: screenshotComp; ScreenshotWidget {} }

  function registryFor(id) {
    switch (id) {
    case "launcherButton": return launcherButtonComp
    case "submap": return submapComp
    case "workspaceSwitcher": return workspaceSwitcherComp
    case "runningApps": return runningAppsComp
    case "focusedWindow": return focusedWindowComp
    case "player": return playerComp
    case "clock": return clockComp
    case "systemTray": return systemTrayComp
    case "notificationButton": return notificationComp
    case "cpuUsage": return cpuUsageComp
    case "cpuTemperature": return cpuTemperatureComp
    case "memUsage": return memUsageComp
    case "diskUsage": return diskUsageComp
    case "battery": return batteryComp
    case "controlCenterButton": return settingsComp
    case "notepadButton": return notepadComp
    case "screenshotButton": return screenshotComp
    default: return null
    }
  }

  function hasEnabledWidget(id) {
    const lists = [SettingsData.barLeftWidgets, SettingsData.barCenterWidgets, SettingsData.barRightWidgets]
    for (let listIndex = 0; listIndex < lists.length; listIndex++) {
      const list = lists[listIndex] || []
      for (let widgetIndex = 0; widgetIndex < list.length; widgetIndex++) {
        const entry = list[widgetIndex]
        if (entry && entry.id === id && entry.enabled === true)
          return true
      }
    }
    return false
  }

  property var _created: []
  property var _systemTrayWidget: null

  function fillRow(list, hostRow) {
    if (!list) return
    const groupCpuMemory = root.hasEnabledWidget("cpuUsage") && root.hasEnabledWidget("memUsage")
    for (var i = 0; i < list.length; i++) {
      var entry = list[i]
      if (!entry || entry.enabled !== true) continue
      if (groupCpuMemory && entry.id === "memUsage") continue
      var comp = root.registryFor(entry.id)
      if (comp && comp.status === Component.Error) {
        console.error("MQBAR component error for", entry.id, ":", comp.errorString())
      }
      if (comp === null) { console.info("MQBAR skip (no comp):", entry.id); continue }
      var targetRow = entry.id === "player" ? playerRow : hostRow
      var initProps = {
        "screen": root.screen,
        "parentScreen": root.screen,
        "barWindow": root.barWindow
      }
      if (groupCpuMemory && entry.id === "cpuUsage")
        initProps["groupedMemory"] = true
      var obj = null
      if (entry.id === "systemTray" && root._systemTrayWidget) {
        obj = root._systemTrayWidget
        obj.parent = targetRow
        obj.screen = root.screen
        obj.parentScreen = root.screen
        obj.barWindow = root.barWindow
      } else {
        obj = comp.createObject(targetRow, initProps)
        if (obj && entry.id === "systemTray")
          root._systemTrayWidget = obj
      }
      if (obj) {
        if (entry.id === "focusedWindow") {
          const titleWidget = obj
          obj.maxWidth = Qt.binding(function() {
            return root.titleSpaceFor(titleWidget)
          })
        }
        root._created.push(obj)
        console.info("MQBAR created:", entry.id, "parent=", hostRow.objectName, "w=", obj.width, "h=", obj.height, "vis=", obj.visible)
      } else {
        console.error("MQBAR failed to create obj for:", entry.id)
      }
    }
  }

  function rebuild() {
    for (var i = 0; i < root._created.length; i++) {
      if (root._created[i] !== root._systemTrayWidget)
        root._created[i].destroy()
    }
    root._created = []
    if (!root.hasEnabledWidget("systemTray") && root._systemTrayWidget) {
      root._systemTrayWidget.destroy()
      root._systemTrayWidget = null
    }
    root.fillRow(SettingsData.barLeftWidgets, leftRow)
    root.fillRow(SettingsData.barCenterWidgets, centerRow)
    root.fillRow(SettingsData.barRightWidgets, rightRow)
    console.info("MQBAR done. leftRow children=", leftRow.data.length, "centerRow children=", centerRow.data.length, "rightRow children=", rightRow.data.length)
    console.info("MQBAR leftRow w=", leftRow.width, "centerRow w=", centerRow.width, "rightRow w=", rightRow.width)
  }

  function titleSpaceFor(titleWidget) {
    var usedWidth = 0
    var precedingWidgets = 0
    for (var i = 0; i < leftRow.children.length; i++) {
      var child = leftRow.children[i]
      if (child === titleWidget)
        break
      if (!child.visible)
        continue
      if (precedingWidgets > 0)
        usedWidth += root.spacing
      usedWidth += child.width
      precedingWidgets++
    }
    if (precedingWidgets > 0)
      usedWidth += root.spacing
    return Math.max(0, playerRow.x - root.spacing - leftRow.x - usedWidth)
  }

  Component.onCompleted: {
    root.rebuild()
  }

  Connections {
    target: SettingsData
    function onSettingsApplied() {
      root.rebuild()
    }
  }

  Row {
    id: leftRow
    anchors.left: parent.left
    anchors.leftMargin: Math.max(0, root.innerPadding)
    anchors.verticalCenter: parent.verticalCenter
    spacing: root.spacing
  }

  Row {
    id: centerRow
    x: Math.max(0, Math.min((root.width - width) / 2, rightRow.x - root.spacing - width))
    anchors.verticalCenter: parent.verticalCenter
    spacing: root.spacing
    visible: rightRow.x >= width + root.spacing
  }

  Row {
    id: playerRow
    anchors.right: centerRow.left
    anchors.rightMargin: root.spacing
    anchors.verticalCenter: parent.verticalCenter
    spacing: root.spacing
    visible: centerRow.visible
  }

  Row {
    id: rightRow
    anchors.right: parent.right
    anchors.rightMargin: Math.max(0, root.innerPadding)
    anchors.verticalCenter: parent.verticalCenter
    spacing: root.spacing
  }
}
