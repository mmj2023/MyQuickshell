import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

Item {
  id: root

  required property bool lockSecure
  property bool previewMode: false
  property var backgroundFrame: null
  property string backgroundDisplayName: "unknown display"
  signal dismissPreview()
  property bool passwordVisible: false
  property bool applyingNvimPasswordCursor: false
  property bool shiftActive: false
  property bool capsLockActive: false
  property bool ctrlActive: false
  property bool altActive: false
  property bool metaActive: false
  property bool onScreenKeyboardVisible: true
  readonly property bool passwordNvimCommandActive:
    LockScreenService.passwordNvimAvailable
    && LockScreenService.passwordNvimCommandType !== ""
  focus: root.previewMode
  Keys.onPressed: function(event) {
    if (root.previewMode && event.key === Qt.Key_Escape) {
      root.dismissPreview()
      event.accepted = true
    }
  }
  readonly property var functionKeys: [
    { key: "escape", label: "Esc", weight: 1.5 },
    { key: "f1", label: "F1" }, { key: "f2", label: "F2" },
    { key: "f3", label: "F3" }, { key: "f4", label: "F4" },
    { key: "f5", label: "F5" }, { key: "f6", label: "F6" },
    { key: "f7", label: "F7" }, { key: "f8", label: "F8" },
    { key: "f9", label: "F9" }, { key: "f10", label: "F10" },
    { key: "f11", label: "F11" }, { key: "f12", label: "F12" },
    { key: "print", label: "PrtSc", weight: 1.4 },
    { key: "scroll", label: "ScrLk", weight: 1.4 },
    { key: "pause", label: "Pause", weight: 1.4 }
  ]
  readonly property var mainKeyboardRows: [
    [
      { key: "`" }, { key: "1" }, { key: "2" }, { key: "3" },
      { key: "4" }, { key: "5" }, { key: "6" }, { key: "7" },
      { key: "8" }, { key: "9" }, { key: "0" }, { key: "-" },
      { key: "=" }, { key: "backspace", label: "Backspace", weight: 2 }
    ],
    [
      { key: "tab", label: "Tab", weight: 1.5 },
      { key: "q" }, { key: "w" }, { key: "e" }, { key: "r" },
      { key: "t" }, { key: "y" }, { key: "u" }, { key: "i" },
      { key: "o" }, { key: "p" }, { key: "[" }, { key: "]" },
      { key: "\\", weight: 1.5 }
    ],
    [
      { key: "caps", label: "Caps", weight: 1.8 },
      { key: "a" }, { key: "s" }, { key: "d" }, { key: "f" },
      { key: "g" }, { key: "h" }, { key: "j" }, { key: "k" },
      { key: "l" }, { key: ";" }, { key: "'" },
      { key: "enter", label: "Enter", weight: 2 }
    ],
    [
      { key: "shift", label: "Shift", weight: 2.2 },
      { key: "z" }, { key: "x" }, { key: "c" }, { key: "v" },
      { key: "b" }, { key: "n" }, { key: "m" }, { key: "," },
      { key: "." }, { key: "/" },
      { key: "shift", label: "Shift", weight: 2.2 }
    ],
    [
      { key: "ctrl", label: "Ctrl", weight: 1.4 },
      { key: "meta", label: "Super", weight: 1.3 },
      { key: "alt", label: "Alt", weight: 1.3 },
      { key: "space", label: "Space", weight: 6.2 },
      { key: "alt", label: "Alt", weight: 1.3 },
      { key: "meta", label: "Super", weight: 1.3 },
      { key: "ctrl", label: "Ctrl", weight: 1.4 }
    ]
  ]
  readonly property var navigationRows: [
    [
      { key: "insert", label: "Ins" },
      { key: "home", label: "Home" },
      { key: "pageup", label: "PgUp" }
    ],
    [
      { key: "delete", label: "Del" },
      { key: "end", label: "End" },
      { key: "pagedown", label: "PgDn" }
    ],
    [
      { key: "blank", label: "", enabled: false },
      { key: "blank", label: "", enabled: false },
      { key: "blank", label: "", enabled: false }
    ],
    [
      { key: "blank", label: "", enabled: false },
      { key: "up", label: "↑" },
      { key: "blank", label: "", enabled: false }
    ],
    [
      { key: "left", label: "←" },
      { key: "down", label: "↓" },
      { key: "right", label: "→" }
    ]
  ]
  readonly property var shiftedKeys: ({
    "1": "!", "2": "@", "3": "#", "4": "$", "5": "%",
    "6": "^", "7": "&", "8": "*", "9": "(", "0": ")",
    "-": "_", "=": "+", ";": ":", "'": "\"",
    "`": "~", "[": "{", "]": "}", "\\": "|",
    ",": "<", ".": ">", "/": "?"
  })
  readonly property real batteryLevel: UPower.displayDevice
    ? UPower.displayDevice.percentage * 100 : -1
  readonly property var accessoryDevices: {
    if (!UPower.devices)
      return []
    const accessoryTypes = [
      UPowerDeviceType.BluetoothGeneric,
      UPowerDeviceType.Headphones,
      UPowerDeviceType.Headset,
      UPowerDeviceType.Keyboard,
      UPowerDeviceType.Mouse,
      UPowerDeviceType.Speakers,
      UPowerDeviceType.Touchpad,
      UPowerDeviceType.GamingInput,
      UPowerDeviceType.Pen,
      UPowerDeviceType.Phone,
      UPowerDeviceType.Tablet,
      UPowerDeviceType.MediaPlayer,
      UPowerDeviceType.Wearable
    ]
    return UPower.devices.values.filter(device =>
      device && device.ready && !device.isLaptopBattery
      && accessoryTypes.includes(device.type) && device.percentage >= 0)
  }
  readonly property string batteryStatus: {
    if (!UPower.displayDevice)
      return ""
    switch (UPower.displayDevice.state) {
    case UPowerDeviceState.Charging: return "Charging"
    case UPowerDeviceState.Discharging: return "Discharging"
    case UPowerDeviceState.FullyCharged: return "Fully charged"
    case UPowerDeviceState.Empty: return "Empty"
    default: return UPower.onBattery ? "On battery" : "Plugged in"
    }
  }

  readonly property var activePlayer: {
    const players = Mpris.players ? Mpris.players.values : []
    return players.find(player => player.isPlaying)
      || players.find(player => String(player.trackTitle || "").trim() !== "")
      || null
  }

  function typeKey(key) {
    if (!passwordInput.enabled)
      return
    if (LockScreenService.passwordNvimStarting)
      return
    if (LockScreenService.passwordNvimAvailable) {
      const value = root.outputForKey(key)
      const prefixes = []
      if (root.ctrlActive) prefixes.push("C")
      if (root.altActive) prefixes.push("A")
      if (root.metaActive) prefixes.push("D")
      const isLetter = key.length === 1 && key.toLowerCase() !== key.toUpperCase()
      if (isLetter && value === key.toUpperCase() && key !== key.toUpperCase())
        prefixes.push("S")
      const nvimKey = prefixes.length
        ? "<" + prefixes.concat(isLetter ? key.toLowerCase() : value).join("-") + ">"
        : value
      LockScreenService.sendPasswordNvimInput(nvimKey)
      root.shiftActive = false
      root.ctrlActive = false
      root.altActive = false
      root.metaActive = false
      return
    }
    const position = passwordInput.selectionStart !== passwordInput.selectionEnd
      ? passwordInput.selectionStart : passwordInput.cursorPosition
    if (passwordInput.selectionStart !== passwordInput.selectionEnd) {
      passwordInput.remove(passwordInput.selectionStart, passwordInput.selectionEnd)
      passwordInput.cursorPosition = position
    }
    const value = root.outputForKey(key)
    passwordInput.insert(position, value)
    passwordInput.cursorPosition = position + value.length
    LockScreenService.setPassword(passwordInput.text)
    root.shiftActive = false
    root.ctrlActive = false
    root.altActive = false
    root.metaActive = false
  }

  function outputForKey(key) {
    const isLetter = key.length === 1 && key.toLowerCase() !== key.toUpperCase()
    if (isLetter)
      return root.shiftActive !== root.capsLockActive
        ? key.toUpperCase() : key.toLowerCase()
    return root.shiftActive ? (root.shiftedKeys[key] || key) : key
  }

  function keyboardLabel(keyData) {
    if (keyData.key === "shift")
      return root.shiftActive ? "Shift ▲" : keyData.label
    if (keyData.key === "caps")
      return root.capsLockActive ? "Caps •" : keyData.label
    if (keyData.key === "ctrl" && root.ctrlActive)
      return "Ctrl ▲"
    if (keyData.key === "alt" && root.altActive)
      return "Alt ▲"
    if (keyData.key === "meta" && root.metaActive)
      return "Super ▲"
    return keyData.label || root.outputForKey(keyData.key)
  }

  function keyboardKeyActive(key) {
    return (key === "shift" && root.shiftActive)
      || (key === "caps" && root.capsLockActive)
      || (key === "ctrl" && root.ctrlActive)
      || (key === "alt" && root.altActive)
      || (key === "meta" && root.metaActive)
  }

  function accessoryIcon(device) {
    switch (device.type) {
    case UPowerDeviceType.Keyboard: return "keyboard"
    case UPowerDeviceType.Mouse:
    case UPowerDeviceType.Touchpad: return "mouse"
    case UPowerDeviceType.Headset:
    case UPowerDeviceType.Headphones: return "headphones"
    case UPowerDeviceType.Speakers: return "speaker"
    case UPowerDeviceType.GamingInput: return "gamepad"
    case UPowerDeviceType.Pen: return "stylus"
    case UPowerDeviceType.Phone: return "smartphone"
    case UPowerDeviceType.Tablet: return "tablet"
    case UPowerDeviceType.MediaPlayer: return "media_output"
    case UPowerDeviceType.Wearable: return "watch"
    case UPowerDeviceType.BluetoothGeneric: return "bluetooth"
    default: return "battery_std"
    }
  }

  function syncPassword() {
    LockScreenService.setPassword(passwordInput.text)
  }

  function passwordNvimModeLabel() {
    const mode = LockScreenService.passwordNvimMode
    if (mode.startsWith("i"))
      return qsTr("Insert")
    if (mode.startsWith("R"))
      return qsTr("Replace")
    if (mode.startsWith("v") || mode.startsWith("V")
        || mode.startsWith("\u0016"))
      return qsTr("Visual")
    if (mode.startsWith("c"))
      return qsTr("Command")
    if (mode.startsWith("n"))
      return qsTr("Normal")
    return mode || qsTr("Starting")
  }

  function passwordNvimStatusLabel() {
    const register = LockScreenService.passwordNvimRecordingRegister
    const mode = root.passwordNvimModeLabel()
    return register
      ? qsTr("Neovim · %1 · Recording @%2").arg(mode).arg(register)
      : qsTr("Neovim · %1").arg(mode)
  }

  function keyForPasswordNvim(event) {
    const specialKeys = {}
    specialKeys[Qt.Key_Backspace] = "BS"
    specialKeys[Qt.Key_Delete] = "Del"
    specialKeys[Qt.Key_Escape] = "Esc"
    specialKeys[Qt.Key_Tab] = "Tab"
    specialKeys[Qt.Key_Backtab] = "S-Tab"
    specialKeys[Qt.Key_Left] = "Left"
    specialKeys[Qt.Key_Right] = "Right"
    specialKeys[Qt.Key_Up] = "Up"
    specialKeys[Qt.Key_Down] = "Down"
    specialKeys[Qt.Key_Home] = "Home"
    specialKeys[Qt.Key_End] = "End"
    specialKeys[Qt.Key_PageUp] = "PageUp"
    specialKeys[Qt.Key_PageDown] = "PageDown"
    specialKeys[Qt.Key_Insert] = "Insert"
    specialKeys[Qt.Key_Space] = "Space"
    specialKeys[Qt.Key_Print] = "Print"
    specialKeys[Qt.Key_ScrollLock] = "ScrollLock"
    specialKeys[Qt.Key_Pause] = "Pause"
    if (event.key >= Qt.Key_F1 && event.key <= Qt.Key_F12)
      specialKeys[event.key] = "F" + (event.key - Qt.Key_F1 + 1)

    const control = (event.modifiers & Qt.ControlModifier) !== 0
    const alt = (event.modifiers & Qt.AltModifier) !== 0
    const shift = (event.modifiers & Qt.ShiftModifier) !== 0
    const meta = (event.modifiers & Qt.MetaModifier) !== 0
    const keyName = specialKeys[event.key]

    if (keyName) {
      if (keyName === "S-Tab" && !control && !alt && !meta)
        return "<S-Tab>"
      const baseKey = keyName === "S-Tab" ? "Tab" : keyName
      if (baseKey === "Tab" && shift && !control && !alt && !meta)
        return "<S-Tab>"
      const prefixes = []
      if (control) prefixes.push("C")
      if (alt) prefixes.push("A")
      if (meta) prefixes.push("D")
      if (shift && baseKey.length > 1) prefixes.push("S")
      return "<" + prefixes.concat(baseKey).join("-") + ">"
    }

    if (control || alt || meta) {
      let character = ""
      if (event.key >= Qt.Key_A && event.key <= Qt.Key_Z)
        character = String.fromCharCode(event.key).toLowerCase()
      else if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9)
        character = String.fromCharCode(event.key)
      else
        character = event.text
      if (!character)
        return ""
      const prefixes = []
      if (control) prefixes.push("C")
      if (alt) prefixes.push("A")
      if (meta) prefixes.push("D")
      if (shift) prefixes.push("S")
      return "<" + prefixes.concat(character).join("-") + ">"
    }

    if (Array.from(event.text).some(character => {
      const codepoint = character.codePointAt(0)
      return codepoint < 32 || codepoint === 127
    }))
      return ""
    return event.text || ""
  }

  function passwordNvimKeyForKeyboard(key) {
    if (key === "CR")
      return "<CR>"

    const prefixes = []
    if (root.ctrlActive) prefixes.push("C")
    if (root.altActive) prefixes.push("A")
    if (root.metaActive) prefixes.push("D")
    if (root.shiftActive) prefixes.push("S")
    return "<" + prefixes.concat(key).join("-") + ">"
  }

  function passwordPosition(column) {
    const position = Array.from(passwordInput.text)
      .slice(0, Math.max(0, Number(column) || 0)).join("").length
    return Math.min(position, Array.from(passwordInput.displayText).length)
  }

  function handlePasswordEnter() {
    if (LockScreenService.passwordNvimAvailable)
      LockScreenService.handlePasswordNvimEnter()
    else if (!LockScreenService.passwordNvimStarting)
      LockScreenService.tryUnlock()
  }

  function handlePasswordInputKey(event) {
    if (event.key === Qt.Key_Escape) {
      if (LockScreenService.passwordNvimAvailable)
        LockScreenService.sendPasswordNvimInput(
          root.keyForPasswordNvim(event) || "<Esc>"
        )
      else if (root.onScreenKeyboardVisible)
        root.onScreenKeyboardVisible = false
      event.accepted = true
      return
    }
    if (!LockScreenService.passwordNvimStarting
        && !LockScreenService.passwordNvimAvailable)
      return
    event.accepted = true
    if (LockScreenService.passwordNvimStarting)
      return
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      root.handlePasswordEnter()
      return
    }

    const keys = root.keyForPasswordNvim(event)
    if (keys)
      LockScreenService.sendPasswordNvimInput(keys)
  }

  function sendPasswordNvimSpecialKey(key) {
    if (LockScreenService.passwordNvimAvailable)
      LockScreenService.sendPasswordNvimInput(
        root.passwordNvimKeyForKeyboard(key)
      )
    root.ctrlActive = false
    root.altActive = false
    root.metaActive = false
    root.shiftActive = false
  }

  function pressBackspace() {
    if (!passwordInput.enabled)
      return
    if (LockScreenService.passwordNvimStarting)
      return
    if (LockScreenService.passwordNvimAvailable) {
      root.sendPasswordNvimSpecialKey("BS")
      return
    }
    if (passwordInput.selectedText.length > 0) {
      passwordInput.remove(passwordInput.selectionStart, passwordInput.selectionEnd)
    } else if (passwordInput.cursorPosition > 0) {
      passwordInput.remove(passwordInput.cursorPosition - 1, passwordInput.cursorPosition)
    }
    root.syncPassword()
  }

  function pressDelete() {
    if (!passwordInput.enabled)
      return
    if (LockScreenService.passwordNvimStarting)
      return
    if (LockScreenService.passwordNvimAvailable) {
      root.sendPasswordNvimSpecialKey("Del")
      return
    }
    if (passwordInput.selectedText.length > 0) {
      passwordInput.remove(passwordInput.selectionStart, passwordInput.selectionEnd)
    } else if (passwordInput.cursorPosition < passwordInput.text.length) {
      passwordInput.remove(passwordInput.cursorPosition, passwordInput.cursorPosition + 1)
    }
    root.syncPassword()
  }

  function pressKeyboardKey(key) {
    if (key === "shift") {
      root.shiftActive = !root.shiftActive
    } else if (key === "caps") {
      root.capsLockActive = !root.capsLockActive
    } else if (key === "ctrl") {
      root.ctrlActive = !root.ctrlActive
    } else if (key === "alt") {
      root.altActive = !root.altActive
    } else if (key === "meta") {
      root.metaActive = !root.metaActive
    } else if (key === "escape") {
      if (LockScreenService.passwordNvimAvailable)
        root.sendPasswordNvimSpecialKey("Esc")
      else
        root.onScreenKeyboardVisible = false
    } else if (key === "backspace") {
      root.pressBackspace()
    } else if (key === "delete") {
      root.pressDelete()
    } else if (key === "tab") {
      root.sendPasswordNvimSpecialKey("Tab")
    } else if (key === "left") {
      if (LockScreenService.passwordNvimAvailable)
        root.sendPasswordNvimSpecialKey("Left")
      else if (!LockScreenService.passwordNvimStarting)
        passwordInput.cursorPosition = Math.max(0, passwordInput.cursorPosition - 1)
    } else if (key === "right") {
      if (LockScreenService.passwordNvimAvailable)
        root.sendPasswordNvimSpecialKey("Right")
      else if (!LockScreenService.passwordNvimStarting)
        passwordInput.cursorPosition = Math.min(
          passwordInput.text.length, passwordInput.cursorPosition + 1
        )
    } else if (key === "home") {
      if (LockScreenService.passwordNvimAvailable)
        root.sendPasswordNvimSpecialKey("Home")
      else if (!LockScreenService.passwordNvimStarting)
        passwordInput.cursorPosition = 0
    } else if (key === "end") {
      if (LockScreenService.passwordNvimAvailable)
        root.sendPasswordNvimSpecialKey("End")
      else if (!LockScreenService.passwordNvimStarting)
        passwordInput.cursorPosition = passwordInput.text.length
    } else if (key === "up") {
      root.sendPasswordNvimSpecialKey("Up")
    } else if (key === "down") {
      root.sendPasswordNvimSpecialKey("Down")
    } else if (key === "pageup") {
      root.sendPasswordNvimSpecialKey("PageUp")
    } else if (key === "pagedown") {
      root.sendPasswordNvimSpecialKey("PageDown")
    } else if (key === "insert") {
      root.sendPasswordNvimSpecialKey("Insert")
    } else if (key === "print") {
      root.sendPasswordNvimSpecialKey("Print")
    } else if (key === "scroll") {
      root.sendPasswordNvimSpecialKey("ScrollLock")
    } else if (key === "pause") {
      root.sendPasswordNvimSpecialKey("Pause")
    } else if (/^f(?:[1-9]|1[0-2])$/.test(key)) {
      root.sendPasswordNvimSpecialKey(key.toUpperCase())
    } else if (key === "space") {
      root.typeKey(" ")
    } else if (key === "enter") {
      root.handlePasswordEnter()
      root.ctrlActive = false
      root.altActive = false
      root.metaActive = false
      root.shiftActive = false
    } else if (key.length === 1) {
      root.typeKey(key)
    }
  }

  function keyboardRowWeight(keys) {
    return keys.reduce((total, key) => total + (key.weight || 1), 0)
  }

  function focusPasswordInput() {
    if (!root.previewMode && root.lockSecure
        && passwordInput.enabled && passwordInput.Window.active)
      passwordInput.forceActiveFocus(Qt.OtherFocusReason)
  }

  Connections {
    target: passwordInput.Window.window

    function onActiveChanged() {
      if (passwordInput.Window.active)
        Qt.callLater(root.focusPasswordInput)
    }
  }

  onLockSecureChanged: {
    if (root.lockSecure) {
      root.shiftActive = false
      root.capsLockActive = false
      root.ctrlActive = false
      root.altActive = false
      root.metaActive = false
      root.onScreenKeyboardVisible = true
    }
    Qt.callLater(root.focusPasswordInput)
  }

  Image {
    id: backgroundImage
    z: -2
    anchors.fill: parent
    readonly property bool contentSafeBlur: SettingsData.lockScreenContentSafeBlur
    readonly property bool blurEnabled: SettingsData.lockScreenBlurEnabled
    readonly property bool unblurredWallpaperSource:
      SettingsData.lockScreenBackgroundSource === "global"
      || SettingsData.lockScreenBackgroundSource === "workspace"
    source: root.backgroundFrame && root.backgroundFrame.url
      ? root.backgroundFrame.url : ""
    fillMode: Image.Stretch
    cache: false
    asynchronous: false
    smooth: true
    visible: status === Image.Ready
      && (blurEnabled || unblurredWallpaperSource)
    layer.enabled: visible && blurEnabled
    layer.textureSize: blurEnabled && contentSafeBlur
      ? Qt.size(Math.max(1, Math.round(width / 32)),
        Math.max(1, Math.round(height / 32)))
      : Qt.size(0, 0)
    layer.effect: MultiEffect {
      blurEnabled: true
      autoPaddingEnabled: false
      blur: 1.0
      blurMax: 64
      blurMultiplier: backgroundImage.contentSafeBlur ? 4.0 : 2.5
      // Approximate Hyprlock's default background tone adjustments.
      brightness: -0.18
      contrast: -0.1083
      saturation: 0.1686
    }

    onStatusChanged: {
      if (status === Image.Error)
        console.warn("LockScreenSurface: failed to load captured background for",
          root.backgroundDisplayName)
    }
  }

  MouseArea {
    anchors.fill: parent
    z: -1
    onDoubleClicked: SettingsData.set(
      "lockScreenBlurEnabled", !SettingsData.lockScreenBlurEnabled
    )
  }

  Rectangle {
    anchors.fill: parent
    color: !backgroundImage.visible
      ? Theme.surface
      : backgroundImage.blurEnabled && backgroundImage.contentSafeBlur
        ? Theme.withAlpha(Theme.surface, 0.35)
        : "transparent"
  }

  Rectangle {
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.leftMargin: Theme.spaceXL
    anchors.topMargin: Theme.spaceXL
    width: Math.min(parent.width - Theme.spaceXL * 2,
      root.accessoryDevices.length > 0 ? 300 : 220)
    height: batteryDetails.implicitHeight + Theme.spaceM * 2
    radius: Theme.cornerRadius
    color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.7)
    border.width: 1
    border.color: Theme.withAlpha(Theme.outline, 0.35)
    visible: root.batteryLevel >= 0 || root.accessoryDevices.length > 0

    Column {
      id: batteryDetails
      anchors.fill: parent
      anchors.margins: Theme.spaceM
      spacing: Theme.spaceS

      Row {
        id: batteryInfo
        width: parent.width
        spacing: Theme.spaceM
        visible: root.batteryLevel >= 0

        Item {
          width: 66
          height: 66
          anchors.verticalCenter: parent.verticalCenter

          Canvas {
            anchors.fill: parent
            property real progress: Math.max(0, Math.min(1, root.batteryLevel / 100))
            property color accent: root.batteryLevel <= 20 && UPower.onBattery
              ? Theme.error : Theme.primary

            onProgressChanged: requestPaint()
            onAccentChanged: requestPaint()

            onPaint: {
              const context = getContext("2d")
              context.reset()
              const center = width / 2
              const radius = Math.min(width, height) / 2 - 3
              context.lineWidth = 5
              context.lineCap = "round"
              context.strokeStyle = Theme.withAlpha(Theme.outline, 0.35)
              context.beginPath()
              context.arc(center, center, radius, 0, Math.PI * 2)
              context.stroke()
              context.strokeStyle = accent
              context.beginPath()
              context.arc(center, center, radius, -Math.PI / 2,
                -Math.PI / 2 + Math.PI * 2 * progress)
              context.stroke()
            }
          }

          DmsIcon {
            anchors.centerIn: parent
            name: UPower.onBattery ? "battery_std" : "battery_charging_full"
            size: 26
            color: root.batteryLevel <= 20 && UPower.onBattery
              ? Theme.error : Theme.primary
          }
        }

        Column {
          width: parent.width - 66 - parent.spacing
          anchors.verticalCenter: parent.verticalCenter
          spacing: Theme.spaceXXS

          Text {
            text: Math.round(root.batteryLevel) + "%"
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium + 6
            font.weight: Font.Medium
          }

          Text {
            text: root.batteryStatus
            color: Theme.surfaceVariantText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }
        }
      }

      Repeater {
        model: root.accessoryDevices

        delegate: Row {
          required property var modelData
          id: accessoryRow
          width: batteryDetails.width
          spacing: Theme.spaceXS

          Item {
            id: accessoryBatteryRing
            width: Theme.spaceXL + Theme.spaceS
            height: width
            anchors.verticalCenter: parent.verticalCenter

            Canvas {
              anchors.fill: parent
              property real progress: Math.max(0, Math.min(1, modelData.percentage))
              property color accent: modelData.percentage <= 0.2
                && modelData.state !== UPowerDeviceState.Charging
                ? Theme.error
                : (modelData.state === UPowerDeviceState.Charging
                  ? Theme.primary : Theme.surfaceText)

              onProgressChanged: requestPaint()
              onAccentChanged: requestPaint()

              onPaint: {
                const context = getContext("2d")
                context.reset()
                const center = width / 2
                const radius = Math.min(width, height) / 2 - 1.5
                context.lineWidth = 2.5
                context.lineCap = "round"
                context.strokeStyle = Theme.withAlpha(Theme.outline, 0.35)
                context.beginPath()
                context.arc(center, center, radius, 0, Math.PI * 2)
                context.stroke()
                context.strokeStyle = accent
                context.beginPath()
                context.arc(center, center, radius, -Math.PI / 2,
                  -Math.PI / 2 + Math.PI * 2 * progress)
                context.stroke()
              }
            }

            DmsIcon {
              anchors.centerIn: parent
              name: root.accessoryIcon(modelData)
              size: Theme.spaceM
              color: modelData.percentage <= 0.2
                && modelData.state !== UPowerDeviceState.Charging
                ? Theme.error
                : (modelData.state === UPowerDeviceState.Charging
                  ? Theme.primary : Theme.surfaceText)
            }
          }

          Text {
            id: accessoryPercentage
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(modelData.percentage * 100) + "%"
            color: modelData.percentage <= 0.2
              && modelData.state !== UPowerDeviceState.Charging
              ? Theme.error : Theme.surfaceText
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Item {
            width: SettingsData.lockScreenShowAccessoryBatteryNames
              ? Math.max(0, accessoryRow.width - accessoryBatteryRing.width
                - accessoryPercentage.implicitWidth
                - accessoryRow.spacing * 2)
              : 0
            height: accessoryBatteryRing.height
            visible: SettingsData.lockScreenShowAccessoryBatteryNames

            Text {
              id: accessoryName
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              text: modelData.model || UPowerDeviceType.toString(modelData.type)
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              elide: Text.ElideRight
              layer.enabled: visible && !nameHover.containsMouse
              layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1.0
              }
            }

            MouseArea {
              id: nameHover
              anchors.fill: parent
              acceptedButtons: Qt.NoButton
              hoverEnabled: true
            }
          }
        }
      }
    }
  }

  Column {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.top
    anchors.topMargin: Math.max(Theme.spaceXL, parent.height * 0.16)
    spacing: Theme.spaceS

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: ClockService.timeString
      color: Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Math.min(112, root.height * 0.16)
      font.weight: Font.Light
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: ClockService.weekdayString + ", " + ClockService.dateString
      color: Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Theme.fontSizeMedium * 1.4
      visible: SettingsData.lockScreenShowDate
    }

  }

  Column {
    anchors.centerIn: parent
    width: Math.min(420, parent.width - Theme.spaceXL * 2)
    spacing: Theme.spaceM

    Rectangle {
      width: parent.width
      height: passwordInput.implicitHeight + Theme.spaceM * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      TextInput {
        id: passwordInput
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        anchors.rightMargin: Theme.spaceXL * 3 + Theme.spaceS
        focus: !root.previewMode
        enabled: !root.previewMode && (!LockScreenService.authenticating
          || LockScreenService.awaitingPamResponse
        )
        readOnly: LockScreenService.passwordNvimStarting
          || LockScreenService.passwordNvimAvailable
        cursorVisible: !LockScreenService.passwordNvimAvailable
        opacity: root.passwordNvimCommandActive ? 0 : 1
        echoMode: root.passwordVisible ? TextInput.Normal : TextInput.Password
        selectByMouse: false
        inputMethodHints: Qt.ImhSensitiveData
        color: Theme.surfaceText
        selectionColor: Theme.primary
        selectedTextColor: Theme.primaryText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMedium
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        text: root.previewMode ? "" : LockScreenService.passwordBuffer

        onTextEdited: LockScreenService.setPassword(text)
        onCursorPositionChanged: {
          if (LockScreenService.passwordNvimAvailable
              && !root.applyingNvimPasswordCursor) {
            const column = Array.from(text.slice(0, cursorPosition)).length
            LockScreenService.setPasswordNvimCursor(column)
          }
        }
        onAccepted: {
          if (!LockScreenService.passwordNvimStarting
              && !LockScreenService.passwordNvimAvailable)
            LockScreenService.tryUnlock()
        }
        Keys.onPressed: function(event) { root.handlePasswordInputKey(event) }
        onEnabledChanged: {
          if (enabled)
            Qt.callLater(root.focusPasswordInput)
        }

        TapHandler {
          enabled: !root.previewMode
          onTapped: passwordInput.forceActiveFocus(Qt.MouseFocusReason)
        }

        Connections {
          target: LockScreenService
          function onPasswordBufferChanged() {
            if (!root.previewMode
                && passwordInput.text !== LockScreenService.passwordBuffer) {
              root.applyingNvimPasswordCursor = true
              passwordInput.text = LockScreenService.passwordBuffer
              root.applyingNvimPasswordCursor = false
            }
          }
          function onPasswordNvimCursorChanged() {
            if (!root.previewMode && LockScreenService.passwordNvimAvailable) {
              const characters = Array.from(passwordInput.text)
                .slice(0, LockScreenService.passwordNvimCursor).join("")
              root.applyingNvimPasswordCursor = true
              passwordInput.cursorPosition = characters.length
              root.applyingNvimPasswordCursor = false
            }
          }
        }

        Text {
          anchors.fill: parent
          verticalAlignment: Text.AlignVCenter
          text: root.previewMode ? "Enter password"
            : (LockScreenService.passwordNvimStarting ? "Starting Neovim…"
            : (LockScreenService.awaitingPamResponse
            ? "Enter password"
            : (LockScreenService.authenticating
              ? "Authenticating…" : "Enter password")))
          color: Theme.surfaceVariantText
          font: passwordInput.font
          visible: passwordInput.text.length === 0
            && !root.passwordNvimCommandActive
            && !(LockScreenService.passwordNvimAvailable
              && passwordInput.activeFocus)
        }

        Repeater {
          model: LockScreenService.passwordNvimSelections

          delegate: Rectangle {
            required property var modelData
            readonly property int startPosition:
              root.passwordPosition(modelData.start_column)
            readonly property int endPosition:
              root.passwordPosition(modelData.end_column)
            readonly property rect startRect:
              passwordInput.positionToRectangle(startPosition)
            readonly property rect endRect:
              passwordInput.positionToRectangle(endPosition)
            x: startRect.x
            y: startRect.y
            width: Math.max(Theme.spaceXXS, endRect.x - startRect.x)
            height: Math.max(Theme.spaceM, startRect.height)
            color: Theme.withAlpha(Theme.primary, 0.28)
            visible: LockScreenService.passwordNvimAvailable
              && !root.passwordNvimCommandActive
              && passwordInput.activeFocus && Number(modelData.row) === 0
          }
        }

        Repeater {
          model: LockScreenService.passwordNvimCursors

          delegate: Rectangle {
            required property var modelData
            readonly property int textPosition:
              root.passwordPosition(modelData.column)
            readonly property rect cursorRect:
              passwordInput.positionToRectangle(textPosition)
            readonly property bool blockCursor:
              LockScreenService.passwordNvimMode.startsWith("n")
            x: cursorRect.x
            y: cursorRect.y
            width: blockCursor
              ? Math.max(Theme.spaceXXS, multiCursorCharacter.implicitWidth)
              : Theme.spaceXXS
            height: Math.max(Theme.spaceM, cursorRect.height)
            color: Theme.primary
            visible: LockScreenService.passwordNvimAvailable
              && !root.passwordNvimCommandActive
              && passwordInput.activeFocus && Number(modelData.row) === 0

            Text {
              id: multiCursorCharacter
              anchors.fill: parent
              text: passwordInput.displayText.slice(
                parent.textPosition,
                parent.textPosition + 1
              ) || " "
              color: Theme.primaryText
              font: passwordInput.font
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              visible: parent.blockCursor
            }
          }
        }

        Rectangle {
          readonly property rect cursorRect:
            passwordInput.positionToRectangle(Math.min(
              passwordInput.cursorPosition,
              Array.from(passwordInput.displayText).length
            ))
          readonly property bool blockCursor:
            LockScreenService.passwordNvimMode.startsWith("n")
          x: cursorRect.x
          y: cursorRect.y
          width: blockCursor
            ? Math.max(Theme.spaceXXS, nvimCursorCharacter.implicitWidth)
            : Theme.spaceXXS
          height: Math.max(Theme.spaceM, cursorRect.height)
          color: Theme.primary
          visible: LockScreenService.passwordNvimAvailable
            && !root.passwordNvimCommandActive
            && passwordInput.activeFocus

          Text {
            id: nvimCursorCharacter
            anchors.fill: parent
            text: passwordInput.displayText.slice(
              passwordInput.cursorPosition,
              passwordInput.cursorPosition + 1
            ) || " "
            color: Theme.primaryText
            font: passwordInput.font
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            visible: parent.blockCursor
          }
        }
      }

      Text {
        id: passwordNvimCommandPrefix
        anchors.left: parent.left
        anchors.leftMargin: Theme.spaceM
        anchors.verticalCenter: parent.verticalCenter
        text: LockScreenService.passwordNvimCommandType
        color: Theme.primary
        font: passwordInput.font
        visible: root.passwordNvimCommandActive
      }

      TextInput {
        id: passwordNvimCommandInput
        anchors.left: passwordNvimCommandPrefix.right
        anchors.right: parent.right
        anchors.rightMargin: Theme.spaceXL * 3 + Theme.spaceS
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Theme.spaceM
        anchors.bottomMargin: Theme.spaceM
        text: LockScreenService.passwordNvimCommandLine
        readonly property int nvimCursorPosition: Array.from(text)
          .slice(0, LockScreenService.passwordNvimCommandPosition)
          .join("").length
        cursorPosition: Math.min(
          text.length, nvimCursorPosition
        )
        readOnly: true
        cursorVisible: false
        echoMode: root.passwordVisible ? TextInput.Normal : TextInput.Password
        color: Theme.surfaceText
        font: passwordInput.font
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        visible: root.passwordNvimCommandActive

        Rectangle {
          readonly property rect cursorRect:
            passwordNvimCommandInput.positionToRectangle(
              passwordNvimCommandInput.cursorPosition
            )
          x: cursorRect.x
          y: cursorRect.y
          width: Theme.spaceXXS
          height: Math.max(Theme.spaceM, cursorRect.height)
          color: Theme.primary
        }
      }

      MouseArea {
        anchors.right: parent.right
        anchors.rightMargin: Theme.spaceXL * 2 + Theme.spaceS
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.spaceXL
        height: parent.height - Theme.spaceM * 2
        visible: !root.previewMode
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          root.onScreenKeyboardVisible = !root.onScreenKeyboardVisible
          passwordInput.forceActiveFocus(Qt.MouseFocusReason)
        }

        DmsIcon {
          anchors.centerIn: parent
          name: root.onScreenKeyboardVisible ? "keyboard_hide" : "keyboard"
          size: Theme.spaceL
          color: root.onScreenKeyboardVisible
            ? Theme.primary : Theme.surfaceVariantText
        }
      }

      MouseArea {
        anchors.right: parent.right
        anchors.rightMargin: Theme.spaceM
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.spaceXL * 2
        height: parent.height - Theme.spaceM * 2
        enabled: passwordInput.enabled && !root.previewMode
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          root.passwordVisible = !root.passwordVisible
          passwordInput.forceActiveFocus(Qt.MouseFocusReason)
        }

        DmsIcon {
          anchors.centerIn: parent
          name: root.passwordVisible ? "visibility_off" : "visibility"
          size: Theme.spaceL
          color: Theme.primary
        }
      }
    }

    Text {
      width: parent.width
      visible: LockScreenService.passwordNvimStarting
        || LockScreenService.passwordNvimAvailable
      text: LockScreenService.passwordNvimStarting
        ? qsTr("Neovim · Starting")
        : root.passwordNvimStatusLabel()
      color: LockScreenService.passwordNvimAvailable
        ? Theme.primary : Theme.surfaceVariantText
      font.family: Theme.fontFamily
      font.pixelSize: Theme.fontSizeSmall
      horizontalAlignment: Text.AlignHCenter
    }

    Row {
      width: parent.width
      height: Theme.spaceXL + Theme.spaceS
      spacing: Theme.spaceS

      Rectangle {
        width: (parent.width - parent.spacing) * 0.66
        height: parent.height
        radius: Theme.cornerRadius
        color: Theme.primary
        opacity: !root.previewMode && LockScreenService.authenticating ? 0.55 : 1

        Text {
          anchors.centerIn: parent
          text: root.previewMode ? "Unlock"
            : (LockScreenService.awaitingPamResponse ? "Continue"
              : (LockScreenService.authenticating ? "Authenticating…" : "Unlock"))
          color: Theme.primaryText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          font.weight: Font.DemiBold
        }

        MouseArea {
          anchors.fill: parent
          enabled: !root.previewMode && (!LockScreenService.authenticating
            || LockScreenService.awaitingPamResponse
          )
          cursorShape: Qt.PointingHandCursor
          onClicked: LockScreenService.tryUnlock()
        }
      }

      Rectangle {
        width: (parent.width - parent.spacing) * 0.34
        height: parent.height
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.9)
        visible: SettingsData.lockScreenShowNotificationCount
          && NotificationService.count > 0

        Text {
          anchors.centerIn: parent
          text: NotificationService.count + " notifications"
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
        }
      }
    }

    Text {
      width: parent.width
      visible: !root.previewMode
        && (LockScreenService.statusMessage !== ""
          || LockScreenService.passwordNvimError !== ""
          || LockScreenService.passwordNvimCommandMessage !== "")
      text: LockScreenService.passwordNvimCommandMessage !== ""
        ? LockScreenService.passwordNvimCommandMessage
        : (LockScreenService.statusMessage !== ""
          ? LockScreenService.statusMessage : LockScreenService.passwordNvimError)
      color: LockScreenService.authError
        || LockScreenService.passwordNvimError !== ""
        || LockScreenService.passwordNvimCommandMessage !== ""
        ? Theme.error : Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Theme.fontSizeSmall
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
    }

    Rectangle {
      width: parent.width
      visible: SettingsData.lockScreenShowMediaPlayer
        && root.activePlayer !== null
      height: mediaRow.implicitHeight + Theme.spaceM * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      Row {
        id: mediaRow
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS

        Column {
          width: parent.width - Theme.spaceXL * 3 - parent.spacing * 3
          anchors.verticalCenter: parent.verticalCenter
          spacing: Theme.spaceXXS

          Text {
            width: parent.width
            text: root.activePlayer
              ? (root.activePlayer.trackTitle || "Unknown track") : ""
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            text: root.activePlayer
              ? (root.activePlayer.trackArtist || "Unknown artist") : ""
            color: Theme.surfaceVariantText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
          }
        }

        MouseArea {
          width: Theme.spaceXL
          height: Theme.spaceXL
          anchors.verticalCenter: parent.verticalCenter
          enabled: !root.previewMode && root.activePlayer !== null
            && root.activePlayer.canGoPrevious
          onClicked: root.activePlayer.previous()

          DmsIcon {
            anchors.centerIn: parent
            name: "skip_previous"
            color: Theme.surfaceText
          }
        }

        MouseArea {
          width: Theme.spaceXL
          height: Theme.spaceXL
          anchors.verticalCenter: parent.verticalCenter
          enabled: !root.previewMode && root.activePlayer !== null
            && root.activePlayer.canGoNext
          onClicked: root.activePlayer.next()

          DmsIcon {
            anchors.centerIn: parent
            name: "skip_next"
            color: Theme.surfaceText
          }
        }

        MouseArea {
          width: Theme.spaceXL
          height: Theme.spaceXL
          anchors.verticalCenter: parent.verticalCenter
          enabled: !root.previewMode && root.activePlayer !== null
            && root.activePlayer.canTogglePlaying
          onClicked: root.activePlayer.togglePlaying()

          DmsIcon {
            anchors.centerIn: parent
            name: root.activePlayer !== null && root.activePlayer.isPlaying
              ? "pause" : "play_arrow"
            color: Theme.primary
          }
        }
      }
    }
  }

  Column {
    id: onScreenKeyboard
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: powerActions.top
    anchors.bottomMargin: Theme.spaceM
    width: Math.min(960, parent.width - Theme.spaceXL * 2)
    spacing: Theme.spaceXS
    visible: root.lockSecure && root.onScreenKeyboardVisible
    readonly property real keyHeight: Math.min(
      Theme.spaceXL + Theme.spaceS, parent.height / 28
    )
    readonly property real navigationWidth:
      (width - Theme.spaceM) * 0.18
    readonly property real mainWidth:
      width - navigationWidth - Theme.spaceM

    Component {
      id: keyboardKeyComponent

      Rectangle {
        required property var modelData
        width: (parent.width - parent.spacing * (parent.keyCount - 1))
          * (modelData.weight || 1) / parent.weightTotal
        height: parent.keyHeight
        radius: Theme.cornerRadius
        opacity: modelData.enabled === false ? 0 : 1
        color: root.keyboardKeyActive(modelData.key)
          ? Theme.withAlpha(Theme.primary, 0.32)
          : (keyboardKeyMouse.containsMouse
            ? Theme.withAlpha(Theme.primary, 0.2)
            : Theme.withAlpha(Theme.surfaceContainer, 0.94))
        border.width: 1
        border.color: root.keyboardKeyActive(modelData.key)
          ? Theme.primary : Theme.outlineVariant

        Text {
          anchors.centerIn: parent
          width: parent.width - Theme.spaceXS
          text: root.keyboardLabel(modelData)
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: modelData.label && modelData.label.length > 4
            ? Theme.fontSizeSmall - 2 : Theme.fontSizeSmall
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
        }

        MouseArea {
          id: keyboardKeyMouse
          anchors.fill: parent
          enabled: passwordInput.enabled && modelData.enabled !== false
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            passwordInput.forceActiveFocus(Qt.MouseFocusReason)
            root.pressKeyboardKey(modelData.key)
          }
        }
      }
    }

    Row {
      width: onScreenKeyboard.width
      spacing: Theme.spaceM

      Row {
        id: functionKeyRow
        width: onScreenKeyboard.mainWidth
        spacing: Theme.spaceXXS
        property int keyCount: root.functionKeys.length
        property real weightTotal: root.keyboardRowWeight(root.functionKeys)
        property real keyHeight: onScreenKeyboard.keyHeight

        Repeater {
          model: root.functionKeys
          delegate: keyboardKeyComponent
        }
      }

      Item {
        width: onScreenKeyboard.navigationWidth
        height: onScreenKeyboard.keyHeight
      }
    }

    Row {
      width: onScreenKeyboard.width
      spacing: Theme.spaceM

      Column {
        id: mainKeyboard
        width: onScreenKeyboard.mainWidth
        spacing: Theme.spaceXXS

        Repeater {
          model: root.mainKeyboardRows

          delegate: Row {
            required property var modelData
            width: mainKeyboard.width
            spacing: Theme.spaceXXS
            property int keyCount: modelData.length
            property real weightTotal: root.keyboardRowWeight(modelData)
            property real keyHeight: onScreenKeyboard.keyHeight

            Repeater {
              model: parent.modelData
              delegate: keyboardKeyComponent
            }
          }
        }
      }

      Column {
        id: navigationKeyboard
        width: onScreenKeyboard.navigationWidth
        spacing: Theme.spaceXXS

        Repeater {
          model: root.navigationRows

          delegate: Row {
            required property var modelData
            width: navigationKeyboard.width
            spacing: Theme.spaceXXS
            property int keyCount: modelData.length
            property real weightTotal: root.keyboardRowWeight(modelData)
            property real keyHeight: onScreenKeyboard.keyHeight

            Repeater {
              model: parent.modelData
              delegate: keyboardKeyComponent
            }
          }
        }
      }
    }
  }

  Row {
    id: powerActions
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Theme.spaceXL
    spacing: Theme.spaceS

    Repeater {
      model: [
        { label: "Suspend", action: "suspend", icon: "bedtime" },
        { label: "Restart", action: "reboot", icon: "restart_alt" },
        { label: "Power off", action: "poweroff", icon: "power_settings_new" }
      ]

      delegate: Rectangle {
        required property var modelData
        width: powerLabel.implicitWidth + Theme.spaceM * 2
        height: Theme.spaceXL + Theme.spaceS
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainer, 0.85)

        Text {
          id: powerLabel
          anchors.centerIn: parent
          text: modelData.label
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
        }

        MouseArea {
          anchors.fill: parent
          enabled: !root.previewMode
          cursorShape: Qt.PointingHandCursor
          onClicked: LockScreenService.powerAction(modelData.action)
        }
      }
    }
  }

  Text {
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: Theme.spaceM
    text: root.previewMode ? "PREVIEW - session is not locked"
      : (root.lockSecure ? "Session locked" : "Securing session…")
    color: Theme.withAlpha(Theme.surfaceText, 0.8)
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeSmall
  }
}
