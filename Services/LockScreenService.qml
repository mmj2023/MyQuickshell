pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Singleton {
  id: root

  property bool active: false
  property bool authenticating: false
  property bool awaitingPamResponse: false
  property bool authError: false
  property string passwordBuffer: ""
  property string statusMessage: ""
  property var pendingPowerCommand: []

  function activate() {
    if (root.active)
      return
    root.passwordBuffer = ""
    root.authError = false
    root.statusMessage = ""
    root.active = true
    root.authenticating = true
    root.awaitingPamResponse = false
    if (!pam.start()) {
      root.authenticating = false
      root.authError = true
      root.statusMessage = "Could not start PAM authentication."
    }
  }

  function setPassword(value) {
    root.passwordBuffer = String(value || "")
    if (root.passwordBuffer.length > 0 && root.authError) {
      root.authError = false
      root.statusMessage = ""
    }
  }

  function tryUnlock() {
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
    if (!pam.responseRequired || !root.awaitingPamResponse
        || root.passwordBuffer.length === 0)
      return
    pam.respond(root.passwordBuffer)
    root.passwordBuffer = ""
    root.awaitingPamResponse = false
    root.statusMessage = "Authenticating…"
  }

  function powerAction(action) {
    const commands = {
      suspend: ["systemctl", "suspend"],
      reboot: ["systemctl", "reboot"],
      poweroff: ["systemctl", "poweroff"]
    }
    const command = commands[action]
    if (!command) {
      console.error("LockScreenService: unsupported power action", action)
      return false
    }

    if (powerActionProcess.running)
      return false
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
          root.authError = false
          root.statusMessage = errorText
        }
      }
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.authError = false
        console.error("LockScreenService: power action exited with code", exitCode)
        root.statusMessage = "Power action failed (exit code " + exitCode + ")."
      }
    }
  }

  PamContext {
    id: pam
    config: "login"

    onPamMessage: {
      if (responseRequired) {
        if (root.passwordBuffer.length > 0) {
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
