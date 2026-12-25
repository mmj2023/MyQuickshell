pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property string shellDir: Quickshell.shellDir
  readonly property string runtimeDirectory: {
    const runtime = Quickshell.env("XDG_RUNTIME_DIR")
    if (runtime)
      return runtime + "/myquickshell"
    return (Quickshell.env("HOME") || "") + "/.cache/myquickshell/runtime"
  }
  readonly property string socketPath: runtimeDirectory + "/terminal.sock"
  readonly property string runtimeScript:
    shellDir + "/Services/TerminalSessionRuntime.py"
  property bool ready: false
  property string errorText: ""

  signal workspaceCreated(string requestKey, var workspace)
  signal workspaceCreationFailed(string requestKey, string error)
  signal workspaceSplitRatioUpdated(string workspaceId, real ratio)
  signal workspaceSplitRatioUpdateFailed(string workspaceId, string error)

  function ensureRuntime() {
    root.errorText = ""
    ensureProcess.running = true
  }

  function createInteractiveWorkspace(
      requestKey, name, cwd, command, paneDimensions) {
    if (!root.ready || workspaceProcess.running || !requestKey
        || !Array.isArray(command) || command.length === 0
        || !Array.isArray(paneDimensions) || paneDimensions.length !== 2)
      return false

    const home = Quickshell.env("HOME") || "/"
    const shell = Quickshell.env("SHELL") || "/bin/sh"
    const shellName = shell.split("/").pop()
    let shellCommand = [shell, "-i"]
    const shellEnvironment = {
      TERM: "xterm-ghostty",
      COLORTERM: "truecolor",
      TERM_PROGRAM: "ghostty"
    }
    if (shellName === "bash") {
      shellCommand = [shell, "--login", "-i"]
      shellEnvironment.HISTFILE = home + "/.bash_history"
    } else if (shellName === "zsh") {
      shellCommand = [shell, "-l"]
    } else if (shellName === "fish") {
      shellCommand = [shell, "--login"]
    }

    const definition = {
      key: "system-info:" + requestKey,
      name: name,
      cwd: cwd,
      layout: { type: "split", axis: "y", ratio: 0.68 },
      panes: [
        {
          role: "system-info",
          name: name + " (Fastfetch)",
          command: command,
          rows: paneDimensions[0].rows,
          columns: paneDimensions[0].columns,
          environment: {
            TERM: "xterm-ghostty",
            COLORTERM: "truecolor",
            TERM_PROGRAM: "ghostty"
          }
        },
        {
          role: "shell",
          name: name + " (Shell)",
          command: shellCommand,
          rows: paneDimensions[1].rows,
          columns: paneDimensions[1].columns,
          environment: shellEnvironment
        }
      ]
    }
    workspaceProcess.requestKey = requestKey
    workspaceProcess.command = [
      "python3",
      root.runtimeScript,
      "--socket",
      root.socketPath,
      "workspace-create",
      "--spec",
      JSON.stringify(definition)
    ]
    workspaceProcess.running = true
    return true
  }

  function updateWorkspaceSplitRatio(workspaceId, ratio) {
    const value = Number(ratio)
    if (!root.ready || workspaceLayoutProcess.running || !workspaceId
        || !Number.isFinite(value) || value < 0.1 || value > 0.9)
      return false

    workspaceLayoutProcess.workspaceId = String(workspaceId)
    workspaceLayoutProcess.command = [
      "python3",
      root.runtimeScript,
      "--socket",
      root.socketPath,
      "workspace-ratio",
      String(workspaceId),
      String(value)
    ]
    workspaceLayoutProcess.running = true
    return true
  }

  function stopRuntime() {
    stopProcess.running = true
  }

  Component.onCompleted: ensureRuntime()

  Process {
    id: ensureProcess
    command: ["python3", root.runtimeScript, "ensure"]
    onExited: function(exitCode) {
      root.ready = exitCode === 0
      if (exitCode !== 0)
        root.errorText = qsTr("Terminal session runtime could not start")
    }
  }

  Process {
    id: stopProcess
    command: ["python3", root.runtimeScript, "stop"]
  }

  Process {
    id: workspaceLayoutProcess
    property string workspaceId: ""
    command: []
    stdout: StdioCollector {
      id: workspaceLayoutOutput
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: workspaceLayoutError
      waitForEnd: true
    }
    onExited: function(exitCode) {
      const workspaceId = workspaceLayoutProcess.workspaceId
      workspaceLayoutProcess.workspaceId = ""
      if (exitCode !== 0) {
        const message = String(workspaceLayoutError.text || "").trim()
          || qsTr("Terminal workspace layout update failed")
        root.workspaceSplitRatioUpdateFailed(workspaceId, message)
        return
      }
      try {
        const workspace = JSON.parse(String(workspaceLayoutOutput.text || ""))
        if (String(workspace.id || "") !== workspaceId
            || !workspace.layout
            || !Number.isFinite(Number(workspace.layout.ratio))) {
          throw new Error("Runtime returned an invalid workspace layout")
        }
        root.workspaceSplitRatioUpdated(
          workspaceId, Number(workspace.layout.ratio))
      } catch (error) {
        root.workspaceSplitRatioUpdateFailed(workspaceId, String(error))
      }
    }
  }

  Process {
    id: workspaceProcess
    property string requestKey: ""
    command: []
    stdout: StdioCollector {
      id: workspaceOutput
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: workspaceError
      waitForEnd: true
    }
    onExited: function(exitCode) {
      const requestKey = workspaceProcess.requestKey
      workspaceProcess.requestKey = ""
      if (exitCode !== 0) {
        const message = String(workspaceError.text || "").trim()
          || qsTr("Terminal workspace creation failed")
        root.workspaceCreationFailed(requestKey, message)
        return
      }
      try {
        const workspace = JSON.parse(String(workspaceOutput.text || ""))
        root.workspaceCreated(requestKey, workspace)
      } catch (error) {
        const message = qsTr("Terminal runtime returned invalid workspace data: %1")
          .arg(String(error))
        root.workspaceCreationFailed(requestKey, message)
      }
    }
  }
}
