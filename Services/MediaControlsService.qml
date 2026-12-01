pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Common
import qs.Services
import "WallpaperShortcutConfig.js" as ShortcutConfig

Singleton {
  id: root

  readonly property var shortcutDefinitions: [
    { id: "volume-up", setting: "mediaVolumeUpShortcut", label: qsTr("Volume up"), defaultShortcut: "XF86AudioRaiseVolume", action: "volumeUp", repeating: true },
    { id: "volume-down", setting: "mediaVolumeDownShortcut", label: qsTr("Volume down"), defaultShortcut: "XF86AudioLowerVolume", action: "volumeDown", repeating: true },
    { id: "volume-mute", setting: "mediaVolumeMuteShortcut", label: qsTr("Mute output"), defaultShortcut: "XF86AudioMute", action: "volumeMute", repeating: false },
    { id: "mic-mute", setting: "mediaMicMuteShortcut", label: qsTr("Mute microphone"), defaultShortcut: "XF86AudioMicMute", action: "micMute", repeating: false },
    { id: "brightness-up", setting: "mediaBrightnessUpShortcut", label: qsTr("Screen brightness up"), defaultShortcut: "XF86MonBrightnessUp", action: "brightnessUp", repeating: true },
    { id: "brightness-down", setting: "mediaBrightnessDownShortcut", label: qsTr("Screen brightness down"), defaultShortcut: "XF86MonBrightnessDown", action: "brightnessDown", repeating: true },
    { id: "keyboard-brightness-up", setting: "mediaKeyboardBrightnessUpShortcut", label: qsTr("Keyboard brightness up"), defaultShortcut: "XF86KbdBrightnessUp", action: "keyboardBrightnessUp", repeating: true },
    { id: "keyboard-brightness-down", setting: "mediaKeyboardBrightnessDownShortcut", label: qsTr("Keyboard brightness down"), defaultShortcut: "XF86KbdBrightnessDown", action: "keyboardBrightnessDown", repeating: true },
    { id: "media-previous", setting: "mediaPreviousShortcut", label: qsTr("Previous track"), defaultShortcut: "XF86AudioPrev", action: "mediaPrevious", repeating: false },
    { id: "media-play-pause", setting: "mediaPlayPauseShortcut", label: qsTr("Play / pause"), defaultShortcut: "XF86AudioPlay", action: "mediaPlayPause", repeating: false },
    { id: "media-pause", setting: "mediaPauseShortcut", label: qsTr("Pause"), defaultShortcut: "XF86AudioPause", action: "mediaPlayPause", repeating: false },
    { id: "media-next", setting: "mediaNextShortcut", label: qsTr("Next track"), defaultShortcut: "XF86AudioNext", action: "mediaNext", repeating: false }
  ]

  property var pendingShortcuts: ({})
  property var activeShortcuts: ({})
  property var shortcutStatuses: ({})
  property var shortcutStatusErrors: ({})
  property bool shortcutCaptureActive: false
  property string shortcutCaptureAction: ""
  property bool shortcutCheckPending: false
  property bool shortcutApplyPending: false
  property string requestedShortcut: ""
  property string requestedShortcutAction: ""
  property bool bindingsSuspended: false

  property string osdType: ""
  property string osdTitle: ""
  property string osdDetail: ""
  property string osdIcon: ""
  property int osdValue: -1
  property bool audioStateReady: false

  property bool brightnessCtlAvailable: false
  property string screenBrightnessDevice: ""
  property string keyboardBrightnessDevice: ""
  property var brightnessQueue: []
  property var currentBrightnessJob: null

  function definition(id) {
    return root.shortcutDefinitions.find(item => item.id === id) || null
  }

  function configuredShortcut(id) {
    const item = root.definition(id)
    if (!item)
      return ""
    return SettingsData[item.setting] || item.defaultShortcut
  }

  function shortcutPending(id) {
    return root.pendingShortcuts[id] || root.configuredShortcut(id)
  }

  function shortcutStatus(id) {
    return root.shortcutStatuses[id] || qsTr("Shortcut is starting.")
  }

  function shortcutStatusIsError(id) {
    return root.shortcutStatusErrors[id] === true
  }

  function shortcutBusy() {
    return root.shortcutCaptureActive
      || root.shortcutCheckPending
      || root.shortcutApplyPending
  }

  function setPendingShortcut(id, value) {
    const next = Object.assign({}, root.pendingShortcuts)
    next[id] = value
    root.pendingShortcuts = next
  }

  function setShortcutStatus(id, message, isError) {
    const statuses = Object.assign({}, root.shortcutStatuses)
    const errors = Object.assign({}, root.shortcutStatusErrors)
    statuses[id] = message
    errors[id] = isError
    root.shortcutStatuses = statuses
    root.shortcutStatusErrors = errors
  }

  function canonicalShortcut(value) {
    const parts = String(value || "").trim().split(/\s*\+\s*/)
    if (parts.length < 1 || parts.length > 5)
      return ""

    const keyInput = parts.pop()
    const hardwareKeys = {
      XF86AUDIORAISEVOLUME: "XF86AudioRaiseVolume",
      XF86AUDIOLOWERVOLUME: "XF86AudioLowerVolume",
      XF86AUDIOMUTE: "XF86AudioMute",
      XF86AUDIOMICMUTE: "XF86AudioMicMute",
      XF86MONBRIGHTNESSUP: "XF86MonBrightnessUp",
      XF86MONBRIGHTNESSDOWN: "XF86MonBrightnessDown",
      XF86KDBRIGHTNESSUP: "XF86KbdBrightnessUp",
      XF86KDBRIGHTNESSDOWN: "XF86KbdBrightnessDown",
      XF86AUDIOPREV: "XF86AudioPrev",
      XF86AUDIOPLAY: "XF86AudioPlay",
      XF86AUDIOPAUSE: "XF86AudioPause",
      XF86AUDIONEXT: "XF86AudioNext"
    }
    const upperKey = keyInput.toUpperCase()
    let key = hardwareKeys[upperKey] || ""
    if (!key && /^(?:[A-Z]|[0-9]|F(?:[1-9]|1[0-2]))$/.test(upperKey))
      key = upperKey
    if (!key && upperKey === "TAB")
      key = "Tab"
    if (!key && upperKey === "GRAVE")
      key = "grave"
    if (!key)
      return ""

    const supported = ["SUPER", "CTRL", "ALT", "SHIFT"]
    const modifiers = []
    for (const part of parts) {
      const modifier = part.toUpperCase()
      if (supported.indexOf(modifier) === -1
          || modifiers.indexOf(modifier) !== -1)
        return ""
      modifiers.push(modifier)
    }
    if (modifiers.length === 0 && !key.startsWith("XF86"))
      return ""

    return supported.filter(modifier => modifiers.indexOf(modifier) !== -1)
      .concat([key]).join(" + ")
  }

  function luaString(value) {
    return JSON.stringify(String(value))
  }

  function shellQuote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'"
  }

  function dispatchLua(statement) {
    Hyprland.dispatch("function() " + statement + " end")
  }

  function bindingRegistryKey(id) {
    return "media-controls:" + String(id)
  }

  function unbindShortcut(id) {
    const registry = "_G.__myquickshell_media_control_bindings"
    const key = root.luaString(root.bindingRegistryKey(id))
    root.dispatchLua(
      "local registry = " + registry + "; "
        + "local binding = registry and registry[" + key + "]; "
        + "if binding then binding:remove(); registry[" + key + "] = nil end"
    )
  }

  function bindShortcut(item, shortcut) {
    const command = "qs -p " + root.shellQuote(Quickshell.shellDir)
      + " ipc call media-controls " + item.action
    const flags = "locked = true"
      + (item.repeating ? ", repeating = true" : "")
      + ", description = " + root.luaString("MyQuickshell " + item.label)
    const registry = "_G.__myquickshell_media_control_bindings"
    const key = root.luaString(root.bindingRegistryKey(item.id))
    root.dispatchLua("local registry = " + registry + " or {}; "
      + registry + " = registry; "
      + "local previous = registry[" + key + "]; "
      + "if previous then previous:remove() end; "
      + "registry[" + key + "] = hl.bind("
      + root.luaString(shortcut)
      + ", hl.dsp.exec_cmd(" + root.luaString(command) + ")"
      + ", { " + flags + " })")
  }

  function clearBindings() {
    for (const id in root.activeShortcuts)
      root.unbindShortcut(id)
    root.activeShortcuts = ({})
  }

  function suspendBindings() {
    root.clearBindings()
    root.bindingsSuspended = true
  }

  function restoreConfiguredShortcuts(force, resetPending) {
    if (!SettingsData._hasLoaded || root.shortcutCheckPending
        || root.shortcutApplyPending)
      return
    if (WorkspacesService.backend !== "hyprland") {
      for (const item of root.shortcutDefinitions)
        root.setShortcutStatus(
          item.id,
          qsTr("Hardware shortcuts require a Hyprland session."),
          true
        )
      return
    }
    if (force || root.bindingsSuspended)
      root.clearBindings()

    const active = Object.assign({}, root.activeShortcuts)
    const assigned = []
    for (const item of root.shortcutDefinitions) {
      const shortcut = root.canonicalShortcut(root.configuredShortcut(item.id))
      if (resetPending || root.pendingShortcuts[item.id] === undefined)
        root.setPendingShortcut(item.id, shortcut || root.configuredShortcut(item.id))
      if (!shortcut) {
        root.setShortcutStatus(item.id, qsTr("The saved shortcut is invalid."), true)
        continue
      }
      if (assigned.indexOf(shortcut) !== -1) {
        root.setShortcutStatus(item.id, qsTr("This shortcut is already assigned to another hardware action."), true)
        continue
      }
      assigned.push(shortcut)
      if (!force && active[item.id] === shortcut) {
        root.setShortcutStatus(item.id, qsTr("Applied: %1").arg(shortcut), false)
        continue
      }
      if (active[item.id])
        root.unbindShortcut(item.id)
      root.bindShortcut(item, shortcut)
      active[item.id] = shortcut
      root.setShortcutStatus(item.id, qsTr("Applied: %1").arg(shortcut), false)
    }
    root.activeShortcuts = active
    root.bindingsSuspended = false
  }

  function beginShortcutCapture(id) {
    if (root.shortcutCheckPending || root.shortcutApplyPending)
      return
    if (!root.definition(id))
      return
    root.suspendBindings()
    root.shortcutCaptureAction = id
    root.shortcutCaptureActive = true
    root.setShortcutStatus(
      id,
      qsTr("Press a hardware key, or a modifier plus a key. Esc cancels."),
      false
    )
  }

  function cancelShortcutCapture() {
    const id = root.shortcutCaptureAction
    root.shortcutCaptureActive = false
    root.shortcutCaptureAction = ""
    root.restoreConfiguredShortcuts(true, true)
    if (id)
      root.setShortcutStatus(id, qsTr("Shortcut capture canceled."), false)
  }

  function captureShortcut(keyCode, modifiers) {
    if (!root.shortcutCaptureActive)
      return false
    if (keyCode === Qt.Key_Escape) {
      root.cancelShortcutCapture()
      return true
    }

    let key = ""
    switch (keyCode) {
    case Qt.Key_VolumeUp: key = "XF86AudioRaiseVolume"; break
    case Qt.Key_VolumeDown: key = "XF86AudioLowerVolume"; break
    case Qt.Key_VolumeMute: key = "XF86AudioMute"; break
    case Qt.Key_MicMute: key = "XF86AudioMicMute"; break
    case Qt.Key_MonBrightnessUp: key = "XF86MonBrightnessUp"; break
    case Qt.Key_MonBrightnessDown: key = "XF86MonBrightnessDown"; break
    case Qt.Key_KeyboardBrightnessUp: key = "XF86KbdBrightnessUp"; break
    case Qt.Key_KeyboardBrightnessDown: key = "XF86KbdBrightnessDown"; break
    case Qt.Key_MediaPrevious: key = "XF86AudioPrev"; break
    case Qt.Key_MediaPlay: key = "XF86AudioPlay"; break
    case Qt.Key_MediaPause: key = "XF86AudioPause"; break
    case Qt.Key_MediaTogglePlayPause: key = "XF86AudioPlay"; break
    case Qt.Key_MediaNext: key = "XF86AudioNext"; break
    }
    if (!key && keyCode >= Qt.Key_A && keyCode <= Qt.Key_Z)
      key = String.fromCharCode(keyCode)
    else if (!key && keyCode >= Qt.Key_0 && keyCode <= Qt.Key_9)
      key = String.fromCharCode(keyCode)
    else if (!key && keyCode >= Qt.Key_F1 && keyCode <= Qt.Key_F12)
      key = "F" + (keyCode - Qt.Key_F1 + 1)
    else if (!key && keyCode === Qt.Key_Tab)
      key = "Tab"
    else if (!key && keyCode === Qt.Key_QuoteLeft)
      key = "grave"
    if (!key)
      return true

    const parts = []
    if ((modifiers & Qt.MetaModifier) !== 0) parts.push("SUPER")
    if ((modifiers & Qt.ControlModifier) !== 0) parts.push("CTRL")
    if ((modifiers & Qt.AltModifier) !== 0) parts.push("ALT")
    if ((modifiers & Qt.ShiftModifier) !== 0) parts.push("SHIFT")
    parts.push(key)
    const capturedShortcut = root.canonicalShortcut(parts.join(" + "))
    if (!capturedShortcut) {
      root.setShortcutStatus(
        root.shortcutCaptureAction,
        qsTr("Use a supported hardware key, or add a modifier to letters, numbers, and function keys."),
        true
      )
      return true
    }

    const id = root.shortcutCaptureAction
    root.shortcutCaptureActive = false
    root.shortcutCaptureAction = ""
    root.restoreConfiguredShortcuts(true)
    root.setPendingShortcut(id, capturedShortcut)
    root.setShortcutStatus(
      id,
      qsTr("Captured %1. Apply it to check for conflicts.")
        .arg(capturedShortcut),
      false
    )
    return true
  }

  function applyShortcut(id) {
    if (!root.definition(id))
      return false
    if (root.shortcutCaptureActive) {
      root.setShortcutStatus(id, qsTr("Finish or cancel shortcut capture first."), true)
      return false
    }
    if (root.shortcutCheckPending || root.shortcutApplyPending)
      return false

    const shortcut = root.canonicalShortcut(root.shortcutPending(id))
    if (!shortcut) {
      root.setShortcutStatus(id, qsTr("Choose a supported shortcut."), true)
      return false
    }
    root.setPendingShortcut(id, shortcut)
    if (root.activeShortcuts[id] === shortcut) {
      root.setShortcutStatus(id, qsTr("That shortcut is already applied."), false)
      return true
    }
    for (const otherId in root.activeShortcuts) {
      if (otherId !== id && root.activeShortcuts[otherId] === shortcut) {
        root.setShortcutStatus(id, qsTr("This shortcut is already assigned to another hardware action."), true)
        return false
      }
    }
    if (WorkspacesService.backend !== "hyprland") {
      root.setShortcutStatus(id, qsTr("Hardware shortcuts require a Hyprland session."), true)
      return false
    }

    root.requestedShortcut = shortcut
    root.requestedShortcutAction = id
    root.shortcutApplyPending = true
    root.shortcutCheckPending = true
    root.suspendBindings()
    root.setShortcutStatus(id, qsTr("Checking Hyprland shortcuts…"), false)
    bindCheckProcess.running = true
    return true
  }

  function failShortcutApply(message) {
    const id = root.requestedShortcutAction
    root.shortcutCheckPending = false
    root.shortcutApplyPending = false
    root.restoreConfiguredShortcuts(true, true)
    root.setPendingShortcut(id, root.requestedShortcut)
    root.setShortcutStatus(id, message, true)
  }

  function activateRequestedShortcut() {
    const item = root.definition(root.requestedShortcutAction)
    const update = {}
    update[item.setting] = root.requestedShortcut
    if (!SettingsData.setMany(update)) {
      root.shortcutCheckPending = false
      root.shortcutApplyPending = false
      root.restoreConfiguredShortcuts(true)
      root.setShortcutStatus(
        item.id,
        qsTr("The shortcut could not be saved; the previous bindings were restored."),
        true
      )
      return
    }

    root.shortcutCheckPending = false
    root.shortcutApplyPending = false
    root.setPendingShortcut(item.id, root.requestedShortcut)
    root.restoreConfiguredShortcuts(true)
    root.setShortcutStatus(
      item.id,
      qsTr("Applied: %1").arg(root.requestedShortcut),
      false
    )
  }

  function showOSD(type, title, detail, icon, value) {
    root.osdType = type
    root.osdTitle = title
    root.osdDetail = detail
    root.osdIcon = icon
    root.osdValue = value
    osdTimer.restart()
  }

  function showVolumeOSD() {
    const sink = Pipewire.defaultAudioSink
    const audio = sink ? sink.audio : null
    if (!audio) {
      root.showOSD("volume", qsTr("Audio output unavailable"), "", "volume_off", -1)
      return
    }
    const muted = audio.muted
    const percent = Math.max(0, Math.min(100, Math.round(audio.volume * 100)))
    root.showOSD(
      "volume",
      muted ? qsTr("Muted") : qsTr("Output volume"),
      muted ? qsTr("Audio is muted") : qsTr("%1%").arg(percent),
      muted ? "volume_off" : percent < 34 ? "volume_down" : "volume_up",
      percent
    )
  }

  function changeVolume(delta) {
    const sink = Pipewire.defaultAudioSink
    const audio = sink ? sink.audio : null
    if (!audio) {
      root.showVolumeOSD()
      return
    }
    if (delta > 0 && audio.muted)
      audio.muted = false
    audio.volume = Math.max(0, Math.min(1, audio.volume + delta))
    Qt.callLater(root.showVolumeOSD)
  }

  function toggleOutputMute() {
    const sink = Pipewire.defaultAudioSink
    const audio = sink ? sink.audio : null
    if (!audio) {
      root.showVolumeOSD()
      return
    }
    audio.muted = !audio.muted
    Qt.callLater(root.showVolumeOSD)
  }

  function toggleMicrophoneMute() {
    const source = Pipewire.defaultAudioSource
    const audio = source ? source.audio : null
    if (!audio) {
      root.showOSD("microphone", qsTr("Microphone unavailable"), "", "mic_off", -1)
      return
    }
    audio.muted = !audio.muted
    root.showOSD(
      "microphone",
      audio.muted ? qsTr("Microphone muted") : qsTr("Microphone on"),
      "",
      audio.muted ? "mic_off" : "mic",
      -1
    )
  }

  function mediaPlayer() {
    const players = Mpris.players ? Mpris.players.values : []
    return players.find(player => player && player.isPlaying) || players[0] || null
  }

  function controlMedia(action) {
    const player = root.mediaPlayer()
    if (!player) {
      root.showOSD("media", qsTr("No media player"), "", "music_note", -1)
      return
    }
    if (action === "mediaPlayPause") {
      if (!player.canTogglePlaying)
        return
      player.togglePlaying()
    } else if (action === "mediaPrevious") {
      if (!player.canGoPrevious)
        return
      player.previous()
    } else if (action === "mediaNext") {
      if (!player.canGoNext)
        return
      player.next()
    }
    const title = String(player.trackTitle || "").trim()
    const artist = String(player.trackArtist || "").trim()
    root.showOSD(
      "media",
      action === "mediaPrevious" ? qsTr("Previous track")
        : action === "mediaNext" ? qsTr("Next track")
        : player.isPlaying ? qsTr("Playing") : qsTr("Paused"),
      [title, artist].filter(value => value).join(" - "),
      action === "mediaPrevious" ? "skip_previous"
        : action === "mediaNext" ? "skip_next"
        : player.isPlaying ? "pause" : "play_arrow",
      -1
    )
  }

  function adjustBrightness(kind, delta, actionId) {
    const device = kind === "keyboard"
      ? root.keyboardBrightnessDevice : root.screenBrightnessDevice
    if (!root.brightnessCtlAvailable || !device) {
      root.setShortcutStatus(
        actionId,
        kind === "keyboard"
          ? qsTr("No keyboard backlight device was found.")
          : qsTr("No screen brightness device was found."),
        true
      )
      root.showOSD(
        kind === "keyboard" ? "keyboard-brightness" : "brightness",
        qsTr("Brightness control unavailable"),
        "",
        kind === "keyboard" ? "keyboard" : "brightness_6",
        -1
      )
      return
    }

    const queue = root.brightnessQueue.slice()
    queue.push({
      kind: kind,
      device: device,
      delta: delta,
      actionId: actionId
    })
    root.brightnessQueue = queue
    root.runNextBrightnessJob()
  }

  function runNextBrightnessJob() {
    if (brightnessSetProcess.running || brightnessInfoProcess.running
        || root.currentBrightnessJob || root.brightnessQueue.length === 0)
      return
    const queue = root.brightnessQueue.slice()
    root.currentBrightnessJob = queue.shift()
    root.brightnessQueue = queue
    const amount = root.currentBrightnessJob.kind === "keyboard" ? "1" : "5%"
    const setting = root.currentBrightnessJob.delta > 0
      ? "+" + amount : amount + "-"
    brightnessSetProcess.command = [
      "brightnessctl", "-d", root.currentBrightnessJob.device, "set", setting
    ]
    brightnessSetProcess.running = true
  }

  function finishBrightnessJob(exitCode, errorText) {
    const job = root.currentBrightnessJob
    root.currentBrightnessJob = null
    if (!job)
      return
    if (exitCode !== 0) {
      const detail = String(errorText || "").trim()
      const message = detail
        ? qsTr("Brightness change failed: %1").arg(detail)
        : qsTr("Brightness change failed.")
      root.setShortcutStatus(job.actionId, message, true)
      console.warn("MediaControlsService:", message)
      root.runNextBrightnessJob()
      return
    }
    brightnessInfoProcess.command = [
      "brightnessctl", "-m", "-d", job.device, "info"
    ]
    root.currentBrightnessJob = job
    brightnessInfoProcess.running = true
  }

  function finishBrightnessInfo(exitCode, output, errorText) {
    const job = root.currentBrightnessJob
    root.currentBrightnessJob = null
    if (job && exitCode === 0) {
      const fields = String(output || "").trim().split(",")
      const value = fields.length >= 5
        ? Math.max(0, Math.min(100, parseInt(fields[3], 10))) : NaN
      if (Number.isFinite(value)) {
        const keyboard = job.kind === "keyboard"
        root.showOSD(
          keyboard ? "keyboard-brightness" : "brightness",
          keyboard ? qsTr("Keyboard brightness") : qsTr("Screen brightness"),
          qsTr("%1%").arg(value),
          keyboard ? "keyboard" : "brightness_6",
          value
        )
        const shortcut = root.activeShortcuts[job.actionId]
          || root.configuredShortcut(job.actionId)
        root.setShortcutStatus(
          job.actionId,
          qsTr("Applied: %1").arg(shortcut),
          false
        )
      } else {
        root.setShortcutStatus(job.actionId, qsTr("Could not read the brightness level."), true)
      }
    } else if (job) {
      const detail = String(errorText || "").trim()
      root.setShortcutStatus(
        job.actionId,
        detail ? qsTr("Could not read the brightness level: %1").arg(detail)
          : qsTr("Could not read the brightness level."),
        true
      )
    }
    root.runNextBrightnessJob()
  }

  function discoverBrightnessDevices(output, exitCode, errorText) {
    root.brightnessCtlAvailable = exitCode === 0
    root.screenBrightnessDevice = ""
    root.keyboardBrightnessDevice = ""
    if (exitCode !== 0) {
      const detail = String(errorText || "").trim()
      console.warn(
        "MediaControlsService: brightnessctl is unavailable.",
        detail
      )
      return
    }
    const expression = /Device '([^']+)' of class '([^']+)'/g
    let match
    while ((match = expression.exec(String(output || ""))) !== null) {
      const name = match[1]
      const deviceClass = match[2]
      if (!root.screenBrightnessDevice && deviceClass === "backlight")
        root.screenBrightnessDevice = name
      if (!root.keyboardBrightnessDevice
          && deviceClass === "leds" && /kbd|keyboard/i.test(name))
        root.keyboardBrightnessDevice = name
    }
  }

  function executeAction(action) {
    if (action === "volumeUp")
      root.changeVolume(0.03)
    else if (action === "volumeDown")
      root.changeVolume(-0.03)
    else if (action === "volumeMute")
      root.toggleOutputMute()
    else if (action === "micMute")
      root.toggleMicrophoneMute()
    else if (action === "brightnessUp")
      root.adjustBrightness("screen", 1, "brightness-up")
    else if (action === "brightnessDown")
      root.adjustBrightness("screen", -1, "brightness-down")
    else if (action === "keyboardBrightnessUp")
      root.adjustBrightness("keyboard", 1, "keyboard-brightness-up")
    else if (action === "keyboardBrightnessDown")
      root.adjustBrightness("keyboard", -1, "keyboard-brightness-down")
    else if (action === "mediaPrevious" || action === "mediaPlayPause"
        || action === "mediaNext")
      root.controlMedia(action)
  }

  Timer {
    id: osdTimer
    interval: 1800
    repeat: false
    onTriggered: root.osdType = ""
  }

  Process {
    id: brightnessDevicesProcess
    command: ["brightnessctl", "--list"]
    stdout: StdioCollector { id: brightnessDevicesOutput; waitForEnd: true }
    stderr: StdioCollector { id: brightnessDevicesError; waitForEnd: true }
    onExited: function(exitCode) {
      root.discoverBrightnessDevices(
        brightnessDevicesOutput.text,
        exitCode,
        brightnessDevicesError.text
      )
    }
  }

  Process {
    id: brightnessSetProcess
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector {
      id: brightnessSetError
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.finishBrightnessJob(exitCode, brightnessSetError.text)
    }
  }

  Process {
    id: brightnessInfoProcess
    stdout: StdioCollector {
      id: brightnessInfoOutput
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: brightnessInfoError
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.finishBrightnessInfo(
        exitCode,
        brightnessInfoOutput.text,
        brightnessInfoError.text
      )
    }
  }

  Process {
    id: bindCheckProcess
    command: ["hyprctl", "binds", "-j"]
    stdout: StdioCollector { id: bindCheckOutput; waitForEnd: true }
    stderr: StdioCollector { id: bindCheckError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.failShortcutApply(
          bindCheckError.text.trim()
            ? qsTr("Could not check Hyprland shortcuts. %1")
              .arg(bindCheckError.text.trim())
            : qsTr("Could not check Hyprland shortcuts.")
        )
        return
      }
      const result = WallpaperService.inspectBindings(
        bindCheckOutput.text, root.requestedShortcut.toUpperCase()
      )
      if (!result.valid || result.conflict) {
        root.failShortcutApply(
          !result.valid
            ? qsTr("Could not verify the requested Hyprland shortcut.")
            : qsTr("The shortcut %1 is already in use.")
              .arg(root.requestedShortcut)
        )
        return
      }
      configBindCheckProcess.running = true
    }
  }

  Process {
    id: configBindCheckProcess
    command: [
      "find", "-L", WallpaperService.hyprlandConfigPath, "-type", "f",
      "-name", "*.lua", "-exec", "sh", "-c",
      "for file do printf '\\n__MYQUICKSHELL_LUA_FILE__\\n' || exit 1; cat \"$file\" || exit 1; printf '\\n' || exit 1; done",
      "sh", "{}", "+"
    ]
    stdout: StdioCollector { id: configBindCheckOutput; waitForEnd: true }
    stderr: StdioCollector { id: configBindCheckError; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.failShortcutApply(
          configBindCheckError.text.trim()
            ? qsTr("Could not read the Hyprland Lua config. %1")
              .arg(configBindCheckError.text.trim())
            : qsTr("Could not read the Hyprland Lua config.")
        )
        return
      }
      const result = ShortcutConfig.inspectBindings(
        configBindCheckOutput.text,
        root.requestedShortcut,
        root.canonicalShortcut
      )
      if (!result.valid || result.conflict) {
        root.failShortcutApply(
          !result.valid
            ? qsTr("Could not verify shortcut binds in the Lua config.")
            : qsTr("The shortcut %1 is already used in the Lua config.")
              .arg(root.requestedShortcut)
        )
        return
      }
      root.activateRequestedShortcut()
    }
  }

  Connections {
    target: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
    function onVolumeChanged() {
      if (root.audioStateReady)
        root.showVolumeOSD()
    }
    function onMutedChanged() {
      if (root.audioStateReady)
        root.showVolumeOSD()
    }
  }

  Connections {
    target: Pipewire.defaultAudioSource ? Pipewire.defaultAudioSource.audio : null
    function onMutedChanged() {
      if (root.audioStateReady) {
        const source = Pipewire.defaultAudioSource
        const audio = source ? source.audio : null
        const muted = audio ? audio.muted : false
        root.showOSD(
          "microphone",
          muted ? qsTr("Microphone muted") : qsTr("Microphone on"),
          "",
          muted ? "mic_off" : "mic",
          -1
        )
      }
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded")
        Qt.callLater(() => root.restoreConfiguredShortcuts(true))
    }
  }

  Connections {
    target: SettingsData
    function onSettingsApplied() {
      root.restoreConfiguredShortcuts(true, true)
    }
  }

  Component.onCompleted: {
    brightnessDevicesProcess.running = true
    Qt.callLater(() => {
      root.audioStateReady = true
      root.restoreConfiguredShortcuts(true, true)
    })
  }

  Component.onDestruction: root.clearBindings()

  IpcHandler {
    target: "media-controls"
    function volumeUp(): string {
      root.executeAction("volumeUp")
      return "Increased output volume"
    }
    function volumeDown(): string {
      root.executeAction("volumeDown")
      return "Decreased output volume"
    }
    function volumeMute(): string {
      root.executeAction("volumeMute")
      return "Toggled output mute"
    }
    function micMute(): string {
      root.executeAction("micMute")
      return "Toggled microphone mute"
    }
    function brightnessUp(): string {
      root.executeAction("brightnessUp")
      return "Increased screen brightness"
    }
    function brightnessDown(): string {
      root.executeAction("brightnessDown")
      return "Decreased screen brightness"
    }
    function keyboardBrightnessUp(): string {
      root.executeAction("keyboardBrightnessUp")
      return "Increased keyboard brightness"
    }
    function keyboardBrightnessDown(): string {
      root.executeAction("keyboardBrightnessDown")
      return "Decreased keyboard brightness"
    }
    function mediaPrevious(): string {
      root.executeAction("mediaPrevious")
      return "Skipped to the previous track"
    }
    function mediaPlayPause(): string {
      root.executeAction("mediaPlayPause")
      return "Toggled media playback"
    }
    function mediaNext(): string {
      root.executeAction("mediaNext")
      return "Skipped to the next track"
    }
  }
}
