import QtQuick
import Quickshell.Io
import qs.Services

Item {
  id: root

  required property string instanceId
  required property string commandText
  required property int intervalSeconds
  required property int maxRuns
  property int terminalColumns: 100
  property bool previewMode: false
  property string activeCommand: ""
  property bool rerunPending: false
  property bool initialized: false
  readonly property var runState: DesktopWidgetRegistry.terminalState(
    instanceId, commandText.trim())
  readonly property string output: runState.output || ""
  readonly property string errorOutput: runState.errorOutput || ""
  readonly property bool commandRunning: runState.running === true
  readonly property bool commandFailed: runState.failed === true
  readonly property int runsStarted: runState.runs || 0

  function run(force) {
    if (!enabled || (previewMode && force !== true) || process.running)
      return

    const command = commandText.trim()
    if (!command) {
      DesktopWidgetRegistry.failTerminalRun(instanceId, command, "No command configured")
      return
    }

    if (!DesktopWidgetRegistry.startTerminalRun(instanceId, command, maxRuns))
      return

    activeCommand = command
    process.running = true
  }

  onCommandTextChanged: {
    if (!initialized)
      return
    if (process.running) {
      if (activeCommand !== commandText.trim())
        rerunPending = true
    } else if (enabled && !previewMode) {
      startTimer.restart()
    }
  }
  onTerminalColumnsChanged: {
    if (!initialized)
      return
    if (process.running)
      rerunPending = true
    else if (enabled && !previewMode)
      startTimer.restart()
  }
  onEnabledChanged: {
    if (enabled && initialized && !previewMode)
      startTimer.restart()
    else if (!enabled && process.running) {
      process.running = false
      DesktopWidgetRegistry.cancelTerminalRun(instanceId, activeCommand)
    }
  }
  onPreviewModeChanged: {
    if (!previewMode && enabled && initialized)
      startTimer.restart()
  }

  Component.onCompleted: {
    initialized = true
    if (enabled && !previewMode)
      startTimer.start()
  }
  Component.onDestruction: {
    if (process.running)
      DesktopWidgetRegistry.cancelTerminalRun(instanceId, activeCommand)
  }

  Process {
    id: process
    command: [
      "script", "--quiet", "--return", "--flush", "--command",
      "unset KITTY_INSTALLATION_DIR KITTY_LISTEN_ON KITTY_PID KITTY_PUBLIC_KEY KITTY_WINDOW_ID; "
        + "unset TERM_PROGRAM_VERSION; "
        + "export TERM=xterm-256color COLORTERM=truecolor TERM_PROGRAM=MyQuickshell; "
        + "stty cols " + root.terminalColumns + " rows 40; " + root.activeCommand,
      "/dev/null"
    ]
    stdout: StdioCollector {
      id: stdoutCollector
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: stderrCollector
      waitForEnd: true
    }
    onExited: function(exitCode) {
      const output = String(stdoutCollector.text || "").replace(/\s+$/, "")
      const stderr = String(stderrCollector.text || "").trim()
      const errorOutput = exitCode === 0
        ? stderr
        : (stderr || "Command failed with exit code " + exitCode)
      DesktopWidgetRegistry.finishTerminalRun(
        root.instanceId, root.activeCommand, output, errorOutput, exitCode !== 0)
      if (root.rerunPending)
        startTimer.restart()
    }
  }

  Timer {
    id: startTimer
    interval: 1
    repeat: false
    onTriggered: {
      root.rerunPending = false
      root.run(false)
    }
  }

  Timer {
    interval: Math.max(1, root.intervalSeconds) * 1000
    running: root.enabled && !root.previewMode && root.commandText.trim() !== ""
      && (root.maxRuns === 0 || root.runsStarted < root.maxRuns)
    repeat: true
    onTriggered: root.run(false)
  }
}
