pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Services
import "WallpaperShortcutConfig.js" as ShortcutConfig

Singleton {
  id: root

  readonly property string shortcut: "SUPER + CTRL + X"
  property string shortcutStatus: qsTr("Checking Hyprland shortcuts…")
  property bool shortcutStatusIsError: false
  property bool shortcutBound: false
  property var liveBindingState: null
  property bool pendingBindingInstall: false
  property bool pendingBindingVerify: false

  property string mode: "closed"
  property string targetScreenName: ""
  property point cursorPosition: Qt.point(0, 0)
  property int selectedCell: -1
  property int selectedSubcell: -1
  property int selectionDepth: 0
  property bool awaitingConfirmation: false
  property string pendingAction: "click"
  property bool dragging: false
  property var heldMouseButtons: []
  property var heldSpeedKeys: []
  property var nativeInput: null
  property bool inputProcessReady: false
  property bool waitingForInputStart: false
  property point pendingCursorPosition: Qt.point(0, 0)
  property string pendingTargetScreenName: ""

  readonly property int baseGridColumns: 6
  readonly property int baseGridRows: 5
  readonly property int refinementGridSize: 4
  readonly property var gridKeys: [
    "a", "s", "d", "f",
    "g", "h", "j", "k",
    "l", "q", "w", "e",
    "r", "t", "y", "u",
    "i", "o", "p", "z",
    "x", "v", "b", "n",
    "1", "2", "3", "4",
    "5", "6"
  ]

  function luaString(value) {
    return "\"" + String(value)
      .replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\""
  }

  function shellQuote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'"
  }

  function canonicalShortcut(value) {
    return WallpaperService.canonicalShortcut(value)
  }

  function bindingDescription() {
    return "MyQuickshell Mouseless overlay"
  }

  function inspectLiveBindings(output) {
    let bindings
    try {
      bindings = JSON.parse(output)
    } catch (error) {
      return { valid: false, conflict: false, owned: 0 }
    }
    if (!Array.isArray(bindings))
      return { valid: false, conflict: false, owned: 0 }

    let owned = 0
    let conflict = false
    for (const binding of bindings) {
      if (!binding || typeof binding.key !== "string"
          || typeof binding.modmask !== "number"
          || !Number.isInteger(binding.modmask)) {
        return { valid: false, conflict: false, owned: 0 }
      }
      if (binding.key.toUpperCase() !== "X" || binding.modmask !== 68)
        continue
      if (binding.description === root.bindingDescription())
        owned++
      else
        conflict = true
    }
    return { valid: true, conflict: conflict, owned: owned }
  }

  function checkShortcutBinding() {
    if (WorkspacesService.backend !== "hyprland") {
      root.shortcutStatus = qsTr("Mouseless requires a Hyprland session.")
      root.shortcutStatusIsError = true
      return
    }
    if (bindCheckProcess.running || configBindCheckProcess.running
        || verifyBindingsProcess.running)
      return
    root.shortcutStatus = qsTr("Checking Hyprland shortcuts…")
    root.shortcutStatusIsError = false
    bindCheckProcess.running = true
  }

  function evaluateConfiguredBindings(output) {
    const configured = ShortcutConfig.inspectBindings(
      output, root.shortcut, root.canonicalShortcut
    )
    if (!configured.valid) {
      root.shortcutStatus = qsTr(
        "Couldn't verify configured Hyprland Lua binds; no Mouseless binding was changed."
      )
      root.shortcutStatusIsError = true
      return
    }
    if (configured.conflict || root.liveBindingState.conflict) {
      root.shortcutStatus = qsTr(
        "Super + Ctrl + X is already in use; the existing shortcut was left unchanged."
      )
      root.shortcutStatusIsError = true
      return
    }

    const command = "qs -p " + root.shellQuote(Quickshell.shellDir)
      + " ipc call mouseless toggleOverlay"
    let statement = "function() "
    for (let index = 0; index < root.liveBindingState.owned; index++)
      statement += "hl.unbind(\"SUPER + CTRL + X\"); "
    statement += "hl.bind(\"SUPER + CTRL + X\", hl.dsp.exec_cmd("
      + root.luaString(command) + "), { description = "
      + root.luaString(root.bindingDescription()) + " }); end"
    try {
      Hyprland.dispatch(statement)
    } catch (error) {
      root.shortcutStatus = qsTr("Could not install Super + Ctrl + X.")
      root.shortcutStatusIsError = true
      console.warn("MouselessService: failed to install shortcut", error)
      return
    }

    root.pendingBindingInstall = true
    root.pendingBindingVerify = true
    root.shortcutStatus = qsTr("Verifying Super + Ctrl + X…")
    verifyDelay.start()
  }

  function completeShortcutVerification(output) {
    const result = root.inspectLiveBindings(output)
    if (!result.valid || result.conflict || result.owned !== 1) {
      root.shortcutBound = false
      root.pendingBindingInstall = false
      root.pendingBindingVerify = false
      root.shortcutStatus = qsTr(
        "Hyprland did not confirm the Mouseless shortcut; it is not active."
      )
      root.shortcutStatusIsError = true
      return
    }
    root.pendingBindingInstall = false
    root.pendingBindingVerify = false
    root.shortcutBound = true
    root.shortcutStatus = qsTr("Applied: Super + Ctrl + X")
    root.shortcutStatusIsError = false
  }

  function removeOwnedBinding() {
    if (!root.shortcutBound && !root.pendingBindingInstall)
      return
    try {
      Hyprland.dispatch(
        "function() hl.unbind(\"SUPER + CTRL + X\"); end"
      )
    } catch (error) {
      console.warn("MouselessService: failed to remove shortcut", error)
    }
    root.shortcutBound = false
    root.pendingBindingInstall = false
    root.pendingBindingVerify = false
  }

  function loadNativeInput() {
    if (root.nativeInput)
      return true
    try {
      root.nativeInput = Qt.createQmlObject(
        "import \"../NativeInput\"\nNativeInputController {}",
        root, "MouselessNativeInputController"
      )
    } catch (error) {
      console.warn("MouselessService: native input helper is unavailable", error)
      root.shortcutStatus = qsTr(
        "Mouseless needs the optional native input helper to pass pointer input through."
      )
      root.shortcutStatusIsError = true
      return false
    }
    if (!root.nativeInput) {
      root.shortcutStatus = qsTr(
        "Mouseless needs the optional native input helper to pass pointer input through."
      )
      root.shortcutStatusIsError = true
      return false
    }
    return true
  }

  function openAtCursor(output) {
    let position
    try {
      position = JSON.parse(output)
    } catch (error) {
      root.shortcutStatus = qsTr("Hyprland returned an invalid cursor position.")
      root.shortcutStatusIsError = true
      console.warn("MouselessService: could not parse cursor position", error)
      return
    }
    if (!position || !Number.isFinite(Number(position.x))
        || !Number.isFinite(Number(position.y))) {
      root.shortcutStatus = qsTr("Hyprland returned an invalid cursor position.")
      root.shortcutStatusIsError = true
      console.warn("MouselessService: invalid cursor position", output)
      return
    }
    const cursorPosition = Qt.point(Number(position.x), Number(position.y))
    const screen = root.screenAt(cursorPosition)
    if (!screen) {
      root.shortcutStatus = qsTr("No display is available for Mouseless.")
      root.shortcutStatusIsError = true
      return
    }
    if (!root.loadNativeInput())
      return
    root.pendingCursorPosition = cursorPosition
    root.pendingTargetScreenName = String(screen.name)
    root.waitingForInputStart = true
    if (root.inputProcessReady) {
      root.finishOpeningOverlay()
    } else {
      inputProcess.running = true
    }
  }

  function finishOpeningOverlay() {
    if (!root.waitingForInputStart || !root.inputProcessReady)
      return
    root.waitingForInputStart = false
    root.cursorPosition = root.pendingCursorPosition
    root.targetScreenName = root.pendingTargetScreenName
    root.selectedCell = -1
    root.selectedSubcell = -1
    root.selectionDepth = 0
    root.awaitingConfirmation = false
    root.pendingAction = "click"
    root.dragging = false
    root.mode = "grid"
    root.shortcutStatus = qsTr("Applied: Super + Ctrl + X")
    root.shortcutStatusIsError = false
  }

  function screenAt(point) {
    for (const screen of Quickshell.screens) {
      if (point.x >= screen.x && point.x < screen.x + screen.width
          && point.y >= screen.y && point.y < screen.y + screen.height)
        return screen
    }
    return null
  }

  function activeScreen() {
    for (const screen of Quickshell.screens) {
      if (String(screen.name) === root.targetScreenName)
        return screen
    }
    return null
  }

  function switchMonitor(direction) {
    const screens = []
    for (const screen of Quickshell.screens)
      screens.push(screen)
    if (screens.length < 2)
      return
    screens.sort((a, b) => a.x === b.x ? a.y - b.y : a.x - b.x)
    let index = screens.findIndex(
      screen => String(screen.name) === root.targetScreenName
    )
    if (index < 0)
      index = 0
    index = (index + direction + screens.length) % screens.length
    root.targetScreenName = String(screens[index].name)
    root.selectedCell = -1
    root.selectedSubcell = -1
    root.selectionDepth = 0
    root.awaitingConfirmation = false
  }

  function toggleOverlay() {
    if (root.mode !== "closed") {
      root.closeOverlay()
      return "Closed Mouseless"
    }
    if (cursorPositionProcess.running)
      return "Mouseless is locating the pointer"
    if (WorkspacesService.backend !== "hyprland") {
      root.shortcutStatus = qsTr("Mouseless requires a Hyprland session.")
      root.shortcutStatusIsError = true
      return "Mouseless requires Hyprland"
    }
    cursorPositionProcess.running = true
    return "Opening Mouseless"
  }

  function closeOverlay() {
    root.releaseHeldButtons()
    root.heldSpeedKeys = []
    root.dragging = false
    root.mode = "closed"
    root.selectedCell = -1
    root.selectedSubcell = -1
    root.selectionDepth = 0
    root.awaitingConfirmation = false
  }

  function makeWindowPointerTransparent(window) {
    if (!root.nativeInput
        || !root.nativeInput.setTransparentForInput(window, true)) {
      root.failInput(qsTr(
        "Mouseless couldn't make its overlay pass pointer input through to applications."
      ))
      return false
    }
    return true
  }

  function moveMouseBy(x, y) {
    const movementX = Math.round(x)
    const movementY = Math.round(y)
    if (!root.sendInputAction("mousemove " + movementX + " " + movementY))
      return false
    root.cursorPosition = Qt.point(
      root.cursorPosition.x + movementX,
      root.cursorPosition.y + movementY
    )
    return true
  }

  function moveMouseTo(x, y) {
    const bounds = root.desktopBounds()
    if (!bounds) {
      root.failInput(qsTr("No usable display area is available for Mouseless."))
      return false
    }
    const normalizedX = Math.max(
      0, Math.min(1, (x - bounds.left) / bounds.width)
    )
    const normalizedY = Math.max(
      0, Math.min(1, (y - bounds.top) / bounds.height)
    )
    if (!root.sendInputAction(
          "mouseto " + normalizedX.toFixed(6) + " "
          + normalizedY.toFixed(6)
        ))
      return false
    root.cursorPosition = Qt.point(x, y)
    return true
  }

  function desktopBounds() {
    let left = Infinity
    let top = Infinity
    let right = -Infinity
    let bottom = -Infinity
    for (const screen of Quickshell.screens) {
      left = Math.min(left, screen.x)
      top = Math.min(top, screen.y)
      right = Math.max(right, screen.x + screen.width)
      bottom = Math.max(bottom, screen.y + screen.height)
    }
    if (!Number.isFinite(left) || !Number.isFinite(top)
        || right <= left || bottom <= top)
      return null
    return { left: left, top: top, width: right - left, height: bottom - top }
  }

  function sendInputAction(action) {
    if (!root.inputProcessReady) {
      root.failInput(qsTr("The dotool input process is not available."))
      return false
    }
    inputProcess.write(action + "\n")
    return true
  }

  function setMouseButton(button, pressed) {
    const buttonNames = ["left", "right", "middle"]
    if (button < 0 || button >= buttonNames.length) {
      root.failInput(qsTr("That mouse button is not available."))
      return false
    }
    if (!root.sendInputAction(
          (pressed ? "buttondown " : "buttonup ") + buttonNames[button]
        ))
      return false
    const buttons = root.heldMouseButtons.slice()
    const index = buttons.indexOf(button)
    if (pressed && index === -1)
      buttons.push(button)
    else if (!pressed && index !== -1)
      buttons.splice(index, 1)
    root.heldMouseButtons = buttons
    return true
  }

  function clickAt(point, button) {
    if (!root.moveMouseTo(point.x, point.y))
      return false
    if (!root.setMouseButton(button, true))
      return false
    if (!root.setMouseButton(button, false))
      return false
    return true
  }

  function scrollMouse(horizontal, vertical) {
    if (horizontal !== 0
        && !root.sendInputAction("hwheel " + horizontal))
      return false
    if (vertical !== 0
        && !root.sendInputAction("wheel " + vertical))
      return false
    return true
  }

  function failInput(message) {
    root.waitingForInputStart = false
    root.shortcutStatus = message
    root.shortcutStatusIsError = true
    root.closeOverlay()
  }

  function releaseHeldButtons() {
    const buttons = root.heldMouseButtons.slice()
    root.heldMouseButtons = []
    if (!root.inputProcessReady)
      return
    for (const button of buttons)
      inputProcess.write(
        "buttonup " + ["left", "right", "middle"][button] + "\n"
      )
  }

  function selectedPoint(subcellIndex) {
    const screen = root.activeScreen()
    if (!screen || root.selectedCell < 0 || root.selectedSubcell < 0)
      return null
    const cellColumn = root.selectedCell % root.baseGridColumns
    const cellRow = Math.floor(root.selectedCell / root.baseGridColumns)
    const subcellColumn = root.selectedSubcell % root.refinementGridSize
    const subcellRow = Math.floor(
      root.selectedSubcell / root.refinementGridSize
    )
    const finalColumn = subcellIndex % root.refinementGridSize
    const finalRow = Math.floor(subcellIndex / root.refinementGridSize)
    return Qt.point(
      screen.x + (
        cellColumn + (
          subcellColumn + (finalColumn + 0.5) / root.refinementGridSize
        ) / root.refinementGridSize
      ) * screen.width / root.baseGridColumns,
      screen.y + (
        cellRow + (
          subcellRow + (finalRow + 0.5) / root.refinementGridSize
        ) / root.refinementGridSize
      ) * screen.height / root.baseGridRows
    )
  }

  function cellCenter() {
    const screen = root.activeScreen()
    if (!screen || root.selectedCell < 0)
      return null
    const cellColumn = root.selectedCell % root.baseGridColumns
    const cellRow = Math.floor(root.selectedCell / root.baseGridColumns)
    if (root.selectionDepth === 1) {
      return Qt.point(
        screen.x + (cellColumn + 0.5) * screen.width / root.baseGridColumns,
        screen.y + (cellRow + 0.5) * screen.height / root.baseGridRows
      )
    }
    if (root.selectionDepth !== 2 || root.selectedSubcell < 0)
      return null
    return Qt.point(
      screen.x + (
        cellColumn
          + (root.selectedSubcell % root.refinementGridSize + 0.5)
            / root.refinementGridSize
      ) * screen.width / root.baseGridColumns,
      screen.y + (
        cellRow
          + (Math.floor(
            root.selectedSubcell / root.refinementGridSize
          ) + 0.5) / root.refinementGridSize
      ) * screen.height / root.baseGridRows
    )
  }

  function keyCharacter(key, text) {
    const value = String(text || "")
    if (value.length === 1)
      return value.toLowerCase()
    if (key >= Qt.Key_A && key <= Qt.Key_Z)
      return String.fromCharCode(key).toLowerCase()
    return ""
  }

  function addHeldSpeedKey(key) {
    if (root.heldSpeedKeys.indexOf(key) !== -1)
      return
    const keys = root.heldSpeedKeys.slice()
    keys.push(key)
    root.heldSpeedKeys = keys
  }

  function removeHeldSpeedKey(key) {
    const keys = root.heldSpeedKeys.filter(value => value !== key)
    root.heldSpeedKeys = keys
  }

  function movementSpeed() {
    const increase = root.heldSpeedKeys.filter(
      key => key === Qt.Key_S || key === Qt.Key_D || key === Qt.Key_F
    ).length
    const decrease = root.heldSpeedKeys.indexOf(Qt.Key_A) !== -1
    return (decrease ? 4 : 20) * Math.pow(2, increase)
  }

  function freeButtonForKey(key) {
    if (key === Qt.Key_Space)
      return 0
    if (key === Qt.Key_R)
      return 1
    if (key === Qt.Key_E)
      return 2
    return -1
  }

  function handleGridKey(key, text, modifiers) {
    if (key === Qt.Key_Escape) {
      root.closeOverlay()
      return
    }
    if (key === Qt.Key_Tab) {
      root.mode = "free"
      root.selectionDepth = 0
      root.selectedCell = -1
      root.selectedSubcell = -1
      root.awaitingConfirmation = false
      return
    }
    if (key === Qt.Key_PageUp) {
      root.switchMonitor(-1)
      return
    }
    if (key === Qt.Key_PageDown) {
      root.switchMonitor(1)
      return
    }
    if (key === Qt.Key_Backspace) {
      if (root.selectionDepth >= 2) {
        root.selectionDepth = 1
        root.selectedSubcell = -1
        root.awaitingConfirmation = false
      } else {
        root.selectionDepth = 0
        root.selectedCell = -1
        root.awaitingConfirmation = false
      }
      return
    }
    if (key === Qt.Key_M) {
      root.pendingAction = "move"
      return
    }
    if (key === Qt.Key_C) {
      root.pendingAction = "click"
      return
    }
    if (root.awaitingConfirmation
        && (key === Qt.Key_Return || key === Qt.Key_Enter)) {
      const point = root.cellCenter()
      if (point && root.clickAt(point, (modifiers & Qt.ShiftModifier) ? 1 : 0))
        root.closeOverlay()
      return
    }
    if (root.awaitingConfirmation && key === Qt.Key_Space) {
      root.awaitingConfirmation = false
      return
    }

    const index = root.gridKeys.indexOf(root.keyCharacter(key, text))
    if (index === -1 || root.awaitingConfirmation)
      return
    if (root.selectionDepth === 0) {
      if (index >= root.baseGridColumns * root.baseGridRows)
        return
      root.selectedCell = index
      root.selectionDepth = 1
      root.awaitingConfirmation = true
      return
    }
    if (root.selectionDepth === 1) {
      if (index >= root.refinementGridSize * root.refinementGridSize)
        return
      root.selectedSubcell = index
      root.selectionDepth = 2
      root.awaitingConfirmation = true
      return
    }
    if (index >= root.refinementGridSize * root.refinementGridSize)
      return

    const point = root.selectedPoint(index)
    if (!point)
      return
    if (root.dragging) {
      if (!root.moveMouseTo(point.x, point.y))
        return
      if ((modifiers & Qt.AltModifier) === 0) {
        if (root.setMouseButton(0, false))
          root.closeOverlay()
      } else {
        root.selectedCell = -1
        root.selectedSubcell = -1
        root.selectionDepth = 0
        root.awaitingConfirmation = false
      }
      return
    }
    if ((modifiers & Qt.AltModifier) !== 0) {
      if (root.moveMouseTo(point.x, point.y)
          && root.setMouseButton(0, true)) {
        root.dragging = true
        root.selectedCell = -1
        root.selectedSubcell = -1
        root.selectionDepth = 0
        root.awaitingConfirmation = false
      }
      return
    }
    if (root.pendingAction === "move") {
      if (root.moveMouseTo(point.x, point.y)) {
        root.pendingAction = "click"
        root.mode = "free"
      }
      return
    }
    if (root.clickAt(point, (modifiers & Qt.ShiftModifier) ? 1 : 0))
      root.closeOverlay()
  }

  function handleFreeKey(key, autoRepeat) {
    if (key === Qt.Key_Escape) {
      root.closeOverlay()
      return
    }
    if (key === Qt.Key_Tab) {
      root.mode = "grid"
      root.pendingAction = "click"
      root.selectedCell = -1
      root.selectedSubcell = -1
      root.selectionDepth = 0
      root.awaitingConfirmation = false
      return
    }
    if (key === Qt.Key_PageUp) {
      root.switchMonitor(-1)
      return
    }
    if (key === Qt.Key_PageDown) {
      root.switchMonitor(1)
      return
    }
    if (key === Qt.Key_S || key === Qt.Key_D || key === Qt.Key_F
        || key === Qt.Key_A) {
      root.addHeldSpeedKey(key)
      return
    }
    const button = root.freeButtonForKey(key)
    if (button !== -1) {
      if (!autoRepeat)
        root.setMouseButton(button, true)
      return
    }

    let x = 0
    let y = 0
    if (key === Qt.Key_H || key === Qt.Key_Left)
      x = -root.movementSpeed()
    else if (key === Qt.Key_L || key === Qt.Key_Right)
      x = root.movementSpeed()
    else if (key === Qt.Key_K || key === Qt.Key_Up)
      y = -root.movementSpeed()
    else if (key === Qt.Key_J || key === Qt.Key_Down)
      y = root.movementSpeed()
    if (x !== 0 || y !== 0) {
      root.moveMouseBy(x, y)
      return
    }

    if (key === Qt.Key_M)
      root.scrollMouse(0, 1)
    else if (key === Qt.Key_Comma)
      root.scrollMouse(0, -1)
    else if (key === Qt.Key_Period)
      root.scrollMouse(1, 0)
    else if (key === Qt.Key_Slash)
      root.scrollMouse(-1, 0)
  }

  function handleKeyPressed(key, text, modifiers, autoRepeat) {
    if (root.mode === "closed")
      return false
    if (key === Qt.Key_X
        && (modifiers & Qt.MetaModifier) !== 0
        && (modifiers & Qt.ControlModifier) !== 0) {
      root.closeOverlay()
      return true
    }
    if (root.mode === "grid" && autoRepeat)
      return true
    if (root.mode === "grid")
      root.handleGridKey(key, text, modifiers)
    else
      root.handleFreeKey(key, autoRepeat)
    return true
  }

  function handleKeyReleased(key) {
    const button = root.freeButtonForKey(key)
    if (button !== -1 && root.heldMouseButtons.indexOf(button) !== -1)
      root.setMouseButton(button, false)
    root.removeHeldSpeedKey(key)
    return root.mode !== "closed"
  }

  IpcHandler {
    target: "mouseless"

    function toggleOverlay(): string {
      return root.toggleOverlay()
    }
  }

  Process {
    id: inputProcess
    command: ["dotool"]
    stdinEnabled: true
    stderr: StdioCollector {
      id: inputProcessError
      waitForEnd: true
    }

    onStarted: {
      root.inputProcessReady = true
      inputProcess.write("mousemove 0 0\n")
      root.finishOpeningOverlay()
    }

    onExited: function(exitCode) {
      root.inputProcessReady = false
      if (root.mode === "closed" && !root.waitingForInputStart)
        return
      const detail = inputProcessError.text.trim()
      root.heldMouseButtons = []
      root.dragging = false
      root.mode = "closed"
      root.waitingForInputStart = false
      root.shortcutStatus = qsTr(
        "The dotool input process stopped; install dotool and check /dev/uinput access."
      ) + (detail ? " " + detail : " (exit code " + exitCode + ")")
      root.shortcutStatusIsError = true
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
      if (exitCode !== 0) {
        const detail = cursorPositionError.text.trim()
        root.shortcutStatus = qsTr(
          "Hyprland couldn't read the pointer position for Mouseless."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        return
      }
      root.openAtCursor(cursorPositionOutput.text)
    }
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
          "Couldn't check active Hyprland shortcuts; no Mouseless binding was changed."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        return
      }
      root.liveBindingState = root.inspectLiveBindings(bindCheckOutput.text)
      if (!root.liveBindingState.valid) {
        root.shortcutStatus = qsTr(
          "Couldn't parse active Hyprland shortcuts; no Mouseless binding was changed."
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
          "Couldn't read configured Hyprland Lua binds; no Mouseless binding was changed."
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
          "Couldn't verify the Mouseless shortcut after installation."
        ) + (detail ? " " + detail : "")
        root.shortcutStatusIsError = true
        root.pendingBindingInstall = false
        root.pendingBindingVerify = false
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

  Component.onCompleted: root.checkShortcutBinding()
  Component.onDestruction: {
    root.closeOverlay()
    root.removeOwnedBinding()
  }
}
