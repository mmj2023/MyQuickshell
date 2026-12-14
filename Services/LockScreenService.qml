pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Singleton {
  id: root

  property bool active: false
  property bool activationPending: false
  property bool authenticating: false
  property bool awaitingPamResponse: false
  property bool authError: false
  property string passwordBuffer: ""
  property var lockBackgroundFrames: ({})
  property bool passwordNvimAvailable: false
  property bool passwordNvimStarting: false
  property int passwordNvimCursor: 0
  property string passwordNvimMode: ""
  property string passwordNvimCommandType: ""
  property string passwordNvimCommandLine: ""
  property int passwordNvimCommandPosition: 0
  property string passwordNvimCommandMessage: ""
  property string passwordNvimRecordingRegister: ""
  property var passwordNvimCursors: []
  property var passwordNvimSelections: []
  property string passwordNvimError: ""
  property int _passwordNvimRequestId: 0
  property int _passwordNvimLastSnapshotId: 0
  property int _passwordNvimClearRequestId: 0
  property int _unlockSyncRequestId: 0
  property int _passwordNvimEnterRequestId: 0
  property int _pamResponseSyncRequestId: 0
  property bool _stoppingPasswordNvim: false
  property string statusMessage: ""
  property var pendingPowerCommand: []
  property bool powerActionPending: false
  property string powerActionMessage: ""

  signal lockBackgroundCaptureRequested()

  function clearPasswordNvimCommandLine() {
    root.passwordNvimCommandType = ""
    root.passwordNvimCommandLine = ""
    root.passwordNvimCommandPosition = 0
    root.passwordNvimCommandMessage = ""
  }

  function activate() {
    if (root.active || root.activationPending)
      return
    root.activationPending = true
    root.lockBackgroundFrames = ({})
    root.lockBackgroundCaptureRequested()
  }

  function activateWithBackgroundFrames(frames) {
    if (!root.activationPending || root.active)
      return
    root.activationPending = false
    root.lockBackgroundFrames = frames || ({})
    root.passwordBuffer = ""
    root.passwordNvimCursor = 0
    root.passwordNvimMode = ""
    root.clearPasswordNvimCommandLine()
    root.passwordNvimRecordingRegister = ""
    root.passwordNvimCursors = []
    root.passwordNvimSelections = []
    root.authError = false
    root.statusMessage = ""
    root.passwordNvimError = ""
    root.startPasswordNvimBackend()
    root.active = true
    root.authenticating = true
    root.awaitingPamResponse = false
    if (!pam.start()) {
      root.authenticating = false
      root.authError = true
      root.statusMessage = "Could not start PAM authentication."
    }
  }

  function failPasswordNvimBackend(message) {
    root.passwordNvimStarting = false
    root.passwordNvimAvailable = false
    root.passwordNvimMode = ""
    root.clearPasswordNvimCommandLine()
    root.passwordNvimRecordingRegister = ""
    root.passwordNvimCursors = []
    root.passwordNvimSelections = []
    root.passwordNvimError = String(message)
    root._unlockSyncRequestId = 0
    root._passwordNvimEnterRequestId = 0
    root._pamResponseSyncRequestId = 0
    if (passwordNvimBridge.running) {
      root._stoppingPasswordNvim = true
      passwordNvimBridge.running = false
    }
  }

  function startPasswordNvimBackend() {
    if (passwordNvimBridge.running)
      return
    root.passwordNvimAvailable = false
    root.passwordNvimStarting = true
    root._passwordNvimRequestId = 0
    root._passwordNvimLastSnapshotId = 0
    root._passwordNvimClearRequestId = 0
    root._unlockSyncRequestId = 0
    root._passwordNvimEnterRequestId = 0
    root._pamResponseSyncRequestId = 0
    passwordNvimBridge.running = true
  }

  function stopPasswordNvimBackend() {
    root.passwordNvimAvailable = false
    root.passwordNvimStarting = false
    root.passwordNvimMode = ""
    root.clearPasswordNvimCommandLine()
    root.passwordNvimRecordingRegister = ""
    root.passwordNvimCursors = []
    root.passwordNvimSelections = []
    root._unlockSyncRequestId = 0
    root._passwordNvimEnterRequestId = 0
    root._pamResponseSyncRequestId = 0
    if (passwordNvimBridge.running) {
      root._stoppingPasswordNvim = true
      passwordNvimBridge.running = false
    }
  }

  function sendPasswordNvimRequest(operation, values) {
    if (!passwordNvimBridge.running || !root.passwordNvimAvailable)
      return 0
    const request = Object.assign({
      id: ++root._passwordNvimRequestId,
      operation: operation
    }, values || {})
    passwordNvimBridge.write(JSON.stringify(request) + "\n")
    return request.id
  }

  function sendPasswordNvimInput(keys) {
    return sendPasswordNvimRequest("input", { keys: String(keys) }) !== 0
  }

  function setPasswordNvimCursor(column) {
    return sendPasswordNvimRequest("set_cursor", {
      column: Math.max(0, Number(column) || 0)
    }) !== 0
  }

  function handlePasswordNvimMessage(line) {
    let message
    try {
      message = JSON.parse(String(line))
    } catch (error) {
      console.warn("LockScreenService received invalid Neovim bridge output.")
      return
    }

    if (message.type === "ready") {
      root.passwordNvimStarting = false
      root.passwordNvimAvailable = true
      root.passwordNvimError = ""
      if (!sendPasswordNvimRequest("sync"))
        root.failPasswordNvimBackend(
          qsTr("Could not read the initial Neovim password state.")
        )
      return
    }
    if (message.type === "unavailable") {
      root.passwordNvimStarting = false
      root.passwordNvimAvailable = false
      root.passwordNvimMode = ""
      root.clearPasswordNvimCommandLine()
      root.passwordNvimRecordingRegister = ""
      root.passwordNvimCursors = []
      root.passwordNvimSelections = []
      root.passwordNvimError = String(message.message || "Neovim is unavailable.")
      console.info("LockScreenService: using built-in password input:",
        root.passwordNvimError)
      return
    }
    if (message.type === "error") {
      const errorMessage =
        String(message.message || "Neovim password input failed.")
      root.failPasswordNvimBackend(errorMessage)
      console.warn("LockScreenService Neovim bridge error:", errorMessage)
      return
    }
    if (message.type !== "snapshot")
      return

    if (!root.passwordNvimAvailable)
      return
    const requestId = Number(message.id) || 0
    if (requestId < root._passwordNvimLastSnapshotId
        || requestId < root._passwordNvimClearRequestId)
      return
    const text = String(message.text || "")
    if (text.includes("\n") || text.includes("\r")) {
      root.failPasswordNvimBackend(
        qsTr("Neovim returned invalid password input.")
      )
      console.error("LockScreenService: rejecting multiline Neovim password state.")
      return
    }
    root._passwordNvimLastSnapshotId = requestId
    root.passwordBuffer = text
    root.passwordNvimCursor = Math.max(0, Number(message.cursor) || 0)
    root.passwordNvimMode = String(message.mode || "")
    root.passwordNvimCommandType = String(message.command_type || "")
    root.passwordNvimCommandLine = String(message.command_line || "")
    root.passwordNvimCommandPosition =
      Math.max(0, Number(message.command_position) || 0)
    root.passwordNvimCommandMessage = String(message.command_message || "")
    root.passwordNvimRecordingRegister = String(message.recording_register || "")
    root.passwordNvimCursors = message.cursors || []
    root.passwordNvimSelections = message.selections || []
    if (text.length > 0 && root.authError) {
      root.authError = false
      root.statusMessage = ""
    }
    if (requestId === root._unlockSyncRequestId) {
      root._unlockSyncRequestId = 0
      root.continueUnlock()
    }
    if (requestId === root._passwordNvimEnterRequestId) {
      root._passwordNvimEnterRequestId = 0
      if (root.passwordNvimMode.startsWith("n")
          || root.passwordNvimMode.startsWith("i")) {
        root.continueUnlock()
      } else if (!root.sendPasswordNvimInput("<CR>")) {
        root.passwordNvimError =
          qsTr("Could not send Enter to the Neovim password buffer.")
      }
    }
    if (requestId === root._pamResponseSyncRequestId) {
      root._pamResponseSyncRequestId = 0
      root.submitPamResponse()
    }
  }

  function setPassword(value) {
    if (root.passwordNvimStarting || root.passwordNvimAvailable)
      return
    root.passwordBuffer = String(value || "")
    if (root.passwordBuffer.length > 0 && root.authError) {
      root.authError = false
      root.statusMessage = ""
    }
  }

  function tryUnlock() {
    if (!root.active)
      return

    if (root.passwordNvimAvailable) {
      if (root._unlockSyncRequestId)
        return
      root._unlockSyncRequestId = sendPasswordNvimRequest("sync")
      if (!root._unlockSyncRequestId)
        root.passwordNvimError = qsTr("Could not read the Neovim password buffer.")
      return
    }
    root.continueUnlock()
  }

  function handlePasswordNvimEnter() {
    if (!root.active || root.passwordNvimStarting)
      return
    if (!root.passwordNvimAvailable) {
      root.continueUnlock()
      return
    }
    if (root._passwordNvimEnterRequestId)
      return
    root._passwordNvimEnterRequestId = sendPasswordNvimRequest("sync")
    if (!root._passwordNvimEnterRequestId)
      root.passwordNvimError =
        qsTr("Could not read the Neovim password buffer.")
  }

  function continueUnlock() {
    if (!root.active || root.passwordBuffer.length === 0)
      return
    if (root.authenticating) {
      if (root.awaitingPamResponse)
        root.respondToPam()
      return
    }

    root.authError = false
    root.statusMessage = ""
    root.authenticating = true
    if (!pam.start()) {
      root.authenticating = false
      root.authError = true
      root.statusMessage = "Could not start PAM authentication."
    }
  }

  function respondToPam() {
    if (!pam.responseRequired || !root.awaitingPamResponse)
      return
    if (root.passwordNvimAvailable) {
      if (root._pamResponseSyncRequestId)
        return
      root._pamResponseSyncRequestId = sendPasswordNvimRequest("sync")
      if (!root._pamResponseSyncRequestId)
        root.passwordNvimError = qsTr("Could not read the Neovim password buffer.")
      return
    }
    root.submitPamResponse()
  }

  function submitPamResponse() {
    if (!pam.responseRequired || !root.awaitingPamResponse
        || root.passwordBuffer.length === 0)
      return
    pam.respond(root.passwordBuffer)
    root.passwordBuffer = ""
    root.clearPasswordNvimCommandLine()
    if (root.passwordNvimAvailable) {
      root._passwordNvimClearRequestId =
        sendPasswordNvimRequest("clear")
    }
    root.awaitingPamResponse = false
    root.statusMessage = "Authenticating…"
  }

  onActiveChanged: {
    if (!active) {
      root.passwordBuffer = ""
      root.passwordNvimCursor = 0
      root.lockBackgroundFrames = ({})
      root.stopPasswordNvimBackend()
    }
  }

  Process {
    id: passwordNvimBridge
    command: [
      "python3", "-u",
      Quickshell.shellDir + "/Services/NotesNvimBridge.py",
      "--lock-input"
    ]
    stdinEnabled: true

    stdout: SplitParser {
      onRead: data => root.handlePasswordNvimMessage(data)
    }
    stderr: SplitParser {
      onRead: data => console.warn("LockScreenService Neovim bridge:", String(data))
    }
    onExited: function(exitCode) {
      if (root._stoppingPasswordNvim) {
        root._stoppingPasswordNvim = false
        return
      }
      const wasStarting = root.passwordNvimStarting
      const wasAvailable = root.passwordNvimAvailable
      root.passwordNvimStarting = false
      root.passwordNvimAvailable = false
      root.passwordNvimMode = ""
      root.clearPasswordNvimCommandLine()
      root._unlockSyncRequestId = 0
      root._passwordNvimEnterRequestId = 0
      root._pamResponseSyncRequestId = 0
      if (wasStarting || wasAvailable) {
        root.passwordNvimError = wasStarting
          ? qsTr("Neovim password backend exited during startup (status %1).").arg(exitCode)
          : qsTr("Neovim password backend stopped (status %1).").arg(exitCode)
        console.warn("LockScreenService:", root.passwordNvimError)
      }
    }
  }

  function powerAction(action) {
    const commands = {
      suspend: ["systemctl", "suspend"],
      reboot: ["systemctl", "reboot"],
      poweroff: ["systemctl", "poweroff"]
    }
    let command = commands[action]
    if (action === "logout") {
      const sessionId = Quickshell.env("XDG_SESSION_ID")
      if (!sessionId) {
        root.powerActionMessage =
          qsTr("Could not determine the current login session.")
        return false
      }
      command = ["loginctl", "terminate-session", sessionId]
    }
    if (!command) {
      console.error("LockScreenService: unsupported power action", action)
      root.powerActionMessage = qsTr("Unsupported power action.")
      return false
    }

    if (root.powerActionPending || powerActionProcess.running)
      return false
    root.statusMessage = ""
    root.powerActionMessage = ""
    root.powerActionPending = true
    root.pendingPowerCommand = command
    powerActionProcess.running = true
    return true
  }

  Process {
    id: powerActionProcess
    command: root.pendingPowerCommand
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        const errorText = text.trim()
        if (errorText) {
          console.error("LockScreenService: power action failed:", errorText)
          root.powerActionMessage = errorText
          root.statusMessage = errorText
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        console.error("LockScreenService: power action exited with code", exitCode)
        root.powerActionMessage = root.powerActionMessage
          || qsTr("Action failed (exit code %1).").arg(exitCode)
        root.statusMessage = root.powerActionMessage
      } else {
        root.powerActionMessage = ""
      }
      root.powerActionPending = false
    }
  }

  PamContext {
    id: pam
    config: "login"

    onPamMessage: {
      if (responseRequired) {
        if (root.passwordBuffer.length > 0 || root.passwordNvimAvailable) {
          root.awaitingPamResponse = true
          root.respondToPam()
        } else {
          root.awaitingPamResponse = true
          root.statusMessage = message || "Enter password."
        }
      } else if (message) {
        root.statusMessage = message
      }
    }

    onCompleted: result => {
      root.authenticating = false
      root.awaitingPamResponse = false
      root.passwordBuffer = ""
      if (result === PamResult.Success) {
        root.statusMessage = ""
        root.authError = false
        root.active = false
      } else {
        root.authError = true
        root.statusMessage = result === PamResult.MaxTries
          ? "Authentication method reached its attempt limit."
          : (result === PamResult.Error
            ? "PAM authentication failed to run."
            : "Incorrect password.")
      }
    }
  }
}
