pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Services
import "WallpaperShortcutConfig.js" as ShortcutConfig

Singleton {
  id: root

  readonly property string shortcut: root.shortcutKeys.length === 1
    ? "SUPER + " + root.controlSideName(root.shortcutKeys[0]) + " twice"
    : "SUPER + either Ctrl twice"
  property string shortcutStatus: qsTr("Checking Hyprland shortcuts…")
  property bool shortcutStatusIsError: false
  property bool shortcutBound: false
  property var shortcutKeys: []
  property var liveBindingState: null
  property var pendingInstallKeys: []
  property var pendingVerifyKeys: []
  property var conflictedKeys: []
  property double lastControlPressAt: 0
  property bool cursorPositionRequestStartsOverlay: false
  property bool visible: false
  property int activationSequence: 0
  property var cursorPosition: Qt.point(0, 0)
  property string targetScreenName: ""

  function luaString(value) {
    return "\"" + String(value)
      .replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\""
  }

  function shellQuote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'"
  }

  function controlSideName(key) {
    return key === "Control_L" ? qsTr("left Ctrl") : qsTr("right Ctrl")
  }

  function bindingDescription(key) {
    return "MyQuickshell cursor focus (" + key + ")"
  }

  function canonicalFocusShortcut(value) {
    const parts = String(value || "").trim().toUpperCase()
      .split(/\s*\+\s*/)
    if (parts.length !== 2 || parts[0] !== "SUPER")
      return ""
    const key = parts[1]
    if (key === "CONTROL_L" || key === "CTRL_L")
      return "SUPER + CONTROL_L"
    if (key === "CONTROL_R" || key === "CTRL_R")
      return "SUPER + CONTROL_R"
    return ""
  }

  function inspectLiveBindings(output) {
    let bindings
    try {
      bindings = JSON.parse(output)
    } catch (error) {
      return { valid: false, conflicts: ({}), owned: ({}) }
    }
    if (!Array.isArray(bindings))
      return { valid: false, conflicts: ({}), owned: ({}) }

    const conflicts = ({})
    const owned = ({})
    for (const binding of bindings) {
      if (!binding || typeof binding.key !== "string"
          || typeof binding.modmask !== "number"
          || !Number.isInteger(binding.modmask)) {
        return { valid: false, conflicts: ({}), owned: ({}) }
      }
      if (binding.modmask !== 68)
        continue
      for (const key of ["Control_L", "Control_R"]) {
        if (binding.key.toUpperCase() !== key.toUpperCase())
          continue
        if (binding.description === root.bindingDescription(key))
          owned[key] = (owned[key] || 0) + 1
        else
          conflicts[key] = true
      }
    }
    return { valid: true, conflicts: conflicts, owned: owned }
  }

  function checkShortcutBindings() {
    if (WorkspacesService.backend !== "hyprland") {
      root.shortcutStatus = qsTr("Cursor focus requires a Hyprland session.")
      root.shortcutStatusIsError = true
      return
    }
    if (bindCheckProcess.running || configBindCheckProcess.running
        || verifyBindingsProcess.running)
      return

    root.shortcutStatus = qsTr("Checking active Hyprland shortcuts…")
    root.shortcutStatusIsError = false
    bindCheckProcess.running = true
  }

  function evaluateConfiguredBindings(output) {
    const keys = ["Control_L", "Control_R"]
    const liveConflicts = root.liveBindingState.conflicts
    const liveOwned = root.liveBindingState.owned
    const available = []
    const conflicts = []

    for (const key of keys) {
      const configured = ShortcutConfig.inspectBindings(
        output, "SUPER + " + key.toUpperCase(), root.canonicalFocusShortcut
      )
      if (!configured.valid) {
        root.shortcutStatus = qsTr(
          "Couldn't verify configured Hyprland Lua binds; no cursor focus bindings were changed."
        )
        root.shortcutStatusIsError = true
        return
      }
      if (liveConflicts[key] || configured.conflict) {
        conflicts.push(key)
      } else {
        available.push(key)
      }
    }

    if (available.length === 0) {
      root.shortcutKeys = []
      root.shortcutBound = false
      root.conflictedKeys = conflicts
      root.shortcutStatus = qsTr(
        "Both Super + Ctrl shortcuts are already in use; no bindings were changed."
      )
      root.shortcutStatusIsError = true
      return
    }

    const command = "qs -p " + root.shellQuote(Quickshell.shellDir)
      + " ipc call cursor-focus controlPressed"
    let statement = "function() "
    try {
      for (const key of available) {
        const shortcut = "SUPER + " + key
        const existingCount = Number(liveOwned[key]) || 0
        for (let index = 0; index < existingCount; index++)
          statement += "hl.unbind(" + root.luaString(shortcut) + "); "
        statement += "hl.bind(" + root.luaString(shortcut)
          + ", hl.dsp.exec_cmd(" + root.luaString(command) + ")"
          + ", { description = "
          + root.luaString(root.bindingDescription(key)) + " }); "
      }
      Hyprland.dispatch(statement + "end")
    } catch (error) {
      root.shortcutBound = false
      root.shortcutStatus = qsTr(
        "Could not install the cursor focus shortcut; existing binds were left unchanged."
      )
      root.shortcutStatusIsError = true
      console.warn("CursorFocusService: failed to install shortcut", error)
      return
    }

    root.pendingInstallKeys = available
    root.pendingVerifyKeys = available
    root.conflictedKeys = conflicts
    root.shortcutStatus = qsTr("Verifying cursor focus shortcuts…")
    verifyDelay.start()
  }

  function completeShortcutVerification(output) {
    const result = root.inspectLiveBindings(output)
    if (!result.valid) {
      root.shortcutBound = false
      root.shortcutStatus = qsTr(
        "Couldn't verify the cursor focus shortcut bindings."
      )
      root.shortcutStatusIsError = true
      return
    }

    const missing = root.pendingVerifyKeys.filter(
      key => result.owned[key] !== 1 || result.conflicts[key]
    )
    if (missing.length > 0) {
      root.shortcutKeys = []
      root.shortcutBound = false
      root.shortcutStatus = qsTr(
        "Hyprland did not confirm the cursor focus bindings; no shortcut was reported as active."
      )
      root.shortcutStatusIsError = true
      return
    }

    root.shortcutKeys = root.pendingVerifyKeys
    root.shortcutBound = true
    root.shortcutStatusIsError = false
    if (root.conflictedKeys.length === 0) {
      root.shortcutStatus = qsTr("Applied: Super + either Ctrl twice")
    } else {
      const activeSides = root.shortcutKeys.map(root.controlSideName).join(
        qsTr(" and ")
      )
      const skippedSides = root.conflictedKeys.map(root.controlSideName).join(
        qsTr(" and ")
      )
      root.shortcutStatus = qsTr(
        "Applied to %1; %2 left unchanged because it conflicts with an existing shortcut."
      ).arg(activeSides).arg(skippedSides)
    }
  }

  function removeOwnedBindings() {
    const keys = new Set([
      ...root.shortcutKeys,
      ...root.pendingInstallKeys,
      ...root.pendingVerifyKeys
    ])
    if (root.liveBindingState && root.liveBindingState.owned) {
      for (const key of Object.keys(root.liveBindingState.owned))
        keys.add(key)
    }
    for (const key of keys) {
      const count = root.shortcutKeys.indexOf(key) >= 0
        || root.pendingInstallKeys.indexOf(key) >= 0 ? 1 : 0
      if (count === 0)
        continue
      let statement = "function() "
      for (let index = 0; index < count; index++)
        statement += "hl.unbind("
          + root.luaString("SUPER + " + key) + "); "
      Hyprland.dispatch(statement + "end")
    }
    root.shortcutBound = false
    root.shortcutKeys = []
    root.pendingInstallKeys = []
    root.pendingVerifyKeys = []
  }

  function updateCursorPosition(output) {
    let position
    try {
      position = JSON.parse(output)
    } catch (error) {
      root.shortcutStatus = qsTr(
        "Shortcut is installed, but Hyprland returned an invalid cursor position."
      )
      root.shortcutStatusIsError = true
      console.warn("CursorFocusService: could not parse cursor position", error)
      return false
    }

    if (!position || !Number.isFinite(Number(position.x))
        || !Number.isFinite(Number(position.y))) {
      root.shortcutStatus = qsTr(
        "Shortcut is installed, but Hyprland returned an invalid cursor position."
      )
      root.shortcutStatusIsError = true
      console.warn("CursorFocusService: invalid cursor position", output)
      return false
    }

    const cursorPosition = Qt.point(Number(position.x), Number(position.y))
    const screens = Quickshell.screens
    let targetScreen = null
    for (const screen of screens) {
      if (cursorPosition.x >= screen.x
          && cursorPosition.x < screen.x + screen.width
          && cursorPosition.y >= screen.y
          && cursorPosition.y < screen.y + screen.height) {
        targetScreen = screen
        break
      }
    }
    if (!targetScreen)
      targetScreen = screens.length > 0 ? screens[0] : null
    if (!targetScreen) {
      root.shortcutStatus = qsTr(
        "Shortcut is installed, but no screen is available for the cursor overlay."
      )
      root.shortcutStatusIsError = true
      console.warn("CursorFocusService: no screen is available")
      return false
    }

    root.cursorPosition = cursorPosition
    root.targetScreenName = String(targetScreen.name)
    return true
  }

  function showAtCursorPosition(output) {
    if (!root.updateCursorPosition(output))
      return
    root.visible = true
    root.activationSequence += 1
    root.shortcutStatus = root.conflictedKeys.length === 0
      ? qsTr("Applied: Super + either Ctrl twice")
      : qsTr("Cursor focus is active with one side disabled due to a shortcut conflict.")
    root.shortcutStatusIsError = false
  }

  function requestCursorPosition(showAfterQuery) {
    if (cursorPositionProcess.running)
      return false
    root.cursorPositionRequestStartsOverlay = showAfterQuery
    cursorPositionProcess.running = true
    return true
  }

  function controlPressed() {
    if (root.visible) {
      root.visible = false
      root.lastControlPressAt = 0
      root.cursorPositionRequestStartsOverlay = false
      return "Dismissed cursor focus"
    }

    const now = Date.now()
    const interval = now - root.lastControlPressAt
    if (interval < 70)
      return "Ignoring duplicate Ctrl event"
    if (interval > 450) {
      root.lastControlPressAt = now
      return "Waiting for a second Ctrl press"
    }

    root.lastControlPressAt = 0
    if (!root.requestCursorPosition(true))
      return "Cursor focus is already locating the pointer"
    return "Locating pointer for cursor focus"
  }

  IpcHandler {
    target: "cursor-focus"

    function controlPressed(): string {
      return root.controlPressed()
    }
  }

  Process {
    id: cursorPositionProcess
    command: ["hyprctl", "cursorpos", "-j"]

    stdout: StdioCollector {
      id: cursorPositionOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: cursorPositionError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      const showAfterQuery = root.cursorPositionRequestStartsOverlay
      root.cursorPositionRequestStartsOverlay = false
      if (exitCode !== 0) {
        const detail = cursorPositionError.text.trim()
        root.shortcutStatus = qsTr(
          "Shortcut is installed, but Hyprland couldn't read the cursor position."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        console.warn(
          "CursorFocusService: cursor position query failed",
          detail
        )
        return
      }
      if (showAfterQuery && !root.visible)
        root.showAtCursorPosition(cursorPositionOutput.text)
      else if (root.visible)
        root.updateCursorPosition(cursorPositionOutput.text)
    }
  }

  Timer {
    interval: 80
    repeat: true
    running: root.visible
    onTriggered: root.requestCursorPosition(false)
  }

  Process {
    id: bindCheckProcess
    command: ["hyprctl", "binds", "-j"]

    stdout: StdioCollector {
      id: bindCheckOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: bindCheckError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        const detail = bindCheckError.text.trim()
        root.shortcutStatus = qsTr(
          "Couldn't check active Hyprland shortcuts; no change was made."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        return
      }

      root.liveBindingState = root.inspectLiveBindings(bindCheckOutput.text)
      if (!root.liveBindingState.valid) {
        root.shortcutStatus = qsTr(
          "Couldn't parse active Hyprland shortcuts; no change was made."
        )
        root.shortcutStatusIsError = true
        return
      }
      configBindCheckProcess.running = true
    }
  }

  Process {
    id: configBindCheckProcess
    command: [
      "find", "-L", WallpaperService.hyprlandConfigPath,
      "-type", "f", "-name", "*.lua",
      "-exec", "sh", "-c",
      "for file do printf '\\n__MYQUICKSHELL_LUA_FILE__\\n' || exit 1; cat \"$file\" || exit 1; printf '\\n' || exit 1; done",
      "sh", "{}", "+"
    ]

    stdout: StdioCollector {
      id: configBindCheckOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: configBindCheckError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        const detail = configBindCheckError.text.trim()
        root.shortcutStatus = qsTr(
          "Couldn't read configured Hyprland Lua binds; no change was made."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        return
      }
      root.evaluateConfiguredBindings(configBindCheckOutput.text)
    }
  }

  Process {
    id: verifyBindingsProcess
    command: ["hyprctl", "binds", "-j"]

    stdout: StdioCollector {
      id: verifyBindingsOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: verifyBindingsError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        const detail = verifyBindingsError.text.trim()
        root.shortcutStatus = qsTr(
          "Couldn't verify the cursor focus shortcut after installation."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        return
      }
      root.completeShortcutVerification(verifyBindingsOutput.text)
    }
  }

  Timer {
    id: verifyDelay
    interval: 120
    onTriggered: verifyBindingsProcess.running = true
  }

  Component.onCompleted: root.checkShortcutBindings()
  Component.onDestruction: root.removeOwnedBindings()
}
