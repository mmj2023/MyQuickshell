import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "AnsiTerminal.js" as AnsiTerminal

Item {
  id: root

  property var instanceData: null
  property var screen: null
  property bool previewMode: false
  property var terminalWorkspace: null
  property bool workspaceRequestStarted: false
  property string terminalWorkspaceError: ""
  readonly property bool acceptsKeyboardFocus:
    root.interactiveTerminal && !root.previewMode
  readonly property bool showHeader: !instanceData || !instanceData.config
    || instanceData.config.showHeader !== false
  readonly property bool interactiveTerminal: instanceData && instanceData.config
    ? instanceData.config.interactiveTerminal === true : false
  readonly property bool dynamicFontSize: instanceData && instanceData.config
    ? instanceData.config.dynamicFontSize !== false : true
  readonly property string commandText: String(instanceData && instanceData.config
    ? (instanceData.config.command || "fastfetch") : "fastfetch")
  readonly property int intervalSeconds: {
    const value = Number(instanceData && instanceData.config
      ? instanceData.config.intervalSeconds : 60)
    return Number.isFinite(value) ? Math.max(1, Math.min(86400, Math.floor(value))) : 60
  }
  readonly property int maxRuns: {
    const value = Number(instanceData && instanceData.config
      ? instanceData.config.maxRuns : 0)
    return Number.isFinite(value) ? Math.max(0, Math.min(1000000, Math.floor(value))) : 0
  }
  readonly property real terminalOpacity: {
    const value = Number(instanceData && instanceData.config
      ? instanceData.config.terminalOpacity : 0.85)
    return Number.isFinite(value) ? Math.max(0, Math.min(1, value)) : 0.85
  }
  readonly property int terminalColumns: Math.max(20, Math.min(300, Math.floor(
    Math.max(0, width - Theme.spaceM * 2)
      / Math.max(1, terminalFontMetrics.averageCharacterWidth)
  )))
  readonly property var terminalPalette: DesktopWidgetTerminalTheme.loaded
    ? DesktopWidgetTerminalTheme.palette : [
      Theme.surfaceContainer.toString(), Theme.error.toString(),
      Theme.success.toString(), Theme.warning.toString(),
      Theme.primary.toString(), Theme.tertiary.toString(),
      Theme.secondary.toString(), Theme.surfaceText.toString(),
      Theme.outlineVariant.toString(),
      Theme.blend(Theme.error, Theme.surfaceText, 0.28).toString(),
      Theme.blend(Theme.success, Theme.surfaceText, 0.28).toString(),
      Theme.blend(Theme.warning, Theme.surfaceText, 0.28).toString(),
      Theme.blend(Theme.primary, Theme.surfaceText, 0.28).toString(),
      Theme.blend(Theme.tertiary, Theme.surfaceText, 0.28).toString(),
      Theme.blend(Theme.secondary, Theme.surfaceText, 0.28).toString(),
      Theme.surfaceText.toString()
    ]
  readonly property color terminalForeground: DesktopWidgetTerminalTheme.loaded
    ? DesktopWidgetTerminalTheme.foreground : Theme.surfaceText
  readonly property color terminalBackground: DesktopWidgetTerminalTheme.loaded
    ? DesktopWidgetTerminalTheme.background : Theme.surfaceContainer
  readonly property string displayOutput: {
    let text = commandOutput.output
      || (commandOutput.commandRunning ? qsTr("Running command…")
        : (commandOutput.errorOutput ? ""
          : (root.previewMode && root.interactiveTerminal
            ? qsTr("Interactive terminal is available on the live widget.")
            : qsTr("Command returned no output"))))
    if (commandOutput.errorOutput)
      text += (text ? "\n\n" : "") + (commandOutput.commandFailed ? "Error: " : "stderr: ")
        + commandOutput.errorOutput
    return text
  }
  readonly property var parsedRows: AnsiTerminal.parseOutput(displayOutput,
    terminalColumns, terminalPalette,
    commandOutput.commandFailed && !commandOutput.output ? Theme.error.toString() : "",
    terminalForeground.toString(), terminalBackground.toString())

  function runCommand() {
    if (root.interactiveTerminal && !root.previewMode)
      root.startInteractiveSession()
    else
      commandOutput.run(true)
  }

  function startInteractiveSession() {
    if (root.previewMode || !root.interactiveTerminal
        || !TerminalSessionService.ready)
      return
    const pane = interactivePaneLoader.item
    if (!pane || pane.width <= 0 || pane.height <= 0
        || root.workspaceRequestStarted || root.terminalWorkspace)
      return
    const topCellWidth = Math.max(1, pane.topCellWidth)
    const topCellHeight = Math.max(1, pane.topCellHeight)
    const bottomCellWidth = Math.max(1, pane.bottomCellWidth)
    const bottomCellHeight = Math.max(1, pane.bottomCellHeight)
    const terminalWidth = Math.max(1, pane.width - 2)
    const totalHeight = Math.max(1, pane.height - 1)
    const topHeight = totalHeight * pane.splitRatio
    const paneDimensions = [
      {
        columns: Math.max(1, Math.min(500,
          Math.floor(terminalWidth / topCellWidth))),
        rows: Math.max(1, Math.min(500,
          Math.floor(Math.max(1, topHeight - 2) / topCellHeight)))
      },
      {
        columns: Math.max(1, Math.min(500,
          Math.floor(terminalWidth / bottomCellWidth))),
        rows: Math.max(1, Math.min(500,
          Math.floor(Math.max(1, totalHeight - topHeight - 2) / bottomCellHeight)))
      }
    ]
    if (TerminalSessionService.createInteractiveWorkspace(
      String(root.instanceData && root.instanceData.id || "system-info"),
      "System Info",
      Quickshell.env("HOME") || "/",
      [
        "/bin/sh",
        "-c",
        "export TERM=xterm-256color COLORTERM=truecolor TERM_PROGRAM=MyQuickshell; "
          + "exec " + root.commandText
      ],
      paneDimensions
    ))
      root.workspaceRequestStarted = true
  }

  onDynamicFontSizeChanged: {
    if (interactivePaneLoader.item) {
      interactivePaneLoader.item.dynamicFontSize = dynamicFontSize
      Qt.callLater(root.startInteractiveSession)
    }
  }

  onTerminalOpacityChanged: {
    if (interactivePaneLoader.item)
      interactivePaneLoader.item.backgroundOpacity = terminalOpacity
  }

  DesktopWidgetCommandService {
    id: commandOutput
    enabled: !!root.instanceData
      && (!root.interactiveTerminal || root.previewMode)
    previewMode: root.previewMode
    instanceId: root.instanceData ? String(root.instanceData.id || "") : ""
    commandText: root.commandText
    intervalSeconds: root.intervalSeconds
    maxRuns: root.maxRuns
    terminalColumns: root.terminalColumns
  }

  FontMetrics {
    id: terminalFontMetrics
    font.family: Theme.monoFontFamily
    font.pixelSize: Theme.fontSizeSmall
  }

  Rectangle {
    anchors.fill: parent
    radius: Theme.cornerRadius
    color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.7)
    border.width: 1
    border.color: Theme.withAlpha(Theme.outlineVariant, 0.5)
  }

  Column {
    anchors.fill: parent
    anchors.margins: Theme.spaceM
    spacing: Theme.spaceXS

    Column {
      width: parent.width
      visible: root.showHeader
      spacing: Theme.spaceXS

      Row {
        width: parent.width
        height: Theme.fontSizeMedium + Theme.spaceXS
        spacing: Theme.spaceXS

        Text {
          width: parent.width - statusText.implicitWidth - parent.spacing
          text: qsTr("System Info")
          color: Theme.primary
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeMedium
          font.bold: true
          elide: Text.ElideRight
        }

        Text {
          id: statusText
          text: {
            if (root.interactiveTerminal) {
              if (root.previewMode)
                return qsTr("Preview")
              if (interactivePaneLoader.status === Loader.Error)
                return qsTr("Native terminal unavailable")
              if (root.terminalWorkspaceError)
                return qsTr("Workspace failed")
              return interactivePaneLoader.item
                  && interactivePaneLoader.item.sessionAttached
                ? qsTr("Attached") : qsTr("Starting")
            }
            if (commandOutput.commandRunning)
              return qsTr("Running")
            if (commandOutput.commandFailed)
              return qsTr("Command failed")
            return qsTr("Runs %1 / %2").arg(commandOutput.runsStarted)
              .arg(root.maxRuns === 0 ? qsTr("unlimited") : String(root.maxRuns))
          }
          color: (root.interactiveTerminal
            ? interactivePaneLoader.status === Loader.Error
              || !!root.terminalWorkspaceError
            : commandOutput.commandFailed)
            ? Theme.error : Theme.widgetInactiveIconColor
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          elide: Text.ElideRight
        }
      }

      Text {
        width: parent.width
        text: "$ " + root.commandText
        color: Theme.secondary
        font.family: Theme.monoFontFamily
        font.pixelSize: Theme.fontSizeSmall
        elide: Text.ElideRight
      }

      Rectangle {
        width: parent.width
        height: 1
        color: Theme.withAlpha(Theme.outlineVariant, 0.68)
      }
    }

    Loader {
      id: interactivePaneLoader
      visible: root.interactiveTerminal && !root.previewMode
      width: parent.width
      height: Math.max(0, parent.height - y)
      active: root.interactiveTerminal && !root.previewMode
      source: Qt.resolvedUrl("InteractiveTerminalPane.qml")
      onLoaded: {
        item.dynamicFontSize = root.dynamicFontSize
        item.runtimeSocketPath = TerminalSessionService.ready
          ? TerminalSessionService.socketPath : ""
        item.backgroundColor = DesktopWidgetTerminalTheme.loaded
          ? DesktopWidgetTerminalTheme.background : root.terminalBackground
        item.foregroundColor = DesktopWidgetTerminalTheme.loaded
          ? DesktopWidgetTerminalTheme.foreground : root.terminalForeground
        item.colorPalette = DesktopWidgetTerminalTheme.loaded
          ? DesktopWidgetTerminalTheme.palette : root.terminalPalette
        item.backgroundOpacity = root.terminalOpacity
        item.workspace = root.terminalWorkspace
        if (TerminalSessionService.ready)
          Qt.callLater(root.startInteractiveSession)
      }
      onWidthChanged: root.startInteractiveSession()
      onHeightChanged: root.startInteractiveSession()
      onStatusChanged: {
        if (status === Loader.Error)
          console.warn("SystemInfoWidget: interactive terminal module failed to load")
      }
    }

    Connections {
      target: TerminalSessionService
      function onReadyChanged() {
        if (TerminalSessionService.ready) {
          if (interactivePaneLoader.item)
            interactivePaneLoader.item.runtimeSocketPath =
              TerminalSessionService.socketPath
          Qt.callLater(root.startInteractiveSession)
        }
      }
      function onWorkspaceCreated(requestKey, workspace) {
        if (requestKey !== String(root.instanceData && root.instanceData.id
            || "system-info"))
          return
        root.terminalWorkspaceError = ""
        root.terminalWorkspace = workspace
        if (interactivePaneLoader.item)
          interactivePaneLoader.item.workspace = workspace
      }
      function onWorkspaceCreationFailed(requestKey, error) {
        if (requestKey !== String(root.instanceData && root.instanceData.id
            || "system-info"))
          return
        root.workspaceRequestStarted = false
        root.terminalWorkspaceError = error
        console.warn("SystemInfoWidget:", error)
      }
    }

    Flickable {
      id: outputView
      visible: !root.interactiveTerminal || root.previewMode
      width: parent.width
      height: Math.max(0, parent.height - y)
      clip: true
      contentWidth: Math.max(width,
        root.terminalColumns * terminalFontMetrics.averageCharacterWidth)
      contentHeight: Math.max(height,
        root.parsedRows.length * terminalFontMetrics.height)
      boundsBehavior: Flickable.StopAtBounds

      Column {
        width: outputView.contentWidth
        height: root.parsedRows.length * terminalFontMetrics.height
        spacing: 0

        Repeater {
          model: root.parsedRows

          delegate: Row {
            required property var modelData
            width: parent.width
            height: terminalFontMetrics.height

            Repeater {
              model: modelData

              delegate: Item {
                required property var modelData
                width: terminalRunText.implicitWidth
                height: parent.height

                Rectangle {
                  anchors.fill: parent
                  visible: modelData.background !== ""
                  color: modelData.background || "transparent"
                }

                Text {
                  id: terminalRunText
                  width: implicitWidth
                  height: parent.height
                  text: modelData.text
                  textFormat: Text.PlainText
                  color: modelData.foreground || root.terminalForeground
                  font.family: Theme.monoFontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  font.bold: modelData.bold
                  font.italic: modelData.italic
                  font.underline: modelData.underline
                  verticalAlignment: Text.AlignVCenter
                  wrapMode: Text.NoWrap
                }
              }
            }
          }
        }
      }
    }
  }
}
