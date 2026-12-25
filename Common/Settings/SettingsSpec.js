.pragma library

function percentToUnit(v) {
    if (v === undefined || v === null) return undefined;
    return v > 1 ? v / 100 : v;
}

var SPEC = {
    // ---- theming -----------------------------------------------------------
    currentThemeName: { def: "dynamic" },
    currentThemeCategory: { def: "dynamic" },
    matugenScheme: { def: "scheme-content", onChange: "regenMatugen" },
    matugenSourceImage: { def: "/home/mdmmj/Pictures/Wallpapers/high_res_blue_green_space.jpg", onChange: "regenMatugen" },
    matugenSourceColor: { def: "217874", onChange: "regenMatugen" },
    matugenMode: { def: "dark", onChange: "regenMatugen" },
    popupTransparency: { def: 0.6, coerce: percentToUnit },
    widgetBackgroundColor: { def: "sc" },
    cornerRadius: { def: 11 },
    fontScale: { def: 0.94 },

    // ---- fonts / clock -----------------------------------------------------
    fontFamily: { def: "System Font" },
    monoFontFamily: { def: "JetBrainsMono NF" },
    clockFormat: { def: "24h" },
    clockDateFormat: { def: "yyyy-MM-dd" },
    weatherEnabled: { def: true },
    useFahrenheit: { def: false },
    weatherLocation: { def: "" },
    weatherCoordinates: { def: "" },
    calendarBirthYear: { def: -1 },
    calendarLifeExpectancy: { def: 90 },
    notesAutoSave: { def: false },
    notesShowLineNumbers: { def: false },
    notesExpanded: { def: false },
    notesMarkdownPreview: { def: false },
    notesOptionsExpanded: { def: false },
    notesSearchVisible: { def: false },
    notificationSoundsEnabled: { def: true },
    notificationFocusTmuxFallback: { def: true },
    notificationToastsOverFullscreen: { def: false },
    notificationPersistentToastAutoHide: { def: true },
    lockScreenBlurEnabled: { def: true },
    lockScreenContentSafeBlur: { def: true },
    lockScreenBackgroundSource: { def: "screen" },
    lockScreenShowDate: { def: true },
    lockScreenShowMediaPlayer: { def: true },
    lockScreenShowNotificationCount: { def: false },
    lockScreenShowAccessoryBatteryNames: { def: true },
    notificationHistory: { def: [] },
    calendarEvents: { def: [] },
    pomodoroWorkMinutes: { def: 25 },
    pomodoroBreakMinutes: { def: 5 },

    // ---- dock --------------------------------------------------------------
    showDock: { def: true },
    dockAutoHide: { def: true },
    dockGroupByApp: { def: true },
    dockIconSize: { def: 45 },

    // ---- launcher ----------------------------------------------------------
    launcherLogoMode: { def: "os" },
    launcherLogoColorOverride: { def: "primary" },
    launcherAutoBindingEnabled: { def: true },
    launcherShortcut: { def: "SUPER + SPACE" },
    launcherShowHistory: { def: false },
    launcherHistoryOnlyWhenAmbiguous: { def: true },
    launcherBlurHistoryResults: { def: true },
    launcherFileSearchEnabled: { def: false },
    launcherWebAiEnabled: { def: false },
    launcherWebSearchProvider: { def: "searxng" },
    launcherSearxngUrl: { def: "http://127.0.0.1:6060" },

    // ---- bar layout --------------------------------------------------------
    barLeftWidgets: {
        def: [
            { id: "launcherButton", enabled: true },
            { id: "submap", enabled: true },
            { id: "workspaceSwitcher", enabled: true },
            { id: "runningApps", enabled: true },
            { id: "focusedWindow", enabled: true }
        ]
    },
    barCenterWidgets: {
        def: [
            { id: "player", enabled: true },
            { id: "clock", enabled: true },
            
        ]
    },
    barRightWidgets: {
        def: [
            { id: "clipboard", enabled: true },
            { id: "notificationButton", enabled: true },
            { id: "systemTray", enabled: true },
            { id: "cpuUsage", enabled: true },
            { id: "cpuTemperature", enabled: true },
            { id: "memUsage", enabled: true },
            { id: "diskUsage", enabled: true },
            { id: "battery", enabled: true },
            { id: "screenshotButton", enabled: true },
            { id: "notepadButton", enabled: true },
            { id: "controlCenterButton", enabled: true }
        ]
    },
    barTransparency: { def: 0 },
    barBlurEnabled: { def: false },
    barWidgetTransparency: { def: 0.65, coerce: percentToUnit },
    wallpaperSource: { def: "#000000" },
    wallpaperType: { def: "color" },
    wallpaperApplyScope: { def: "global" },
    wallpaperWorkspaceOverrides: { def: {} },
    wallpaperStacks: { def: {} },
    wallpaperMediaStates: { def: {} },
    wallpaperModelStates: { def: {} },
    wallpaperVideoResolution: { def: "best" },
    wallpaperDirectories: { def: [] },
    wallpaperCycleEnabled: { def: false },
    wallpaperIntervalMinutes: { def: 30 },
    wallpaperFit: { def: "cover" },
    desktopIconSize: { def: 64 },
    desktopIconTheme: { def: "system" },
    desktopIconsVisible: { def: true },
    desktopIconPositions: { def: {} },
    terminalPaneBindings: {
        def: {
            left: "CTRL+H",
            down: "CTRL+J",
            up: "CTRL+K",
            right: "CTRL+L"
        }
    },
    desktopWidgetInstances: {
        def: [
            {
                id: "dw_clock",
                widgetType: "clock",
                name: "Clock",
                enabled: true,
                config: { x: 0.18, y: 0.14, width: 0.19, height: 0.32, clickThrough: true }
            },
            {
                id: "dw_systemInfo",
                widgetType: "systemInfo",
                name: "System Info",
                enabled: true,
                config: {
                    x: 0.20, y: 0.50, width: 0.76, height: 0.48,
                    clickThrough: true, command: "fastfetch",
                    intervalSeconds: 60, maxRuns: 0,
                    interactiveTerminal: true, terminalOpacity: 0.85,
                    dynamicFontSize: true
                }
            }
        ]
    },
    desktopPointerTarget: { def: "desktop" },
    wallpaperShortcut: { def: "" },
    screenshotDirectory: { def: "" },
    screenshotShortcut: { def: "SUPER + SHIFT + S" },
    liveAnnotationShortcut: { def: "SUPER + X" },
    annotationPassthroughShortcut: { def: "ALT + SHIFT + X" },
    screenshotClipboard: { def: true },
    screenshotMode: { def: "region" },
    screenshotDelaySeconds: { def: 0 },
    screenshotFormat: { def: "webp" },
    screenshotLastRegion: { def: {} },
    screenshotRememberRegion: { def: true },
    screenshotShowMagnifier: { def: true },
    screenshotMagnifierSquare: { def: false },
    screenshotShowPointer: { def: true },
    screenshotShowOcrLoading: { def: true },
    screenshotOcrLanguages: { def: "eng" },
    screenshotOcrUseVlm: { def: false },
    windowSwitcherShortcut: { def: "ALT + Tab" },
    mediaVolumeUpShortcut: { def: "XF86AudioRaiseVolume" },
    mediaVolumeDownShortcut: { def: "XF86AudioLowerVolume" },
    mediaVolumeMuteShortcut: { def: "XF86AudioMute" },
    mediaMicMuteShortcut: { def: "XF86AudioMicMute" },
    mediaBrightnessUpShortcut: { def: "XF86MonBrightnessUp" },
    mediaBrightnessDownShortcut: { def: "XF86MonBrightnessDown" },
    mediaKeyboardBrightnessUpShortcut: { def: "XF86KbdBrightnessUp" },
    mediaKeyboardBrightnessDownShortcut: { def: "XF86KbdBrightnessDown" },
    mediaPreviousShortcut: { def: "XF86AudioPrev" },
    mediaPlayPauseShortcut: { def: "XF86AudioPlay" },
    mediaPauseShortcut: { def: "XF86AudioPause" },
    mediaNextShortcut: { def: "XF86AudioNext" },
    mediaVolumeOsdEnabled: { def: true },
    mediaMicrophoneOsdEnabled: { def: true },
    mediaBrightnessOsdEnabled: { def: true },
    mediaKeyboardBrightnessOsdEnabled: { def: true },
    mediaPlaybackOsdEnabled: { def: false },
    mediaOsdShowingEnabled: { def: true },
    barSpacing: { def: 0 },
    barInnerPadding: { def: -2 },
    barPosition: { def: 1 },
    hiddenTrayIds: { def: [] },
    brightnessDevicePins: { def: {} },
    brightnessExponentialDevices: { def: [] },
    headphoneVolumeRuleEnabled: { def: true },
    headphoneVolumeRuleLimit: { def: 0.5 },
    headphoneVolumeRulePromptSeen: { def: false }
};
