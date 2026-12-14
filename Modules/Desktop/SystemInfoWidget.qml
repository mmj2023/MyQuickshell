import QtQuick
import qs.Common
import qs.Services
import "AnsiTerminal.js" as AnsiTerminal

Item {
  id: root

  property var instanceData: null
  property var screen: null
  property bool previewMode: false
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
        : (commandOutput.errorOutput ? "" : qsTr("Command returned no output")))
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
    commandOutput.run(true)
  }

  DesktopWidgetCommandService {
    id: commandOutput
    enabled: !!root.instanceData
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
    color: Theme.withAlpha(root.terminalBackground, 0.82)
    border.width: 1
    border.color: Theme.withAlpha(Theme.outlineVariant, 0.68)
  }

  Column {
    anchors.fill: parent
    anchors.margins: Theme.spaceM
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
        text: commandOutput.commandRunning ? qsTr("Running")
          : (commandOutput.commandFailed
            ? qsTr("Command failed")
            : qsTr("Runs %1 / %2").arg(commandOutput.runsStarted)
              .arg(root.maxRuns === 0 ? qsTr("unlimited") : String(root.maxRuns)))
        color: commandOutput.commandFailed ? Theme.error : Theme.widgetInactiveIconColor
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

    Flickable {
      id: outputView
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
