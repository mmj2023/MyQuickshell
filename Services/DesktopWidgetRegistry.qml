pragma Singleton
import QtQuick
import Quickshell
import qs.Common

Singleton {
  id: root

  property var registeredWidgets: ({})
  property bool editing: false
  property string selectedInstanceId: ""
  property bool dragging: false
  property var terminalStates: ({})

  Component.onCompleted: {
    registerWidget({
      id: "clock",
      name: qsTr("Clock"),
      description: qsTr("Analog clock and date"),
      component: Qt.resolvedUrl("../Modules/Desktop/ClockWidget.qml"),
      minWidth: Theme.spaceXL * 6,
      minHeight: Theme.spaceXL * 8,
      defaultConfig: { x: 0.18, y: 0.14, width: 0.19, height: 0.32, clickThrough: true }
    })
    registerWidget({
      id: "systemInfo",
      name: qsTr("System Info"),
      description: qsTr("Run a terminal command and display its output"),
      component: Qt.resolvedUrl("../Modules/Desktop/SystemInfoWidget.qml"),
      minWidth: Theme.spaceXL * 16,
      minHeight: Theme.spaceXL * 10,
      defaultConfig: {
        x: 0.20, y: 0.50, width: 0.76, height: 0.48,
        clickThrough: true, command: "fastfetch",
        intervalSeconds: 60, maxRuns: 0, showHeader: true,
        interactiveTerminal: true, terminalOpacity: 0.85,
        dynamicFontSize: true
      }
    })
  }

  function registerWidget(definition) {
    if (!definition || !definition.id || !definition.component) {
      console.warn("DesktopWidgetRegistry: widget requires an id and component")
      return false
    }
    const next = Object.assign({}, registeredWidgets)
    next[definition.id] = definition
    registeredWidgets = next
    return true
  }

  function getWidget(widgetType) {
    return registeredWidgets[widgetType] || null
  }

  function createInstance(widgetType) {
    const definition = getWidget(widgetType)
    if (!definition)
      return null
    const instances = SettingsData.desktopWidgetInstances || []
    const config = JSON.parse(JSON.stringify(definition.defaultConfig || {}))
    const offset = (instances.length % 5) * 0.035
    config.x = Math.min(1 - config.width, config.x + offset)
    config.y = Math.min(1 - config.height, config.y + offset)
    return SettingsData.createDesktopWidgetInstance(widgetType, definition.name, config)
  }

  function updateGeometry(instanceId, geometry) {
    SettingsData.updateDesktopWidgetInstanceConfig(instanceId, geometry)
  }

  function updateConfig(instanceId, updates) {
    SettingsData.updateDesktopWidgetInstanceConfig(instanceId, updates)
  }

  function setEnabled(instanceId, enabled) {
    SettingsData.updateDesktopWidgetInstance(instanceId, { enabled: enabled })
  }

  function setClickThrough(instanceId, clickThrough) {
    SettingsData.updateDesktopWidgetInstanceConfig(instanceId, {
      clickThrough: clickThrough
    })
  }

  function removeInstance(instanceId) {
    const next = Object.assign({}, terminalStates)
    delete next[instanceId]
    terminalStates = next
    SettingsData.removeDesktopWidgetInstance(instanceId)
  }

  function terminalState(instanceId, command) {
    const state = terminalStates[instanceId]
    return state && state.command === command
      ? state
      : { command: command, runs: 0, running: false, output: "", errorOutput: "", failed: false }
  }

  function startTerminalRun(instanceId, command, maxRuns) {
    if (!instanceId || !command)
      return false
    const current = terminalState(instanceId, command)
    if (current.running || (maxRuns > 0 && current.runs >= maxRuns))
      return false
    const next = Object.assign({}, terminalStates)
    next[instanceId] = {
      command: command,
      runs: current.runs + 1,
      running: true,
      output: current.output,
      errorOutput: "",
      failed: false
    }
    terminalStates = next
    return true
  }

  function finishTerminalRun(instanceId, command, output, errorOutput, failed) {
    const current = terminalStates[instanceId]
    if (!current || current.command !== command || !current.running)
      return
    const next = Object.assign({}, terminalStates)
    next[instanceId] = Object.assign({}, current, {
      running: false,
      output: output || "",
      errorOutput: errorOutput || "",
      failed: failed === true
    })
    terminalStates = next
  }

  function cancelTerminalRun(instanceId, command) {
    const current = terminalStates[instanceId]
    if (!current || current.command !== command || !current.running)
      return
    const next = Object.assign({}, terminalStates)
    next[instanceId] = Object.assign({}, current, {
      runs: Math.max(0, current.runs - 1),
      running: false
    })
    terminalStates = next
  }

  function failTerminalRun(instanceId, command, errorOutput) {
    const next = Object.assign({}, terminalStates)
    const current = terminalState(instanceId, command)
    next[instanceId] = Object.assign({}, current, {
      running: false,
      errorOutput: errorOutput || "No command configured",
      failed: true
    })
    terminalStates = next
  }
}
