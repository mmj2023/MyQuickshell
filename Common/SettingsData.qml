pragma Singleton
import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import "Settings/SettingsSpec.js" as Spec
import "Settings/SettingsStore.js" as Store
import "Settings/SpecUtil.js" as Util

// DMS-style SPEC-driven settings store. Declarative spec (SettingsSpec.js)
// drives a flat set of properties plus set(key, value), persisted to
// ~/.config/myquickshell/settings.json. Only non-default values are written;
// configVersion enables future migrations.
Singleton {
  id: root

  readonly property int settingsConfigVersion: 14
  readonly property string _configDir: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/myquickshell"
  readonly property string settingsPath: _configDir + "/settings.json"

  property bool _loading: false
  property bool _selfWrite: false
  property bool _hasLoaded: false
  property bool _parseError: false
  property bool _configDirReady: false
  property bool _savePending: false

  // ---- declarative spec keys become live properties ----------------------
  // Initialised to SPEC defaults so the shell is visible before settings.json loads.
  property string currentThemeName: "dynamic"
  property string currentThemeCategory: "dynamic"
  property string matugenScheme: "scheme-content"
  property string matugenSourceImage: "/home/mdmmj/Pictures/Wallpapers/high_res_blue_green_space.jpg"
  property string matugenSourceColor: "217874"
  property string matugenMode: "dark"
  property real popupTransparency: 0.6
  property string widgetBackgroundColor: "sc"
  property int cornerRadius: 11
  property real fontScale: 0.94
  property string fontFamily: "System Font"
  property string monoFontFamily: "JetBrainsMono NF"
  property string clockFormat: "24h"
  property string clockDateFormat: "yyyy-MM-dd"
  property bool weatherEnabled: true
  property bool useFahrenheit: false
  property string weatherLocation: ""
  property string weatherCoordinates: ""
  property real calendarBirthYear: -1
  property real calendarLifeExpectancy: 90
  property bool notesAutoSave: false
  property bool notesShowLineNumbers: false
  property bool notesExpanded: false
  property bool notesMarkdownPreview: false
  property bool notesOptionsExpanded: false
  property bool notesSearchVisible: false
  property bool notificationSoundsEnabled: true
  property bool notificationFocusTmuxFallback: true
  property bool notificationToastsOverFullscreen: false
  property bool notificationPersistentToastAutoHide: true
  property bool lockScreenBlurEnabled: true
  property bool lockScreenContentSafeBlur: true
  property string lockScreenBackgroundSource: "screen"
  property bool lockScreenShowDate: true
  property bool lockScreenShowMediaPlayer: true
  property bool lockScreenShowNotificationCount: false
  property bool lockScreenShowAccessoryBatteryNames: true
  property var notificationHistory: Util.cloneDef(Spec.SPEC["notificationHistory"].def)
  property var calendarEvents: []
  property int pomodoroWorkMinutes: 25
  property int pomodoroBreakMinutes: 5
  property bool showDock: true
  property bool dockAutoHide: true
  property bool dockGroupByApp: true
  property int dockIconSize: 45
  property string launcherLogoMode: "os"
  property string launcherLogoColorOverride: "primary"
  property bool launcherAutoBindingEnabled: true
  property string launcherShortcut: "SUPER + SPACE"
  property bool launcherShowHistory: false
  property bool launcherHistoryOnlyWhenAmbiguous: true
  property bool launcherBlurHistoryResults: true
  property bool launcherFileSearchEnabled: false
  property bool launcherWebAiEnabled: false
  property string launcherWebSearchProvider: "searxng"
  property string launcherSearxngUrl: "http://127.0.0.1:6060"
  property var barLeftWidgets: Util.cloneDef(Spec.SPEC["barLeftWidgets"].def)
  property var barCenterWidgets: Util.cloneDef(Spec.SPEC["barCenterWidgets"].def)
  property var barRightWidgets: Util.cloneDef(Spec.SPEC["barRightWidgets"].def)
  property int barTransparency: 0
  property bool barBlurEnabled: false
  property real barWidgetTransparency: 0.65
  property string wallpaperSource: "#000000"
  property string wallpaperType: "color"
  property string wallpaperApplyScope: "global"
  property var wallpaperWorkspaceOverrides: ({})
  property var wallpaperStacks: ({})
  property var wallpaperMediaStates: ({})
  property var wallpaperModelStates: ({})
  property string wallpaperVideoResolution: "best"
  property var wallpaperDirectories: []
  property bool wallpaperCycleEnabled: false
  property int wallpaperIntervalMinutes: 30
  property string wallpaperFit: "cover"
  property int desktopIconSize: 64
  property string desktopIconTheme: "system"
  property bool desktopIconsVisible: true
  property var desktopIconPositions: ({})
  property var terminalPaneBindings:
    Util.cloneDef(Spec.SPEC["terminalPaneBindings"].def)
  property var desktopWidgetInstances: Util.cloneDef(Spec.SPEC["desktopWidgetInstances"].def)
  property string desktopPointerTarget: "desktop"
  property string wallpaperShortcut: ""
  property string screenshotDirectory: ""
  property string screenshotShortcut: "SUPER + SHIFT + S"
  property string liveAnnotationShortcut: "SUPER + X"
  property string annotationPassthroughShortcut: "ALT + SHIFT + X"
  property bool screenshotClipboard: true
  property string screenshotMode: "region"
  property int screenshotDelaySeconds: 0
  property string screenshotFormat: "webp"
  property var screenshotLastRegion: ({})
  property bool screenshotRememberRegion: true
  property bool screenshotShowMagnifier: true
  property bool screenshotMagnifierSquare: false
  property bool screenshotShowPointer: true
  property bool screenshotShowOcrLoading: true
  property string screenshotOcrLanguages: "eng"
  property bool screenshotOcrUseVlm: false
  property string windowSwitcherShortcut: "ALT + Tab"
  property string mediaVolumeUpShortcut: "XF86AudioRaiseVolume"
  property string mediaVolumeDownShortcut: "XF86AudioLowerVolume"
  property string mediaVolumeMuteShortcut: "XF86AudioMute"
  property string mediaMicMuteShortcut: "XF86AudioMicMute"
  property string mediaBrightnessUpShortcut: "XF86MonBrightnessUp"
  property string mediaBrightnessDownShortcut: "XF86MonBrightnessDown"
  property string mediaKeyboardBrightnessUpShortcut: "XF86KbdBrightnessUp"
  property string mediaKeyboardBrightnessDownShortcut: "XF86KbdBrightnessDown"
  property string mediaPreviousShortcut: "XF86AudioPrev"
  property string mediaPlayPauseShortcut: "XF86AudioPlay"
  property string mediaPauseShortcut: "XF86AudioPause"
  property string mediaNextShortcut: "XF86AudioNext"
  property bool mediaVolumeOsdEnabled: true
  property bool mediaMicrophoneOsdEnabled: true
  property bool mediaBrightnessOsdEnabled: true
  property bool mediaKeyboardBrightnessOsdEnabled: true
  property bool mediaPlaybackOsdEnabled: false
  property bool mediaOsdShowingEnabled: true
  property int barSpacing: 0
  property int barInnerPadding: -2
  property int barPosition: 1
  property var hiddenTrayIds: Util.cloneDef(Spec.SPEC["hiddenTrayIds"].def)
  property var brightnessDevicePins: Util.cloneDef(Spec.SPEC["brightnessDevicePins"].def)
  property var brightnessExponentialDevices: Util.cloneDef(Spec.SPEC["brightnessExponentialDevices"].def)
  property bool headphoneVolumeRuleEnabled: true
  property real headphoneVolumeRuleLimit: 0.5
  property bool headphoneVolumeRulePromptSeen: false

  // ---- helper accessors ---------------------------------------------------
  function isBarWidgetEnabled(list, id) {
    for (var i = 0; i < list.length; i++)
      if (list[i].id === id) return list[i].enabled !== false
    return false
  }

  function hideTrayId(trayId) {
    if (!trayId || hiddenTrayIds.indexOf(trayId) !== -1) return
    set("hiddenTrayIds", hiddenTrayIds.concat([trayId]))
  }

  function showTrayId(trayId) {
    if (!trayId) return
    set("hiddenTrayIds", hiddenTrayIds.filter(function(id) { return id !== trayId }))
  }

  function createDesktopWidgetInstance(widgetType, name, config) {
    const instance = {
      id: "dw_" + Date.now() + "_" + Math.random().toString(36).slice(2, 10),
      widgetType: widgetType,
      name: name || widgetType,
      enabled: true,
      config: JSON.parse(JSON.stringify(config || ({})))
    }
    desktopWidgetInstances = (desktopWidgetInstances || []).concat([instance])
    saveSettings()
    return instance
  }

  function updateDesktopWidgetInstance(instanceId, updates) {
    const instances = JSON.parse(JSON.stringify(desktopWidgetInstances || []))
    const index = instances.findIndex(instance => instance.id === instanceId)
    if (index < 0)
      return
    Object.assign(instances[index], updates)
    desktopWidgetInstances = instances
    saveSettings()
  }

  function updateDesktopWidgetInstanceConfig(instanceId, updates) {
    const instances = JSON.parse(JSON.stringify(desktopWidgetInstances || []))
    const index = instances.findIndex(instance => instance.id === instanceId)
    if (index < 0)
      return
    instances[index].config = Object.assign({}, instances[index].config || {}, updates)
    desktopWidgetInstances = instances
    saveSettings()
  }

  function removeDesktopWidgetInstance(instanceId) {
    desktopWidgetInstances = (desktopWidgetInstances || []).filter(
      instance => instance.id !== instanceId
    )
    saveSettings()
  }

  function isTrayHidden(trayId) {
    return trayId && hiddenTrayIds.indexOf(trayId) !== -1
  }

  function set(key, value) {
    if (_loading || _parseError || !_hasLoaded) return
    const spec = Spec.SPEC[key]
    if (!spec) return
    if (typeof value === "string" && spec.coerce)
      value = spec.coerce(value)
    root[key] = value
    _applyOnChange(key)
    saveSettings()
  }

  function setMany(updates) {
    if (_loading || _parseError || !_hasLoaded || !updates || typeof updates !== "object")
      return false
    var changed = false
    for (var key in updates) {
      const spec = Spec.SPEC[key]
      if (!spec) continue
      var value = updates[key]
      if (typeof value === "string" && spec.coerce)
        value = spec.coerce(value)
      root[key] = value
      _applyOnChange(key)
      changed = true
    }
    if (!changed) return false
    saveSettings()
    return true
  }

  function setNoPersist(key, value) {
    if (_loading) return
    const spec = Spec.SPEC[key]
    if (!spec) return
    root[key] = value
    _applyOnChange(key)
  }

  signal matugenRegenerationRequested()
  signal settingsApplied()

  function _applyOnChange(key) {
    const spec = Spec.SPEC[key]
    const hook = spec ? spec.onChange : undefined
    if (hook === "regenMatugen") matugenRegenerationRequested()
  }

  function loadSettings() {
    _loading = true
    try {
      const txt = _file.text()
      let obj = (txt && txt.trim()) ? JSON.parse(txt) : null
      if (obj && (obj.configVersion || 0) < settingsConfigVersion) {
        obj = Store.migrateToVersion(obj, settingsConfigVersion) || obj
      }
      Store.parse(root, obj)
      _hasLoaded = true
      _parseError = false
      _applyOnLoad()
      root.settingsApplied()
    } catch (e) {
      _parseError = true
      console.error("Failed to parse settings.json:", e.message)
    } finally {
      _loading = false
    }
  }

  function initializeDefaults() {
    if (_hasLoaded) return
    _loading = true
    try {
      Store.parse(root, null)
      _hasLoaded = true
      _parseError = false
      _applyOnLoad()
      root.settingsApplied()
    } finally {
      _loading = false
    }
    // Materialize the settings file on first launch so subsequent changes,
    // including hidden tray IDs, are written through an existing FileView.
    saveSettings()
  }

  function _applyOnLoad() {
    matugenRegenerationRequested()
  }

  function saveSettings() {
    if (_loading || _parseError || !_hasLoaded) return
    if (!_file) return
    _savePending = true
    if (!_configDirReady) {
      if (!configDirProc.running)
        configDirProc.running = true
      return
    }
    _savePending = false
    _selfWrite = true
    _file.setText(JSON.stringify(Store.toJson(root), null, 2))
    _selfWrite = false
  }

  Process {
    id: configDirProc
    command: ["mkdir", "-p", root._configDir]
    onExited: function(status, exitStatus) {
      if (status !== 0) {
        console.error("Failed to create settings directory with status " + status)
        return
      }
      root._configDirReady = true
      if (root._savePending)
        root.saveSettings()
    }
  }

  FileView {
    id: _file
    path: root.settingsPath
    atomicWrites: true
    watchChanges: true
    onLoaded: {
      if (root._selfWrite) return
      root.loadSettings()
    }
    onLoadFailed: root.initializeDefaults()
  }
}