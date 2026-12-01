pragma Singleton

import QtQuick
import QtCore
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Common
import qs.Services
import "WallpaperShortcutConfig.js" as ShortcutConfig

Singleton {
  id: root

  readonly property string defaultShortcut: "SUPER + SHIFT + S"
  readonly property string shortcut: SettingsData.screenshotShortcut
    || root.defaultShortcut
  property string pendingShortcut: SettingsData.screenshotShortcut
    || root.defaultShortcut
  property string pendingLiveAnnotationShortcut:
    SettingsData.liveAnnotationShortcut || "SUPER + X"
  property string pendingPassthroughShortcut:
    SettingsData.annotationPassthroughShortcut || "ALT + SHIFT + X"
  property string requestedShortcut: ""
  property string requestedShortcutAction: "screenshot"
  property string shortcutCaptureAction: "screenshot"
  property string activeShortcut: ""
  property string activeLiveAnnotationShortcut: ""
  property string activePassthroughShortcut: ""
  property string boundPassthroughShortcut: ""
  property var auxiliaryShortcutQueue: []
  property string liveAnnotationShortcutStatus: ""
  property bool liveAnnotationShortcutStatusIsError: false
  property string passthroughShortcutStatus: ""
  property bool passthroughShortcutStatusIsError: false
  readonly property string defaultScreenshotDirectory:
    String(StandardPaths.writableLocation(StandardPaths.PicturesLocation))
      .replace(/^file:\/\//, "") + "/Screenshots"
  readonly property string screenshotDirectory: SettingsData.screenshotDirectory.trim()
    || root.defaultScreenshotDirectory

  property string phase: "idle"
  property string message: ""
  property string resultMessage: ""
  property bool liveAnnotationActive: false
  property bool passthroughEnabled: false
  property bool passthroughAvailable: false
  property bool pendingLiveCapture: false
  property bool includeLiveAnnotationUiInScreenshot: false
  property string captureLiveSourcePath: ""
  property string captureLiveSourceScreenName: ""
  property var suspendedLiveAnnotationState: null
  property bool liveScreenshotSourceCapturePending: false
  property string liveScreenshotSourceScreenName: ""
  property bool liveScreenshotSourceZoomRestorePending: false
  property bool liveScreenshotSourceRestoreAnimationPending: false
  property var liveScreenshotSourceCleanupQueue: []
  property int liveScreenshotSourceSequence: 0
  property string presenterMode: ""
  property bool freezeFrame: false
  property real liveAnnotationZoomScale: 1
  property real liveAnnotationZoomFactor: 1
  property string liveAnnotationZoomError: ""
  property var liveAnnotationZoomOriginalConfig: null
  property bool liveAnnotationZoomConfigPending: false
  property bool liveAnnotationZoomConfigApplied: false
  property int liveAnnotationZoomConfigIndex: 0
  property var liveAnnotationZoomConfigValues: []
  property real pendingLiveAnnotationZoomScale: 1
  readonly property var liveAnnotationZoomConfigOptions: [
    "cursor:zoom_factor", "cursor:zoom_rigid", "cursor:zoom_detached_camera"
  ]
  property bool clickHighlightVisible: false
  property real clickHighlightX: 0
  property real clickHighlightY: 0
  property string liveScreenName: ""
  property var liveAnnotations: []
  property var liveCaptureSourceSize: Qt.size(0, 0)
  property bool captureFromLive: false
  property string captureLiveScreenName: ""
  property var captureLiveAnnotations: []
  property bool magnifierEnabled: true
  property var readyScreenNames: []
  property var selectedScreen: null
  property var cropGrabber: null
  property real captureScaleX: 1
  property real captureScaleY: 1
  property var zoomViewport: null
  property string zoomExportMode: "off"
  property bool zoomExportApplied: false
  property var zoomExportBaseState: null
  property string activeCaptureMode: "region"
  property string annotationTool: "pen"
  property string eraserMode: "item"
  property color annotationColor: Theme.primary
  readonly property color annotationColorTarget: {
    if (root.currentAnnotation
        && root.currentAnnotation.tool === "text"
        && root.annotationEditIndex >= 0)
      return root.currentAnnotation.color
    if (root.annotationTool === "select"
        && root.activeAnnotationIndex >= 0
        && root.activeAnnotationIndex < root.annotations.length)
      return root.annotations[root.activeAnnotationIndex].color
    return root.annotationColor
  }
  property real annotationWidth: 3
  property string shapeKind: "rectangle"
  property string shapeStyle: "outline"
  property int polygonSides: 5
  property var annotations: []
  property int nextCircleCount: 1
  property var currentAnnotation: null
  property var annotationHistory: [[]]
  property int annotationHistoryIndex: 0
  property int activeAnnotationIndex: -1
  property var selectedAnnotationIndexes: []
  property int annotationSelectionAnchorIndex: -1
  property int annotationEditIndex: -1
  property var annotationEditOriginal: null
  property bool annotationIsNew: false
  property var annotationMoveIndexes: []
  property real annotationMoveX: 0
  property real annotationMoveY: 0
  property bool annotationMoveChanged: false
  property bool annotationMarqueeActive: false
  property var annotationMarqueeBase: []
  property real annotationMarqueeStartX: 0
  property real annotationMarqueeStartY: 0
  property real annotationMarqueeEndX: 0
  property real annotationMarqueeEndY: 0
  property string selectionGesture: ""
  property string selectionHandle: ""
  property real selectionGestureX: 0
  property real selectionGestureY: 0
  property real selectionGestureLeft: 0
  property real selectionGestureTop: 0
  property real selectionGestureRight: 0
  property real selectionGestureBottom: 0
  property var lastSelection: null
  property string saveReturnPhase: "select"
  property bool selectionDragging: false
  property real selectionStartX: 0
  property real selectionStartY: 0
  property real selectionEndX: 0
  property real selectionEndY: 0
  property string outputPath: ""
  property string webpSourcePath: ""
  property bool webpEncodeSucceeded: false
  property string avifSourcePath: ""
  property bool avifEncodeSucceeded: false
  property bool copyOnly: false
  property bool copyAfterSave: false
  property bool clipboardCopyOnly: false
  property var clipboardQueue: []
  property int copySequence: 0
  property string copyTempPath: ""
  property int textCopySequence: 0
  property bool textCopyCapturePending: false
  property string textCopyImagePath: ""
  property string textCopyClipboardText: ""
  property string textCopyReturnPhase: "select"
  property string pixelSampleSourcePath: ""
  property string pixelSampleRawPath: ""
  property bool pixelSampleSourceReady: false
  property int pixelSampleSourceWidth: 0
  property int pixelSampleSourceHeight: 0
  property int pixelSampleSequence: 0
  property int pixelQuerySequence: 0
  property var activePixelQuery: null
  property var pendingPixelQuery: null
  property var pendingPixelCopy: null
  property var pixelSampleCleanupQueue: []
  property string pixelColorHex: ""
  property string pixelColorRgba: ""
  property color sampledPixelColor: Theme.surfaceText
  property int sampledPixelX: -1
  property int sampledPixelY: -1
  property string pixelColorError: ""
  property bool shortcutBound: false
  property bool shortcutCaptureActive: false
  property bool shortcutCheckPending: false
  property bool shortcutApplyPending: false
  property bool compositorShortcutConflict: false
  property bool requestedShortcutAlreadyBound: false
  property string shortcutStatus: qsTr("Checking Hyprland shortcut…")
  property bool shortcutStatusIsError: false

  signal pixelColorSampled()
  signal liveScreenshotSourceRequested()
  signal liveScreenshotSourceFrameReady(string screenName)

  onAnnotationsChanged: {
    if (root.liveAnnotationActive)
      root.liveAnnotations = root.copyAnnotations(root.annotations)
  }

  readonly property real selectionX: Math.min(selectionStartX, selectionEndX)
  readonly property real selectionY: Math.min(selectionStartY, selectionEndY)
  readonly property real selectionWidth: Math.abs(selectionEndX - selectionStartX)
  readonly property real selectionHeight: Math.abs(selectionEndY - selectionStartY)
  readonly property bool hasSelection: selectionWidth >= 2 && selectionHeight >= 2

  function createPixelSamplePath() {
    root.pixelSampleSequence++
    const directory = String(StandardPaths.writableLocation(
      StandardPaths.TempLocation
    )).replace(/^file:\/\//, "")
    return directory + "/myquickshell-pixel-" + Date.now() + "-"
      + root.pixelSampleSequence + ".png"
  }

  function registerPixelSampleSource(path, width, height) {
    root.clearPixelSampleSource()
    root.pixelSampleSourcePath = path
    root.pixelSampleRawPath = path + ".rgba"
    root.pixelSampleSourceWidth = Math.max(0, Math.round(width))
    root.pixelSampleSourceHeight = Math.max(0, Math.round(height))
    root.pixelColorHex = ""
    root.pixelColorRgba = ""
    root.sampledPixelX = -1
    root.sampledPixelY = -1
    root.pixelColorError = ""
  }

  function finishPixelSampleCapture(path, succeeded) {
    if (path !== root.pixelSampleSourcePath) {
      root.queuePixelSampleCleanup(path)
      return
    }
    if (!succeeded) {
      root.pixelColorError = qsTr("Could not capture pixel colors.")
      root.clearPixelSampleSource()
      return
    }
    pixelPrepareProcess.command = [
      "magick", path, "-depth", "8", "rgba:" + root.pixelSampleRawPath
    ]
    pixelPrepareProcess.running = true
  }

  function samplePixelAt(x, y) {
    if (!root.pixelSampleSourceReady)
      return
    const sampleX = Math.max(0, Math.min(
      root.pixelSampleSourceWidth - 1, Math.floor(Number(x))
    ))
    const sampleY = Math.max(0, Math.min(
      root.pixelSampleSourceHeight - 1, Math.floor(Number(y))
    ))
    if (root.pendingPixelCopy
        && (sampleX !== root.pendingPixelCopy.x
          || sampleY !== root.pendingPixelCopy.y))
      return
    if (sampleX === root.sampledPixelX && sampleY === root.sampledPixelY
        && root.pixelColorHex !== "")
      return
    root.requestPixelSample(sampleX, sampleY)
  }

  function requestPixelSample(x, y) {
    if (!root.pixelSampleSourceReady)
      return
    const request = {
      path: root.pixelSampleRawPath,
      x: x,
      y: y,
      sequence: ++root.pixelQuerySequence
    }
    root.pendingPixelQuery = request
    root.startPixelSample()
  }

  function startPixelSample() {
    if (pixelColorProcess.running || !root.pendingPixelQuery)
      return
    const request = root.pendingPixelQuery
    root.pendingPixelQuery = null
    root.activePixelQuery = request
    pixelColorProcess.command = [
      "od", "-An", "-tu1", "-N4", "-j",
      String((request.y * root.pixelSampleSourceWidth + request.x) * 4),
      request.path
    ]
    pixelColorProcess.running = true
  }

  function copyPixelColorAt(x, y) {
    if (!root.pixelSampleSourcePath && !root.pixelSampleRawPath) {
      root.pixelColorError = qsTr("Pixel color sampling is unavailable.")
      return
    }
    const sampleX = Math.max(0, Math.min(
      root.pixelSampleSourceWidth - 1, Math.floor(Number(x))
    ))
    const sampleY = Math.max(0, Math.min(
      root.pixelSampleSourceHeight - 1, Math.floor(Number(y))
    ))
    if (!root.pixelSampleSourceReady) {
      root.pendingPixelCopy = { x: sampleX, y: sampleY }
      root.pixelColorError = qsTr("Sampling pixel color…")
      return
    }
    if (sampleX === root.sampledPixelX && sampleY === root.sampledPixelY
        && root.pixelColorHex !== "") {
      root.copyCurrentPixelColor()
      return
    }
    root.pendingPixelCopy = { x: sampleX, y: sampleY }
    root.pixelColorError = qsTr("Sampling pixel color…")
    root.requestPixelSample(sampleX, sampleY)
  }

  function copyCurrentPixelColor() {
    if (!root.pixelColorHex || pixelColorClipboardProcess.running)
      return
    root.pendingPixelCopy = null
    const clipboardText = root.pixelColorHex + "\n" + root.pixelColorRgba
    pixelColorClipboardProcess.command = [
      "sh", "-c",
      "printf '%s' \"$1\" | wl-copy --type text/plain;charset=utf-8",
      "myquickshell-pixel-color-copy", clipboardText
    ]
    pixelColorClipboardProcess.running = true
  }

  function clearPixelSampleSource() {
    const path = root.pixelSampleSourcePath
    root.pixelSampleSourcePath = ""
    const rawPath = root.pixelSampleRawPath
    root.pixelSampleRawPath = ""
    root.pixelSampleSourceReady = false
    root.pixelSampleSourceWidth = 0
    root.pixelSampleSourceHeight = 0
    root.pixelQuerySequence++
    root.activePixelQuery = null
    root.pendingPixelQuery = null
    root.pendingPixelCopy = null
    root.pixelColorHex = ""
    root.pixelColorRgba = ""
    root.sampledPixelX = -1
    root.sampledPixelY = -1
    if (path)
      root.queuePixelSampleCleanup(path)
    if (rawPath)
      root.queuePixelSampleCleanup(rawPath)
  }

  function queuePixelSampleCleanup(path) {
    if (!path)
      return
    const queue = root.pixelSampleCleanupQueue.slice()
    queue.push(path)
    root.pixelSampleCleanupQueue = queue
    root.startPixelSampleCleanup()
  }

  function startPixelSampleCleanup() {
    if (pixelPrepareProcess.running || pixelColorProcess.running
        || pixelSampleCleanupProcess.running
        || root.pixelSampleCleanupQueue.length === 0)
      return
    const queue = root.pixelSampleCleanupQueue.slice()
    const path = queue.shift()
    root.pixelSampleCleanupQueue = queue
    pixelSampleCleanupProcess.command = ["rm", "-f", path]
    pixelSampleCleanupProcess.running = true
  }

  function start() {
    if (root.liveAnnotationActive) {
      if (root.phase === "annotate")
        root.requestLiveScreenshot()
      else if (root.phase === "preparing")
        root.pendingLiveCapture = true
      return
    }
    if (root.phase !== "idle")
      return
    root.resultMessage = ""
    resultMessageTimer.stop()
    root.activeCaptureMode = SettingsData.screenshotMode === "display"
      ? "display" : "region"
    const delay = Math.max(
      0, Math.min(60, Number(SettingsData.screenshotDelaySeconds) || 0)
    )
    if (delay > 0) {
      root.phase = "delaying"
      root.message = qsTr("Capture starts in %1 seconds")
        .arg(delay)
      captureDelayTimer.interval = delay * 1000
      captureDelayTimer.start()
      return
    }
    root.prepareCapture()
  }

  function prepareCapture() {
    root.clearPixelSampleSource()
    root.message = ""
    root.readyScreenNames = []
    root.selectedScreen = null
    root.cropGrabber = null
    root.magnifierEnabled = true
    root.selectionDragging = false
    root.selectionGesture = ""
    root.selectionStartX = 0
    root.selectionStartY = 0
    root.selectionEndX = 0
    root.selectionEndY = 0
    root.outputPath = ""
    root.webpSourcePath = ""
    root.webpEncodeSucceeded = false
    root.avifSourcePath = ""
    root.avifEncodeSucceeded = false
    root.copyOnly = false
    root.copyAfterSave = false
    root.annotations = []
    root.nextCircleCount = 1
    root.currentAnnotation = null
    root.annotationHistory = [[]]
    root.annotationHistoryIndex = 0
    root.activeAnnotationIndex = -1
    root.selectedAnnotationIndexes = []
    root.annotationSelectionAnchorIndex = -1
    root.annotationEditIndex = -1
    root.annotationMoveIndexes = []
    root.annotationMoveChanged = false
    root.annotationMarqueeActive = false
    root.annotationMarqueeBase = []
    root.annotationTool = "pen"
    root.eraserMode = "item"
    root.annotationColor = Theme.primary
    root.shapeKind = "rectangle"
    root.shapeStyle = "outline"
    root.polygonSides = 5
    root.phase = "preparing"
  }

  function requestLiveScreenshot() {
    if (!root.liveAnnotationActive)
      return false
    root.liveScreenshotSourceRequested()
    return true
  }

  function showResultMessage(message) {
    root.resultMessage = message
    resultMessageTimer.restart()
  }

  function createLiveScreenshotSourcePath() {
    root.liveScreenshotSourceSequence++
    const directory = String(StandardPaths.writableLocation(
      StandardPaths.TempLocation
    )).replace(/^file:\/\//, "")
    return directory + "/myquickshell-live-source-" + Date.now() + "-"
      + root.liveScreenshotSourceSequence + ".png"
  }

  function completeLiveScreenshotSource(
    path, screenName, includesUi, freezeFrameWasEnabled
  ) {
    if (!root.liveAnnotationActive || root.phase !== "annotate"
        || String(screenName) !== root.liveScreenName || !path) {
      root.failLiveScreenshotSource(path, qsTr(
        "The live annotation changed before the screenshot source was captured."
      ))
      return false
    }
    const state = root.suspendLiveAnnotationForScreenshot(
      freezeFrameWasEnabled
    )
    if (!state) {
      root.failLiveScreenshotSource(path, qsTr(
        "The live annotation changed before the screenshot source was captured."
      ))
      return false
    }
    root.activeCaptureMode = SettingsData.screenshotMode === "display"
      ? "display" : "region"
    root.captureLiveSourcePath = path
    root.captureLiveSourceScreenName = String(screenName)
    if (!includesUi) {
      root.captureFromLive = true
      root.captureLiveScreenName = state.liveScreenName
      root.captureLiveAnnotations = root.copyAnnotations(annotations)
    }
    root.prepareCapture()
    return true
  }

  function restorePreservedLiveZoom(waitForAnimation) {
    if (!root.liveScreenshotSourceZoomRestorePending)
      return
    root.liveScreenshotSourceZoomRestorePending = false
    root.endLiveAnnotationZoom()
    if (waitForAnimation) {
      root.liveScreenshotSourceRestoreAnimationPending = true
      liveScreenshotSourceZoomRestoreDelay.restart()
    }
  }

  function beginCleanLiveScreenshotSourceCapture(freezeFrameWasEnabled) {
    const preserveLiveZoom = root.liveAnnotationZoomConfigApplied
      && root.liveAnnotationZoomScale > 1
    const state = root.suspendLiveAnnotationForScreenshot(
      freezeFrameWasEnabled, preserveLiveZoom
    )
    if (!state)
      return false
    root.activeCaptureMode = SettingsData.screenshotMode === "display"
      ? "display" : "region"
    root.captureFromLive = true
    root.captureLiveScreenName = state.liveScreenName
    root.captureLiveAnnotations = root.copyAnnotations(state.annotations)
    root.liveScreenshotSourceScreenName = state.liveScreenName
    root.liveScreenshotSourceCapturePending = true
    root.liveScreenshotSourceZoomRestorePending = preserveLiveZoom
    root.prepareCapture()
    return true
  }

  function suspendLiveAnnotationForScreenshot(
    freezeFrameWasEnabled, preserveLiveZoom
  ) {
    if (!root.liveAnnotationActive || root.phase !== "annotate")
      return null
    root.pendingLiveCapture = false
    if (root.currentAnnotation)
      root.finishAnnotation(root.selectedScreen)
    const state = root.snapshotLiveAnnotationState()
    state.freezeFrame = freezeFrameWasEnabled
    state.liveAnnotations = root.copyAnnotations(state.annotations)
    root.suspendedLiveAnnotationState = state
    root.liveAnnotations = root.copyAnnotations(state.annotations)
    if (!preserveLiveZoom)
      root.endLiveAnnotationZoom()
    root.liveAnnotationActive = false
    root.syncPassthroughShortcutBinding()
    root.passthroughEnabled = false
    root.presenterMode = ""
    root.freezeFrame = false
    root.clickHighlightVisible = false
    root.liveScreenName = ""
    root.resetCapture()
    return state
  }

  function snapshotLiveAnnotationState() {
    return {
      liveScreenName: root.liveScreenName,
      liveAnnotations: root.copyAnnotations(root.liveAnnotations),
      liveCaptureSourceSize: root.liveCaptureSourceSize,
      selectedScreen: root.selectedScreen,
      cropGrabber: root.cropGrabber,
      captureScaleX: root.captureScaleX,
      captureScaleY: root.captureScaleY,
      selectionStartX: root.selectionStartX,
      selectionStartY: root.selectionStartY,
      selectionEndX: root.selectionEndX,
      selectionEndY: root.selectionEndY,
      activeCaptureMode: root.activeCaptureMode,
      magnifierEnabled: root.magnifierEnabled,
      presenterMode: root.presenterMode,
      freezeFrame: root.freezeFrame,
      passthroughEnabled: root.passthroughEnabled,
      clickHighlightVisible: root.clickHighlightVisible,
      clickHighlightX: root.clickHighlightX,
      clickHighlightY: root.clickHighlightY,
      message: root.message,
      annotationTool: root.annotationTool,
      eraserMode: root.eraserMode,
      annotationColor: root.annotationColor,
      annotationWidth: root.annotationWidth,
      shapeKind: root.shapeKind,
      shapeStyle: root.shapeStyle,
      polygonSides: root.polygonSides,
      annotations: root.copyAnnotations(root.annotations),
      nextCircleCount: root.nextCircleCount,
      annotationHistory: root.annotationHistory.map(function(frame) {
        return root.copyAnnotations(frame)
      }),
      annotationHistoryIndex: root.annotationHistoryIndex,
      activeAnnotationIndex: root.activeAnnotationIndex,
      selectedAnnotationIndexes: root.selectedAnnotationIndexes.slice(),
      annotationSelectionAnchorIndex: root.annotationSelectionAnchorIndex
    }
  }

  function restoreLiveAnnotationState(state) {
    if (!state)
      return
    root.suspendedLiveAnnotationState = null
    root.liveScreenName = state.liveScreenName
    root.liveAnnotations = root.copyAnnotations(state.liveAnnotations)
    root.liveCaptureSourceSize = state.liveCaptureSourceSize
    root.selectedScreen = state.selectedScreen
    root.cropGrabber = state.cropGrabber
    root.captureScaleX = state.captureScaleX
    root.captureScaleY = state.captureScaleY
    root.selectionStartX = state.selectionStartX
    root.selectionStartY = state.selectionStartY
    root.selectionEndX = state.selectionEndX
    root.selectionEndY = state.selectionEndY
    root.activeCaptureMode = state.activeCaptureMode
    root.magnifierEnabled = state.magnifierEnabled
    root.presenterMode = state.presenterMode
    root.freezeFrame = false
    root.passthroughEnabled = state.passthroughEnabled
    root.clickHighlightVisible = state.clickHighlightVisible
    root.clickHighlightX = state.clickHighlightX
    root.clickHighlightY = state.clickHighlightY
    root.message = state.message
    root.annotationTool = state.annotationTool
    root.eraserMode = state.eraserMode
    root.annotationColor = state.annotationColor
    root.annotationWidth = state.annotationWidth
    root.shapeKind = state.shapeKind
    root.shapeStyle = state.shapeStyle
    root.polygonSides = state.polygonSides
    root.annotations = root.copyAnnotations(state.annotations)
    root.nextCircleCount = state.nextCircleCount
    root.annotationHistory = state.annotationHistory.map(function(frame) {
      return root.copyAnnotations(frame)
    })
    root.annotationHistoryIndex = state.annotationHistoryIndex
    root.activeAnnotationIndex = state.activeAnnotationIndex
    root.selectedAnnotationIndexes = state.selectedAnnotationIndexes.slice()
    root.annotationSelectionAnchorIndex =
      state.annotationSelectionAnchorIndex
    root.phase = "annotate"
    root.liveAnnotationActive = true
    root.syncPassthroughShortcutBinding()
    root.freezeFrame = state.freezeFrame
    if (root.clickHighlightVisible)
      clickHighlightTimer.restart()
  }

  function failLiveScreenshotSource(path, message) {
    root.queueLiveScreenshotSourceCleanup(path)
    root.showResultMessage(message || qsTr(
      "Could not capture the live screenshot source."
    ))
  }

  function failLiveScreenshotSourceCapture(path, message) {
    const state = root.suspendedLiveAnnotationState
    root.queueLiveScreenshotSourceCleanup(path)
    root.resetCapture()
    if (state)
      root.restoreLiveAnnotationState(state)
    root.showResultMessage(message || qsTr(
      "Could not capture a clean screenshot source."
    ))
  }

  function failLiveScreenshotSourceLoad() {
    root.resetCapture()
    root.message = qsTr("Could not load the live screenshot source.")
    root.phase = "error"
    root.showResultMessage(root.message)
  }

  function queueLiveScreenshotSourceCleanup(path) {
    if (!path)
      return
    const queue = root.liveScreenshotSourceCleanupQueue.slice()
    queue.push(path)
    root.liveScreenshotSourceCleanupQueue = queue
    root.startLiveScreenshotSourceCleanup()
  }

  function cleanupLiveScreenshotSource() {
    const path = root.captureLiveSourcePath
    root.captureLiveSourcePath = ""
    root.captureLiveSourceScreenName = ""
    root.queueLiveScreenshotSourceCleanup(path)
  }

  function startLiveScreenshotSourceCleanup() {
    if (liveScreenshotSourceCleanupProcess.running
        || root.liveScreenshotSourceCleanupQueue.length === 0)
      return
    const queue = root.liveScreenshotSourceCleanupQueue.slice()
    const path = queue.shift()
    root.liveScreenshotSourceCleanupQueue = queue
    liveScreenshotSourceCleanupProcess.command = ["rm", "-f", path]
    liveScreenshotSourceCleanupProcess.running = true
  }

  function toggleLiveAnnotation() {
    if (root.liveAnnotationActive) {
      root.stopLiveAnnotation()
      return true
    }
    if (root.phase !== "idle")
      return false
    const screen = Quickshell.screens.length > 0
      ? Quickshell.screens[0] : null
    if (!screen) {
      root.message = qsTr("No display is available for live annotation.")
      return false
    }

    const annotations = root.copyAnnotations(root.liveAnnotations)
    root.liveScreenName = String(screen.name)
    root.liveAnnotationActive = true
    root.syncPassthroughShortcutBinding()
    root.passthroughEnabled = false
    root.presenterMode = ""
    root.freezeFrame = false
    root.clickHighlightVisible = false
    root.prepareCapture()
    root.liveAnnotations = annotations
    root.annotations = root.copyAnnotations(root.liveAnnotations)
    root.message = qsTr("Live annotation is ready")
    return true
  }

  function stopLiveAnnotation() {
    if (!root.liveAnnotationActive)
      return
    root.endLiveAnnotationZoom()
    root.pendingLiveCapture = false
    root.liveAnnotations = root.copyAnnotations(root.annotations)
    root.liveAnnotationActive = false
    root.syncPassthroughShortcutBinding()
    root.passthroughEnabled = false
    root.presenterMode = ""
    root.freezeFrame = false
    root.clickHighlightVisible = false
    root.liveScreenName = ""
    root.resetCapture()
  }

  function togglePassthrough() {
    if (!root.liveAnnotationActive)
      return false
    if (!root.passthroughAvailable) {
      root.resultMessage = qsTr(
        "Pointer passthrough is unavailable; build the optional Qt input helper."
      )
      resultMessageTimer.restart()
      return false
    }
    root.syncPassthroughShortcutBinding()
    if (!root.passthroughEnabled)
      root.endLiveAnnotationZoom()
    root.passthroughEnabled = !root.passthroughEnabled
    return true
  }

  function togglePresenterMode(mode) {
    if (!root.liveAnnotationActive
        || (mode !== "laser" && mode !== "spotlight"))
      return false
    root.presenterMode = root.presenterMode === mode ? "" : mode
    return true
  }

  function toggleFreezeFrame() {
    if (!root.liveAnnotationActive)
      return false
    root.freezeFrame = !root.freezeFrame
    if (root.freezeFrame)
      root.endLiveAnnotationZoom()
    return true
  }

  function showClickHighlight(x, y) {
    if (!root.liveAnnotationActive)
      return
    root.clickHighlightX = x
    root.clickHighlightY = y
    root.clickHighlightVisible = true
    clickHighlightTimer.restart()
  }

  function outputReady(screen, viewport, sourceSize, cleanSourceFrameReady) {
    if (root.phase !== "preparing" || !screen)
      return
    const name = String(screen.name)
    if (root.liveScreenshotSourceCapturePending
        && name === root.liveScreenshotSourceScreenName) {
      if (cleanSourceFrameReady !== true)
        return
      root.liveScreenshotSourceCapturePending = false
      root.liveScreenshotSourceScreenName = ""
      root.liveScreenshotSourceFrameReady(name)
      root.restorePreservedLiveZoom(true)
    } else if (root.liveScreenshotSourceCapturePending
        && cleanSourceFrameReady === true) {
      return
    }
    if (root.liveAnnotationActive) {
      if (name !== root.liveScreenName)
        return
      root.selectedScreen = screen
      root.cropGrabber = viewport
      root.captureScaleX = sourceSize.width > 0
        ? sourceSize.width / screen.width : 1
      root.captureScaleY = sourceSize.height > 0
        ? sourceSize.height / screen.height : 1
      root.liveCaptureSourceSize = sourceSize
      root.selectionStartX = 0
      root.selectionStartY = 0
      root.selectionEndX = screen.width
      root.selectionEndY = screen.height
      root.phase = "annotate"
      root.message = qsTr("Draw on the live display · Capture opens the screenshot editor")
      if (root.pendingLiveCapture) {
        root.pendingLiveCapture = false
        Qt.callLater(root.requestLiveScreenshot)
      }
      return
    }
    if (root.readyScreenNames.indexOf(name) < 0)
      root.readyScreenNames = root.readyScreenNames.concat([name])
    if (SettingsData.screenshotRememberRegion
        && root.activeCaptureMode === "region" && root.lastSelection
        && root.lastSelection.screenName === name
        && Number(root.lastSelection.width) >= 2
        && Number(root.lastSelection.height) >= 2) {
      root.selectedScreen = screen
      root.cropGrabber = viewport
      root.captureScaleX = sourceSize.width > 0
        ? sourceSize.width / screen.width : 1
      root.captureScaleY = sourceSize.height > 0
        ? sourceSize.height / screen.height : 1
      root.selectionStartX = Math.max(0, Math.min(
        screen.width, root.lastSelection.x
      ))
      root.selectionStartY = Math.max(0, Math.min(
        screen.height, root.lastSelection.y
      ))
      root.selectionEndX = Math.min(
        screen.width, root.selectionStartX + root.lastSelection.width
      )
      root.selectionEndY = Math.min(
        screen.height, root.selectionStartY + root.lastSelection.height
      )
    }
    root.finishScreenshotPreparationIfReady()
  }

  function finishScreenshotPreparationIfReady() {
    if (root.phase !== "preparing" || root.liveAnnotationActive
        || root.liveScreenshotSourceRestoreAnimationPending
        || root.readyScreenNames.length < Quickshell.screens.length)
      return
    root.phase = "select"
    root.message = root.activeCaptureMode === "display"
      ? qsTr("Click a display to capture its full screen")
      : qsTr("Drag region or Enter edits full frame")
  }

  function beginSelection(screen, x, y, viewport, sourceSize) {
    if (root.phase !== "select" || !screen)
      return
    root.zoomExportBaseState = null
    root.zoomExportApplied = false
    const previousScreen = root.selectedScreen
    root.selectedScreen = screen
    root.cropGrabber = viewport
    root.captureScaleX = sourceSize.width > 0
      ? sourceSize.width / screen.width : 1
    root.captureScaleY = sourceSize.height > 0
      ? sourceSize.height / screen.height : 1
    if (root.activeCaptureMode === "display") {
      root.selectionStartX = 0
      root.selectionStartY = 0
      root.selectionEndX = screen.width
      root.selectionEndY = screen.height
      root.selectionDragging = false
      root.selectionGesture = ""
      root.message = qsTr("%1 × %2 · Full display · Enter to annotate")
        .arg(Math.round(screen.width)).arg(Math.round(screen.height))
      return
    }

    const pointerX = Math.max(0, Math.min(screen.width, x))
    const pointerY = Math.max(0, Math.min(screen.height, y))
    if (previousScreen === screen && root.hasSelection
        && pointerX >= root.selectionX && pointerX <= root.selectionX + root.selectionWidth
        && pointerY >= root.selectionY && pointerY <= root.selectionY + root.selectionHeight) {
      root.selectionGesture = "move"
      root.selectionGestureLeft = root.selectionX
      root.selectionGestureTop = root.selectionY
      root.selectionGestureRight = root.selectionX + root.selectionWidth
      root.selectionGestureBottom = root.selectionY + root.selectionHeight
    } else {
      root.selectionStartX = pointerX
      root.selectionStartY = pointerY
      root.selectionEndX = pointerX
      root.selectionEndY = pointerY
      root.selectionGesture = "new"
    }
    root.selectionGestureX = pointerX
    root.selectionGestureY = pointerY
    root.selectionDragging = true
    root.message = ""
  }

  function selectFullScreen(screen, viewport, sourceSize) {
    if (root.phase !== "select" || !screen || !viewport || root.hasSelection)
      return false
    root.selectedScreen = screen
    root.cropGrabber = viewport
    root.captureScaleX = sourceSize.width > 0
      ? sourceSize.width / screen.width : 1
    root.captureScaleY = sourceSize.height > 0
      ? sourceSize.height / screen.height : 1
    root.selectionStartX = 0
    root.selectionStartY = 0
    root.selectionEndX = screen.width
    root.selectionEndY = screen.height
    root.selectionDragging = false
    root.selectionGesture = ""
    root.message = qsTr("%1 × %2 · Full display")
      .arg(Math.round(screen.width)).arg(Math.round(screen.height))
    return root.hasSelection
  }

  function updateSelection(screen, x, y) {
    if (!root.selectionDragging || root.selectedScreen !== screen)
      return
    const pointerX = Math.max(0, Math.min(screen.width, x))
    const pointerY = Math.max(0, Math.min(screen.height, y))
    if (root.selectionGesture === "move") {
      const width = root.selectionGestureRight - root.selectionGestureLeft
      const height = root.selectionGestureBottom - root.selectionGestureTop
      const left = Math.max(0, Math.min(
        screen.width - width,
        root.selectionGestureLeft + pointerX - root.selectionGestureX
      ))
      const top = Math.max(0, Math.min(
        screen.height - height,
        root.selectionGestureTop + pointerY - root.selectionGestureY
      ))
      root.selectionStartX = left
      root.selectionStartY = top
      root.selectionEndX = left + width
      root.selectionEndY = top + height
      return
    }
    if (root.selectionGesture === "resize") {
      let left = root.selectionGestureLeft
      let top = root.selectionGestureTop
      let right = root.selectionGestureRight
      let bottom = root.selectionGestureBottom
      if (root.selectionHandle.indexOf("w") >= 0)
        left = Math.min(pointerX, right - 2)
      if (root.selectionHandle.indexOf("e") >= 0)
        right = Math.max(pointerX, left + 2)
      if (root.selectionHandle.indexOf("n") >= 0)
        top = Math.min(pointerY, bottom - 2)
      if (root.selectionHandle.indexOf("s") >= 0)
        bottom = Math.max(pointerY, top + 2)
      root.selectionStartX = left
      root.selectionStartY = top
      root.selectionEndX = right
      root.selectionEndY = bottom
      return
    }
    root.selectionEndX = pointerX
    root.selectionEndY = pointerY
  }

  function beginSelectionResize(screen, handle, x, y) {
    if (root.phase !== "select" || root.selectedScreen !== screen
        || !root.hasSelection)
      return
    root.zoomExportBaseState = null
    root.zoomExportApplied = false
    root.selectionGesture = "resize"
    root.selectionHandle = handle
    root.selectionGestureX = x
    root.selectionGestureY = y
    root.selectionGestureLeft = root.selectionX
    root.selectionGestureTop = root.selectionY
    root.selectionGestureRight = root.selectionX + root.selectionWidth
    root.selectionGestureBottom = root.selectionY + root.selectionHeight
    root.selectionDragging = true
  }

  function finishSelection(screen) {
    if (root.selectedScreen !== screen)
      return
    root.selectionDragging = false
    root.selectionGesture = ""
    if (!root.hasSelection) {
      root.selectedScreen = null
      root.cropGrabber = null
      root.message = qsTr("Selection is too small. Drag to select a region.")
      return
    }
    root.message = qsTr("%1 × %2 · Enter to annotate").arg(
      Math.round(root.selectionWidth)
    ).arg(Math.round(root.selectionHeight))
    if (SettingsData.screenshotRememberRegion
        && root.activeCaptureMode === "region") {
      root.lastSelection = {
        screenName: String(screen.name),
        x: root.selectionX,
        y: root.selectionY,
        width: root.selectionWidth,
        height: root.selectionHeight
      }
      SettingsData.set("screenshotLastRegion", root.lastSelection)
    }
  }

  function setZoomViewport(screenName, width, height, zoom, panX, panY) {
    root.zoomExportApplied = false
    root.zoomViewport = {
      screenName: String(screenName),
      width: Number(width),
      height: Number(height),
      zoom: Number(zoom),
      panX: Number(panX),
      panY: Number(panY)
    }
  }

  function restoreZoomExportBaseState() {
    const state = root.zoomExportBaseState
    root.zoomExportBaseState = null
    root.zoomExportApplied = false
    if (!state || !root.selectedScreen
        || state.screenName !== String(root.selectedScreen.name))
      return
    root.selectionStartX = state.startX
    root.selectionStartY = state.startY
    root.selectionEndX = state.endX
    root.selectionEndY = state.endY
    root.captureScaleX = state.scaleX
    root.captureScaleY = state.scaleY
  }

  function applyZoomedExport() {
    if (root.zoomExportApplied)
      return true
    if (root.zoomExportBaseState)
      root.restoreZoomExportBaseState()
    if (root.zoomExportMode === "off")
      return true
    const screen = root.selectedScreen
    const viewport = root.zoomViewport
    if (!screen || !viewport
        || viewport.screenName !== String(screen.name)
        || viewport.zoom <= 1)
      return true

    const visibleLeft = Math.max(0, Math.min(
      screen.width, -viewport.panX / viewport.zoom
    ))
    const visibleTop = Math.max(0, Math.min(
      screen.height, -viewport.panY / viewport.zoom
    ))
    const visibleRight = Math.max(visibleLeft, Math.min(
      screen.width, (viewport.width - viewport.panX) / viewport.zoom
    ))
    const visibleBottom = Math.max(visibleTop, Math.min(
      screen.height, (viewport.height - viewport.panY) / viewport.zoom
    ))
    const selectedLeft = root.selectionX
    const selectedTop = root.selectionY
    const selectedRight = selectedLeft + root.selectionWidth
    const selectedBottom = selectedTop + root.selectionHeight
    const cropLeft = Math.max(visibleLeft, selectedLeft)
    const cropTop = Math.max(visibleTop, selectedTop)
    const cropRight = Math.min(visibleRight, selectedRight)
    const cropBottom = Math.min(visibleBottom, selectedBottom)
    const cropWidth = cropRight - cropLeft
    const cropHeight = cropBottom - cropTop
    if (cropWidth < 2 || cropHeight < 2) {
      root.showResultMessage(qsTr(
        "The zoomed view does not overlap the selected screenshot area."
      ))
      return false
    }

    const targetWidth = root.selectionWidth * root.captureScaleX
    const targetHeight = root.selectionHeight * root.captureScaleY
    root.zoomExportBaseState = {
      screenName: String(screen.name),
      startX: root.selectionStartX,
      startY: root.selectionStartY,
      endX: root.selectionEndX,
      endY: root.selectionEndY,
      scaleX: root.captureScaleX,
      scaleY: root.captureScaleY
    }
    root.selectionStartX = cropLeft
    root.selectionStartY = cropTop
    root.selectionEndX = cropRight
    root.selectionEndY = cropBottom
    if (root.zoomExportMode === "scaled-frame") {
      root.captureScaleX = targetWidth / cropWidth
      root.captureScaleY = targetHeight / cropHeight
    }
    root.zoomExportApplied = true
    return true
  }

  function confirm(copyToClipboard) {
    if ((root.phase !== "select" && root.phase !== "annotate")
        || !root.hasSelection || !root.cropGrabber)
      return
    if (mkdirProcess.running)
      return
    if (!root.applyZoomedExport())
      return
    const timestamp = new Date().toISOString().replace(/[:.]/g, "-")
    const requestedFormat = ["png", "webp", "avif"].indexOf(
      SettingsData.screenshotFormat
    ) >= 0 ? SettingsData.screenshotFormat : "png"
    root.outputPath = root.screenshotDirectory + "/MyQuickshell-" + timestamp
      + "." + requestedFormat
    root.saveReturnPhase = root.phase
    root.copyOnly = false
    root.copyAfterSave = copyToClipboard === true
    root.phase = "saving"
    root.message = qsTr("Saving screenshot…")
    mkdirProcess.command = ["mkdir", "-p", root.directoryForPath(root.outputPath)]
    mkdirProcess.running = true
  }

  function confirmSaveAs(path) {
    if ((root.phase !== "select" && root.phase !== "annotate")
        || !root.hasSelection || !root.cropGrabber || !path)
      return
    if (mkdirProcess.running)
      return
    if (!root.applyZoomedExport())
      return
    const isJpegPath = /\.jpe?g$/i.test(String(path))
    root.outputPath = isJpegPath
      ? String(path).replace(/\.jpe?g$/i, ".png") : path
    root.saveReturnPhase = root.phase
    root.copyOnly = false
    root.copyAfterSave = false
    root.phase = "saving"
    root.message = isJpegPath
      ? qsTr("JPEG is not supported; saving as PNG…")
      : qsTr("Saving screenshot…")
    mkdirProcess.command = [
      "mkdir", "-p", root.directoryForPath(root.outputPath)
    ]
    mkdirProcess.running = true
  }

  function copyScreenshot() {
    if ((root.phase !== "select" && root.phase !== "annotate")
        || !root.hasSelection || !root.cropGrabber || copyProcess.running
        || copyCleanupProcess.running)
      return
    if (!root.applyZoomedExport())
      return
    root.copySequence++
    root.copyOnly = true
    root.copyAfterSave = false
    root.outputPath = String(StandardPaths.writableLocation(
      StandardPaths.TempLocation
    )).replace(/^file:\/\//, "") + "/myquickshell-screenshot-copy-"
      + Date.now() + "-" + root.copySequence + ".png"
    root.saveReturnPhase = root.phase
    root.phase = "saving"
    root.message = qsTr("Preparing screenshot for clipboard…")
    Qt.callLater(root.saveCapturedImage)
  }

  function copyScreenshotText() {
    if ((root.phase !== "select" && root.phase !== "annotate")
        || !root.hasSelection || !root.cropGrabber
        || root.textCopyCapturePending
        || screenshotTextProcess.running
        || screenshotTextClipboardProcess.running
        || screenshotTextCleanupProcess.running)
      return

    root.textCopySequence++
    const captureSequence = root.textCopySequence
    root.textCopyImagePath = String(StandardPaths.writableLocation(
      StandardPaths.TempLocation
    )).replace(/^file:\/\//, "") + "/myquickshell-screenshot-text-"
      + Date.now() + "-" + root.textCopySequence + ".png"
    root.textCopyReturnPhase = root.phase
    root.phase = "saving"
    root.textCopyCapturePending = true
    screenshotTextCaptureDelay.start()
  }

  function captureScreenshotTextImage(captureSequence) {
    if (captureSequence !== root.textCopySequence
        || !root.textCopyCapturePending || root.phase !== "saving")
      return

    const grabber = root.cropGrabber
    const imagePath = root.textCopyImagePath
    const captureSize = Qt.size(
      Math.max(1, Math.round(root.selectionWidth * root.captureScaleX)),
      Math.max(1, Math.round(root.selectionHeight * root.captureScaleY))
    )
    if (!grabber || !grabber.grabToImage(function(result) {
      if (captureSequence !== root.textCopySequence
          || !root.textCopyCapturePending)
        return
      root.textCopyCapturePending = false
      if (root.phase === "saving")
        root.phase = root.textCopyReturnPhase
      if (!result.saveToFile(imagePath)) {
        root.resultMessage = qsTr("Could not prepare screenshot for text recognition.")
        resultMessageTimer.restart()
        root.cleanupScreenshotTextImage()
        return
      }
      screenshotTextProcess.command = [
        "tesseract", imagePath, "stdout"
      ]
      screenshotTextProcess.running = true
    }, captureSize)) {
      root.textCopyCapturePending = false
      if (root.phase === "saving")
        root.phase = root.textCopyReturnPhase
      root.resultMessage = qsTr("Could not capture screenshot for text recognition.")
      resultMessageTimer.restart()
      root.cleanupScreenshotTextImage()
    }
  }

  function cleanupScreenshotTextImage() {
    if (!root.textCopyImagePath || screenshotTextCleanupProcess.running)
      return
    screenshotTextCleanupProcess.command = [
      "rm", "-f", root.textCopyImagePath
    ]
    screenshotTextCleanupProcess.running = true
  }

  function directoryForPath(path) {
    const index = String(path).lastIndexOf("/")
    if (index <= 0)
      return "."
    return String(path).slice(0, index)
  }

  function editSelection() {
    if (root.phase !== "select" || !root.hasSelection)
      return
    root.phase = "annotate"
    if (root.captureFromLive && root.selectedScreen
        && String(root.selectedScreen.name) === root.captureLiveScreenName) {
      root.annotations = root.copyAnnotations(root.captureLiveAnnotations)
      root.annotationHistory = [root.copyAnnotations(root.annotations)]
      root.annotationHistoryIndex = 0
    }
    root.message = qsTr("Choose a tool, then draw inside the selection")
  }

  function setAnnotationTool(tool) {
    if (root.phase !== "annotate")
      return
    if (tool !== "select")
      root.setSelectedAnnotationIndexes([])
    root.annotationTool = tool
  }

  function setAnnotationColor(color) {
    if (root.phase !== "annotate")
      return
    const editingTextIndex = root.currentAnnotation
        && root.currentAnnotation.tool === "text"
        && root.annotationEditIndex >= 0
      ? root.annotationEditIndex : -1
    const targetIndex = root.annotationTool === "select"
      ? root.activeAnnotationIndex : editingTextIndex
    if (targetIndex < 0 || targetIndex >= root.annotations.length) {
      root.annotationColor = color
      return
    }
    const annotations = root.copyAnnotations(root.annotations)
    const storedColor = annotations[targetIndex].tool === "censor"
      ? Qt.rgba(color.r, color.g, color.b, 1)
      : Qt.rgba(color.r, color.g, color.b, color.a)
    if (annotations[targetIndex].color === storedColor)
      return
    annotations[targetIndex].color = storedColor
    annotations[targetIndex].colorCss = root.annotationColorCss(storedColor)
    root.annotations = annotations
    if (root.annotationEditIndex === targetIndex) {
      root.currentAnnotation = annotations[targetIndex]
      if (root.annotationEditOriginal) {
        root.annotationEditOriginal = Object.assign(
          {}, root.annotationEditOriginal, { color: storedColor }
        )
      }
    }
    root.commitAnnotationHistory()
  }

  function setAnnotationWidth(width) {
    if (root.phase !== "annotate")
      return
    const value = Math.max(1, Math.min(20, width))
    if (root.annotationTool === "select" && root.activeAnnotationIndex >= 0
        && root.activeAnnotationIndex < root.annotations.length) {
      const annotations = root.copyAnnotations(root.annotations)
      if (annotations[root.activeAnnotationIndex].width === value)
        return
      annotations[root.activeAnnotationIndex].width = value
      root.annotations = annotations
      root.commitAnnotationHistory()
      return
    }
    root.annotationWidth = value
  }

  function setShapeOption(propertyName, value) {
    if (root.phase !== "annotate")
      return
    const allowed = {
      shapeKind: ["rectangle", "ellipse", "polygon"],
      shapeStyle: ["outline", "highlight", "solid"]
    }
    if (propertyName === "polygonSides") {
      const sides = Math.max(3, Math.min(20, Math.round(Number(value))))
      if (!isFinite(sides))
        return
      value = sides
    } else if (!allowed[propertyName]
        || allowed[propertyName].indexOf(value) < 0) {
      return
    }

    const selectedShape = root.annotationTool === "select"
      && root.activeAnnotationIndex >= 0
      && root.activeAnnotationIndex < root.annotations.length
      && root.annotations[root.activeAnnotationIndex].tool === "shape"
    if (!selectedShape) {
      if (root[propertyName] !== value)
        root[propertyName] = value
      return
    }

    const annotations = root.copyAnnotations(root.annotations)
    if (annotations[root.activeAnnotationIndex][propertyName] === value)
      return
    annotations[root.activeAnnotationIndex][propertyName] = value
    root.annotations = annotations
    root.commitAnnotationHistory()
  }

  function setEraserMode(mode) {
    if (root.phase !== "annotate"
        || ["item", "annotation", "pixels"].indexOf(mode) < 0)
      return
    root.eraserMode = mode
  }

  function setSelectedAnnotationTransform(propertyName, value) {
    if (root.phase !== "annotate" || root.annotationTool !== "select"
        || root.activeAnnotationIndex < 0
        || root.activeAnnotationIndex >= root.annotations.length
        || ["zoom", "stretchX", "stretchY", "blur"].indexOf(propertyName) < 0)
      return
    const transformValue = Number(value)
    if (!isFinite(transformValue))
      return
    const annotations = root.copyAnnotations(root.annotations)
    const annotation = annotations[root.activeAnnotationIndex]
    const maximum = propertyName === "blur" ? 1 : 5
    const normalized = Math.max(0.1, Math.min(maximum, transformValue))
    if (Math.abs((Number(annotation[propertyName]) || 1) - normalized) < 0.001)
      return
    annotation[propertyName] = normalized
    root.annotations = annotations
    root.commitAnnotationHistory()
  }

  function copyAnnotations(source) {
    return source.map(function(annotation) {
      return Object.assign({}, annotation, {
        color: Qt.rgba(
          annotation.color.r, annotation.color.g,
          annotation.color.b, annotation.color.a
        ),
        colorCss: annotation.colorCss
          || root.annotationColorCss(annotation.color),
        points: annotation.points.map(function(point) {
          return { x: point.x, y: point.y }
        }),
        erasures: (annotation.erasures || []).map(function(erase) {
          return {
            width: erase.width,
            points: erase.points.map(function(point) {
              return { x: point.x, y: point.y }
            })
          }
        })
      })
    })
  }

  function annotationColorCss(color) {
    return "rgba(" + Math.round(color.r * 255) + ", "
      + Math.round(color.g * 255) + ", "
      + Math.round(color.b * 255) + ", " + color.a + ")"
  }

  function commitAnnotationHistory() {
    const history = root.annotationHistory.slice(0, root.annotationHistoryIndex + 1)
    history.push(root.copyAnnotations(root.annotations))
    root.annotationHistory = history
    root.annotationHistoryIndex = history.length - 1
  }

  function annotationBounds(annotation, includeStroke, ignoreTransform) {
    let points = annotation.points || []
    if (points.length === 0)
      return null
    if (annotation.tool === "shape" && points.length > 1)
      points = [points[0], points[points.length - 1]]
    let left = points[0].x
    let right = points[0].x
    let top = points[0].y
    let bottom = points[0].y
    for (let i = 1; i < points.length; i++) {
      left = Math.min(left, points[i].x)
      right = Math.max(right, points[i].x)
      top = Math.min(top, points[i].y)
      bottom = Math.max(bottom, points[i].y)
    }
    if (annotation.tool === "text") {
      const fontSize = Theme.fontSizeMedium
      top = Math.min(top, points[0].y - fontSize)
      bottom = Math.max(bottom, points[0].y + fontSize * 0.25)
      right = Math.max(
        right,
        points[0].x + Math.max(
          fontSize, String(annotation.text || "").length * fontSize * 0.65
        )
      )
    }
    if (annotation.tool === "circlecount") {
      const radius = Math.max(12, (annotation.width || 3) * 3)
      left = Math.min(left, points[0].x - radius)
      right = Math.max(right, points[0].x + radius)
      top = Math.min(top, points[0].y - radius)
      bottom = Math.max(bottom, points[0].y + radius)
    }
    const margin = includeStroke
      ? Math.max(annotation.tool === "arrow" ? 18 : 10,
        (annotation.width || 3) * 2) : 0
    left -= margin
    top -= margin
    right += margin
    bottom += margin
    if (!ignoreTransform) {
      const zoom = Math.max(0.1, Number(annotation.zoom) || 1)
      const scaleX = zoom * Math.max(0.1, Number(annotation.stretchX) || 1)
      const scaleY = zoom * Math.max(0.1, Number(annotation.stretchY) || 1)
      const centerX = (left + right) / 2
      const centerY = (top + bottom) / 2
      const halfWidth = (right - left) * scaleX / 2
      const halfHeight = (bottom - top) * scaleY / 2
      left = centerX - halfWidth
      right = centerX + halfWidth
      top = centerY - halfHeight
      bottom = centerY + halfHeight
    }
    return { left: left, top: top, right: right, bottom: bottom }
  }

  function annotationAt(x, y) {
    for (let i = root.annotations.length - 1; i >= 0; i--) {
      const bounds = root.annotationBounds(root.annotations[i], true)
      if (bounds && x >= bounds.left && x <= bounds.right
          && y >= bounds.top && y <= bounds.bottom)
        return i
    }
    return -1
  }

  function strokeTouchesBounds(points, width, bounds) {
    if (!points || points.length === 0 || !bounds)
      return false
    const radius = Math.max(1, Number(width) || 3) / 2
    const left = bounds.left - radius
    const top = bounds.top - radius
    const right = bounds.right + radius
    const bottom = bounds.bottom + radius
    if (points.length === 1) {
      const point = points[0]
      return point.x >= left && point.x <= right
        && point.y >= top && point.y <= bottom
    }
    for (let i = 1; i < points.length; i++) {
      const start = points[i - 1]
      const end = points[i]
      const dx = end.x - start.x
      const dy = end.y - start.y
      const p = [-dx, dx, -dy, dy]
      const q = [
        start.x - left, right - start.x,
        start.y - top, bottom - start.y
      ]
      let minimum = 0
      let maximum = 1
      let intersects = true
      for (let edge = 0; edge < 4; edge++) {
        if (p[edge] === 0) {
          if (q[edge] < 0) {
            intersects = false
            break
          }
        } else {
          const ratio = q[edge] / p[edge]
          if (p[edge] < 0)
            minimum = Math.max(minimum, ratio)
          else
            maximum = Math.min(maximum, ratio)
          if (minimum > maximum) {
            intersects = false
            break
          }
        }
      }
      if (intersects)
        return true
    }
    return false
  }

  function finishEraserAnnotation() {
    const eraser = root.currentAnnotation
    const eraserIndex = root.annotationEditIndex
    if (!eraser || eraserIndex < 0 || eraserIndex >= root.annotations.length)
      return
    const annotations = root.annotations.slice()
    if (eraser.eraserMode === "pixels") {
      annotations[eraserIndex] = eraser
      root.annotations = annotations
      root.currentAnnotation = null
      root.annotationEditIndex = -1
      root.annotationEditOriginal = null
      root.annotationIsNew = false
      root.commitAnnotationHistory()
      root.setSelectedAnnotationIndexes([])
      return
    }

    const remaining = []
    let changed = false
    for (let i = 0; i < annotations.length; i++) {
      const annotation = annotations[i]
      if (i === eraserIndex)
        continue
      const bounds = root.annotationBounds(annotation, true)
      const touched = root.strokeTouchesBounds(
        eraser.points, eraser.width, bounds
      )
      if (!touched) {
        remaining.push(annotation)
        continue
      }
      if (eraser.eraserMode === "item") {
        changed = true
        continue
      }
      if (annotation.tool === "eraser") {
        remaining.push(annotation)
        continue
      }
      const erasures = (annotation.erasures || []).slice()
      erasures.push({
        width: eraser.width,
        points: eraser.points.map(function(point) {
          return { x: point.x, y: point.y }
        })
      })
      remaining.push(Object.assign({}, annotation, { erasures: erasures }))
      changed = true
    }
    root.annotations = remaining
    root.currentAnnotation = null
    root.annotationEditIndex = -1
    root.annotationEditOriginal = null
    root.annotationIsNew = false
    root.setSelectedAnnotationIndexes([])
    if (changed)
      root.commitAnnotationHistory()
  }

  function setSelectedAnnotationIndexes(indexes) {
    const selected = []
    for (const value of indexes) {
      const index = Number(value)
      if (isFinite(index) && Math.floor(index) === index && index >= 0
          && index < root.annotations.length && selected.indexOf(index) < 0)
        selected.push(index)
    }
    root.selectedAnnotationIndexes = selected
    root.activeAnnotationIndex = selected.length > 0
      ? selected[selected.length - 1] : -1
    if (selected.length === 0)
      root.annotationSelectionAnchorIndex = -1
  }

  function toggleAnnotationSelection(index) {
    const selected = root.selectedAnnotationIndexes.slice()
    const selectedAt = selected.indexOf(index)
    if (selectedAt >= 0)
      selected.splice(selectedAt, 1)
    else
      selected.push(index)
    root.setSelectedAnnotationIndexes(selected)
  }

  function selectAnnotation(index, modifiers) {
    if (index < 0 || index >= root.annotations.length)
      return
    const flags = Number(modifiers) || 0
    const control = (flags & (Qt.ControlModifier | Qt.MetaModifier)) !== 0
    const shift = (flags & Qt.ShiftModifier) !== 0
    if (shift) {
      const anchor = root.annotationSelectionAnchorIndex >= 0
        ? root.annotationSelectionAnchorIndex
        : root.activeAnnotationIndex >= 0
          ? root.activeAnnotationIndex : index
      if (root.annotationSelectionAnchorIndex < 0)
        root.annotationSelectionAnchorIndex = anchor
      const range = []
      for (let i = Math.min(anchor, index); i <= Math.max(anchor, index); i++)
        if (i !== index)
          range.push(i)
      range.push(index)
      const combined = control
        ? root.selectedAnnotationIndexes.filter(function(selectedIndex) {
            return selectedIndex !== index
          }).concat(range)
        : range
      root.setSelectedAnnotationIndexes(combined)
    } else if (control) {
      root.toggleAnnotationSelection(index)
      root.annotationSelectionAnchorIndex = index
    } else {
      root.setSelectedAnnotationIndexes([index])
      root.annotationSelectionAnchorIndex = index
    }
  }

  function moveAnnotations(indexes, dx, dy) {
    const validIndexes = indexes.filter(function(index) {
      return index >= 0 && index < root.annotations.length
    })
    if (validIndexes.length === 0)
      return
    let left = Infinity
    let top = Infinity
    let right = -Infinity
    let bottom = -Infinity
    for (const index of validIndexes) {
      const bounds = root.annotationBounds(root.annotations[index], false)
      if (!bounds)
        continue
      left = Math.min(left, bounds.left)
      top = Math.min(top, bounds.top)
      right = Math.max(right, bounds.right)
      bottom = Math.max(bottom, bounds.bottom)
    }
    if (!isFinite(left))
      return
    const safeX = Math.max(
      root.selectionX - left,
      Math.min(root.selectionX + root.selectionWidth - right, dx)
    )
    const safeY = Math.max(
      root.selectionY - top,
      Math.min(root.selectionY + root.selectionHeight - bottom, dy)
    )
    const annotations = root.copyAnnotations(root.annotations)
    for (const index of validIndexes) {
      annotations[index].points = annotations[index].points.map(
        function(point) {
          return { x: point.x + safeX, y: point.y + safeY }
        }
      )
      annotations[index].erasures =
        (annotations[index].erasures || []).map(function(erase) {
          return {
            width: erase.width,
            points: erase.points.map(function(point) {
              return { x: point.x + safeX, y: point.y + safeY }
            })
          }
        })
    }
    root.annotations = annotations
  }

  function beginAnnotation(screen, x, y, modifiers) {
    if (root.phase !== "annotate" || root.selectedScreen !== screen)
      return
    if (root.liveAnnotationActive && root.presenterMode !== "")
      return
    if (root.annotationTool === "select") {
      const index = root.annotationAt(x, y)
      const modifierFlags = Number(modifiers) || 0
      const control = (modifierFlags
        & (Qt.ControlModifier | Qt.MetaModifier)) !== 0
      const shift = (modifierFlags & Qt.ShiftModifier) !== 0
      if (index >= 0) {
        const selected = root.selectedAnnotationIndexes.slice()
        const wasSelected = selected.indexOf(index) >= 0
        if (control || shift) {
          root.selectAnnotation(index, modifierFlags)
        } else if (!wasSelected) {
          root.selectAnnotation(index, modifierFlags)
        } else {
          root.setSelectedAnnotationIndexes(
            root.selectedAnnotationIndexes.filter(function(selectedIndex) {
              return selectedIndex !== index
            }).concat([index])
          )
          root.annotationSelectionAnchorIndex = index
        }
        if (root.selectedAnnotationIndexes.indexOf(index) < 0) {
          root.annotationMoveIndexes = []
          root.annotationMoveChanged = false
          return
        }
        root.annotationMoveIndexes =
          root.selectedAnnotationIndexes.slice()
        root.annotationMoveChanged = false
      } else {
        root.annotationMoveIndexes = []
        root.annotationMoveChanged = false
        root.annotationMarqueeActive = true
        root.annotationMarqueeBase = control || shift
          ? root.selectedAnnotationIndexes.slice() : []
        if (!control && !shift)
          root.setSelectedAnnotationIndexes([])
        root.annotationMarqueeStartX = x
        root.annotationMarqueeStartY = y
        root.annotationMarqueeEndX = x
        root.annotationMarqueeEndY = y
      }
      root.annotationMoveX = x
      root.annotationMoveY = y
      return
    }
    if (root.annotationTool === "text") {
      const existing = root.annotationAt(x, y)
      if (existing >= 0 && root.annotations[existing].tool === "text") {
        root.setSelectedAnnotationIndexes([existing])
        root.editSelectedText()
        return
      }
    }
    let count = 0
    if (root.annotationTool === "circlecount") {
      count = root.nextCircleCount
      root.nextCircleCount++
    }
    const annotationColor = root.annotationTool === "censor"
      ? Qt.rgba(
        root.annotationColor.r, root.annotationColor.g,
        root.annotationColor.b, 1
      )
      : Qt.rgba(
        root.annotationColor.r, root.annotationColor.g,
        root.annotationColor.b, root.annotationColor.a
      )
    const annotation = {
      tool: root.annotationTool,
      eraserMode: root.eraserMode,
      shapeKind: root.annotationTool === "shape" ? root.shapeKind : "rectangle",
      shapeStyle: root.annotationTool === "shape" ? root.shapeStyle : "outline",
      polygonSides: root.annotationTool === "shape" ? root.polygonSides : 5,
      color: annotationColor,
      colorCss: root.annotationColorCss(annotationColor),
      width: root.annotationWidth,
      zoom: 1,
      stretchX: 1,
      stretchY: 1,
      blur: 0.55,
      count: count,
      text: "",
      points: [{ x: x, y: y }]
    }
    root.annotationEditIndex = root.annotations.length
    root.annotationIsNew = true
    root.currentAnnotation = annotation
    root.annotations = root.annotations.concat([annotation])
    if (root.annotationTool === "text") {
      root.setSelectedAnnotationIndexes([root.annotationEditIndex])
      root.annotationSelectionAnchorIndex = root.annotationEditIndex
    } else {
      root.setSelectedAnnotationIndexes([])
    }
  }

  function selectAnnotationAt(screen, x, y) {
    if (root.phase !== "annotate" || root.selectedScreen !== screen)
      return
    const index = root.annotationAt(x, y)
    if (index >= 0)
      root.selectAnnotation(index, Qt.NoModifier)
    else
      root.setSelectedAnnotationIndexes([])
  }

  function updateAnnotation(screen, x, y) {
    if (root.phase !== "annotate" || root.selectedScreen !== screen)
      return
    if (root.annotationMarqueeActive) {
      root.annotationMarqueeEndX = x
      root.annotationMarqueeEndY = y
      const left = Math.min(root.annotationMarqueeStartX, x)
      const top = Math.min(root.annotationMarqueeStartY, y)
      const right = Math.max(root.annotationMarqueeStartX, x)
      const bottom = Math.max(root.annotationMarqueeStartY, y)
      const selected = root.annotationMarqueeBase.slice()
      for (let i = 0; i < root.annotations.length; i++) {
        const bounds = root.annotationBounds(root.annotations[i], false)
        if (bounds && bounds.right >= left && bounds.left <= right
            && bounds.bottom >= top && bounds.top <= bottom
            && selected.indexOf(i) < 0)
          selected.push(i)
      }
      root.setSelectedAnnotationIndexes(selected)
      return
    }
    if (root.annotationMoveIndexes.length > 0) {
      const deltaX = x - root.annotationMoveX
      const deltaY = y - root.annotationMoveY
      root.moveAnnotations(root.annotationMoveIndexes, deltaX, deltaY)
      root.annotationMoveX = x
      root.annotationMoveY = y
      root.annotationMoveChanged = root.annotationMoveChanged
        || deltaX !== 0 || deltaY !== 0
      return
    }
    if (!root.currentAnnotation)
      return
    const current = Object.assign({}, root.currentAnnotation)
    current.points = root.currentAnnotation.points.concat([{ x: x, y: y }])
    root.currentAnnotation = current
  }

  function finishAnnotation(screen) {
    if (root.selectedScreen !== screen)
      return
    if (root.annotationMarqueeActive) {
      root.annotationMarqueeActive = false
      root.annotationMarqueeBase = []
      if (root.annotationSelectionAnchorIndex < 0)
        root.annotationSelectionAnchorIndex = root.activeAnnotationIndex
      return
    }
    if (root.annotationMoveIndexes.length > 0) {
      if (root.annotationMoveChanged)
        root.commitAnnotationHistory()
      root.annotationMoveIndexes = []
      root.annotationMoveChanged = false
      return
    }
    if (root.currentAnnotation
        && root.currentAnnotation.tool === "eraser") {
      root.finishEraserAnnotation()
      return
    }
    if (!root.currentAnnotation
        || root.currentAnnotation.tool === "text")
      return
    const annotations = root.annotations.slice()
    if (root.annotationEditIndex >= 0
        && root.annotationEditIndex < annotations.length) {
      annotations[root.annotationEditIndex] = root.currentAnnotation
      root.annotations = annotations
    }
    root.currentAnnotation = null
    root.annotationEditIndex = -1
    root.annotationEditOriginal = null
    root.annotationIsNew = false
    root.commitAnnotationHistory()
    if (root.annotationTool !== "select")
      root.setSelectedAnnotationIndexes([])
  }

  function commitTextAnnotation() {
    if (!root.currentAnnotation
        || root.currentAnnotation.tool !== "text")
      return
    if (root.currentAnnotation.text.trim() === "") {
      root.cancelCurrentAnnotation()
      return
    }
    root.currentAnnotation = null
    root.annotationEditIndex = -1
    root.annotationEditOriginal = null
    root.annotationIsNew = false
    root.commitAnnotationHistory()
    if (root.annotationTool !== "select")
      root.setSelectedAnnotationIndexes([])
  }

  function updateAnnotationText(text) {
    if (root.phase !== "annotate" || root.annotationEditIndex < 0)
      return
    const current = Object.assign(
      {}, root.annotations[root.annotationEditIndex], { text: text }
    )
    root.currentAnnotation = current
    const annotations = root.annotations.slice()
    annotations[root.annotationEditIndex] = current
    root.annotations = annotations
  }

  function editSelectedText() {
    if (root.phase !== "annotate" || root.activeAnnotationIndex < 0
        || root.annotations[root.activeAnnotationIndex].tool !== "text")
      return
    root.annotationEditIndex = root.activeAnnotationIndex
    root.annotationIsNew = false
    root.currentAnnotation = Object.assign(
      {}, root.annotations[root.annotationEditIndex]
    )
    root.annotationEditOriginal = root.copyAnnotations([
      root.currentAnnotation
    ])[0]
  }

  function cancelCurrentAnnotation() {
    if (!root.currentAnnotation)
      return
    if (root.annotationIsNew) {
      root.annotations = root.annotations.slice(0, -1)
      root.setSelectedAnnotationIndexes([])
    } else if (root.annotationEditIndex >= 0) {
      const annotations = root.annotations.slice()
      annotations[root.annotationEditIndex] = root.annotationEditOriginal
      root.annotations = annotations
    }
    root.currentAnnotation = null
    root.annotationEditIndex = -1
    root.annotationEditOriginal = null
    root.annotationIsNew = false
    if (root.annotationTool !== "select")
      root.setSelectedAnnotationIndexes([])
  }

  function undoAnnotation() {
    if (root.phase !== "annotate")
      return
    if (root.currentAnnotation)
      root.cancelCurrentAnnotation()
    if (root.annotationHistoryIndex <= 0)
      return
    root.annotationHistoryIndex--
    root.annotations = root.copyAnnotations(
      root.annotationHistory[root.annotationHistoryIndex]
    )
    root.setSelectedAnnotationIndexes([])
  }

  function redoAnnotation() {
    if (root.phase !== "annotate"
        || root.annotationHistoryIndex >= root.annotationHistory.length - 1)
      return
    root.annotationHistoryIndex++
    root.annotations = root.copyAnnotations(
      root.annotationHistory[root.annotationHistoryIndex]
    )
    root.setSelectedAnnotationIndexes([])
  }

  function deleteSelectedAnnotation() {
    if (root.phase !== "annotate" || root.activeAnnotationIndex < 0)
      return
    const indexes = root.selectedAnnotationIndexes.length > 0
      ? root.selectedAnnotationIndexes.slice()
      : [root.activeAnnotationIndex]
    if (root.currentAnnotation
        && indexes.indexOf(root.annotationEditIndex) >= 0) {
      root.currentAnnotation = null
      root.annotationEditIndex = -1
      root.annotationEditOriginal = null
      root.annotationIsNew = false
    }
    const annotations = root.annotations.slice()
    indexes.sort(function(a, b) { return b - a })
    for (const index of indexes) {
      if (index >= 0 && index < annotations.length)
        annotations.splice(index, 1)
    }
    root.annotations = annotations
    root.setSelectedAnnotationIndexes([])
    root.commitAnnotationHistory()
  }

  function nudgeSelection(dx, dy, resize) {
    if (root.phase !== "select" || !root.hasSelection || !root.selectedScreen)
      return
    const screen = root.selectedScreen
    let left = root.selectionX
    let top = root.selectionY
    let right = left + root.selectionWidth
    let bottom = top + root.selectionHeight
    if (resize) {
      right = Math.max(left + 2, Math.min(screen.width, right + dx))
      bottom = Math.max(top + 2, Math.min(screen.height, bottom + dy))
    } else {
      left = Math.max(0, Math.min(screen.width - (right - left), left + dx))
      top = Math.max(0, Math.min(screen.height - (bottom - top), top + dy))
      right = left + root.selectionWidth
      bottom = top + root.selectionHeight
    }
    root.selectionStartX = left
    root.selectionStartY = top
    root.selectionEndX = right
    root.selectionEndY = bottom
  }

  function nudgeSelectedAnnotation(dx, dy) {
    if (root.phase !== "annotate" || root.activeAnnotationIndex < 0)
      return
    const indexes = root.selectedAnnotationIndexes.length > 0
      ? root.selectedAnnotationIndexes : [root.activeAnnotationIndex]
    root.moveAnnotations(indexes, dx, dy)
    root.commitAnnotationHistory()
  }

  function beginSaveAs(path) {
    root.confirmSaveAs(path)
  }

  function resetCapture() {
    liveScreenshotSourceZoomRestoreDelay.stop()
    root.liveScreenshotSourceRestoreAnimationPending = false
    root.restorePreservedLiveZoom(false)
    screenshotTextCaptureDelay.stop()
    root.zoomExportApplied = false
    root.zoomExportBaseState = null
    root.liveScreenshotSourceCapturePending = false
    root.liveScreenshotSourceScreenName = ""
    root.textCopySequence++
    root.textCopyCapturePending = false
    root.clearPixelSampleSource()
    root.webpSourcePath = ""
    root.webpEncodeSucceeded = false
    root.avifSourcePath = ""
    root.avifEncodeSucceeded = false
    root.currentAnnotation = null
    root.annotationEditIndex = -1
    root.annotationEditOriginal = null
    root.annotationIsNew = false
    root.annotationMoveIndexes = []
    root.annotationMoveChanged = false
    root.annotationMarqueeActive = false
    root.annotationMarqueeBase = []
    root.activeAnnotationIndex = -1
    root.selectedAnnotationIndexes = []
    root.annotationSelectionAnchorIndex = -1
    root.selectionGesture = ""
    root.selectionDragging = false
    root.selectionStartX = 0
    root.selectionStartY = 0
    root.selectionEndX = 0
    root.selectionEndY = 0
    root.readyScreenNames = []
    root.annotations = []
    root.annotationHistory = [[]]
    root.annotationHistoryIndex = 0
    root.selectedScreen = null
    root.cropGrabber = null
    root.captureFromLive = false
    root.captureLiveScreenName = ""
    root.captureLiveAnnotations = []
    root.cleanupLiveScreenshotSource()
    root.phase = "idle"
    root.message = ""
  }

  function cancel() {
    if (root.liveAnnotationActive) {
      root.stopLiveAnnotation()
      return
    }
    if (root.phase === "idle")
      return
    captureDelayTimer.stop()
    root.resetCapture()
    if (root.suspendedLiveAnnotationState)
      root.restoreLiveAnnotationState(root.suspendedLiveAnnotationState)
  }

  function saveCapturedImage() {
    const grabber = root.cropGrabber
    if (!grabber || !grabber.grabToImage(function(result) {
      const isWebp = root.outputPath.toLowerCase().endsWith(".webp")
      const isAvif = root.outputPath.toLowerCase().endsWith(".avif")
      const imagePath = isWebp || isAvif
        ? root.outputPath + ".source.png" : root.outputPath
      if (!result.saveToFile(imagePath)) {
        root.message = qsTr("Could not write the screenshot file.")
        root.phase = root.saveReturnPhase
        if (root.copyOnly) {
          copyCleanupProcess.command = ["rm", "-f", imagePath]
          copyCleanupProcess.running = true
        }
        root.copyOnly = false
        console.warn("ScreenshotService: failed to save", imagePath)
        return
      }

      if (root.copyOnly) {
        root.copyOnly = false
        root.phase = root.saveReturnPhase
        root.message = ""
        root.copyFileToClipboard(imagePath, true)
      } else if (isWebp) {
        root.webpSourcePath = imagePath
        webpProcess.command = [
          "cwebp", "-lossless", "-z", "6", imagePath, "-o", root.outputPath
        ]
        webpProcess.running = true
      } else if (isAvif) {
        root.avifSourcePath = imagePath
        avifProcess.command = [
          "avifenc", "--lossless", imagePath, root.outputPath
        ]
        avifProcess.running = true
      } else {
        root.finishCapturedFile(root.outputPath)
      }
    }, Qt.size(
      Math.max(1, Math.round(root.selectionWidth * root.captureScaleX)),
      Math.max(1, Math.round(root.selectionHeight * root.captureScaleY))
    ))) {
      root.message = qsTr("Could not capture the selected region.")
      root.phase = root.saveReturnPhase
      root.copyOnly = false
      console.warn("ScreenshotService: could not grab the selected region")
    }
  }

  function copyFileToClipboard(path, temporary) {
    const queue = root.clipboardQueue.slice()
    queue.push({ path: path, temporary: temporary })
    root.clipboardQueue = queue
    root.startClipboardCopy()
  }

  function startClipboardCopy() {
    if (copyProcess.running || copyCleanupProcess.running
        || root.clipboardQueue.length === 0)
      return
    const queue = root.clipboardQueue.slice()
    const next = queue.shift()
    root.clipboardQueue = queue
    let mimeType = "image/png"
    const lowerPath = String(next.path).toLowerCase()
    if (lowerPath.endsWith(".webp"))
      mimeType = "image/webp"
    else if (lowerPath.endsWith(".avif"))
      mimeType = "image/avif"
    else if (lowerPath.endsWith(".jpg") || lowerPath.endsWith(".jpeg"))
      mimeType = "image/jpeg"
    root.clipboardCopyOnly = next.temporary
    root.copyTempPath = next.temporary ? next.path : ""
    copyProcess.command = [
      "sh", "-c", "wl-copy --type " + mimeType + " < \"$1\"",
      "myquickshell-screenshot-copy", next.path
    ]
    copyProcess.running = true
  }

  function finishCapturedFile(savedPath) {
    const shouldCopy = root.copyAfterSave
    root.copyAfterSave = false
    root.resetCapture()
    root.resultMessage = qsTr("Screenshot saved: %1").arg(savedPath)
    resultMessageTimer.restart()
    if (root.suspendedLiveAnnotationState)
      root.restoreLiveAnnotationState(root.suspendedLiveAnnotationState)
    if (shouldCopy)
      root.copyFileToClipboard(savedPath, false)
  }

  function pathFromUrl(url) {
    const value = String(url)
    if (!value.startsWith("file://"))
      return value
    return decodeURIComponent(value.replace(/^file:\/\//, ""))
  }

  function urlForPath(path) {
    return "file://" + encodeURI(String(path))
  }

  function shellQuote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'"
  }

  function luaString(value) {
    return JSON.stringify(String(value))
  }

  function dispatchLua(statement) {
    Hyprland.dispatch("function() " + statement + " end")
  }

  function setLiveAnnotationZoomScale(scale) {
    if (!root.liveAnnotationActive || root.freezeFrame)
      return false

    const requestedScale = Math.max(1, Math.min(8, Number(scale) || 1))
    if (requestedScale <= 1) {
      root.endLiveAnnotationZoom()
      return true
    }

    if (root.passthroughEnabled) {
      root.message = qsTr("Live zoom is unavailable while pointer passthrough is on.")
      return false
    }

    root.pendingLiveAnnotationZoomScale = requestedScale
    root.liveAnnotationZoomError = ""
    if (root.liveAnnotationZoomConfigPending)
      return true
    if (!root.liveAnnotationZoomOriginalConfig) {
      root.liveAnnotationZoomConfigPending = true
      root.liveAnnotationZoomConfigIndex = 0
      root.liveAnnotationZoomConfigValues = []
      liveAnnotationZoomConfigProcess.command = [
        "hyprctl", "-j", "getoption",
        root.liveAnnotationZoomConfigOptions[0]
      ]
      liveAnnotationZoomConfigProcess.running = true
      return true
    }

    root.applyLiveAnnotationZoomScale()
    return true
  }

  function applyLiveAnnotationZoomScale() {
    if (!root.liveAnnotationActive || !root.liveAnnotationZoomOriginalConfig)
      return

    const original = root.liveAnnotationZoomOriginalConfig
    const factor = Math.min(
      10, original.factor * root.pendingLiveAnnotationZoomScale
    )
    root.liveAnnotationZoomFactor = factor
    root.liveAnnotationZoomScale = factor / original.factor
    root.liveAnnotationZoomConfigApplied = true
    root.dispatchLua(
      "hl.config({ cursor = { zoom_factor = " + factor
        + ", zoom_rigid = false, zoom_detached_camera = false }})"
    )
  }

  function completeLiveAnnotationZoomConfigQuery(exitCode, stdout, stderr) {
    if (!root.liveAnnotationZoomConfigPending)
      return
    if (!root.liveAnnotationActive) {
      root.liveAnnotationZoomConfigPending = false
      return
    }
    if (exitCode !== 0) {
      root.failLiveAnnotationZoomConfig(stderr.trim()
        || qsTr("could not read Hyprland zoom settings"))
      return
    }

    let option
    try {
      option = JSON.parse(stdout)
    } catch (error) {
      root.failLiveAnnotationZoomConfig(
        qsTr("Hyprland returned invalid zoom settings")
      )
      return
    }
    if (!option || typeof option !== "object") {
      root.failLiveAnnotationZoomConfig(
        qsTr("Hyprland returned invalid zoom settings")
      )
      return
    }

    const index = root.liveAnnotationZoomConfigIndex
    const values = root.liveAnnotationZoomConfigValues.slice()
    if (index === 0) {
      const factor = Number(option.float)
      if (!Number.isFinite(factor) || factor < 1 || factor > 10) {
        root.failLiveAnnotationZoomConfig(
          qsTr("Hyprland returned incomplete zoom settings")
        )
        return
      }
      values.push(factor)
    } else {
      if (typeof option.bool !== "boolean") {
        root.failLiveAnnotationZoomConfig(
          qsTr("Hyprland returned incomplete zoom settings")
        )
        return
      }
      values.push(option.bool)
    }
    root.liveAnnotationZoomConfigValues = values
    if (index + 1 < root.liveAnnotationZoomConfigOptions.length) {
      root.liveAnnotationZoomConfigIndex = index + 1
      Qt.callLater(function() {
        if (!root.liveAnnotationZoomConfigPending)
          return
        liveAnnotationZoomConfigProcess.command = [
          "hyprctl", "-j", "getoption",
          root.liveAnnotationZoomConfigOptions[root.liveAnnotationZoomConfigIndex]
        ]
        liveAnnotationZoomConfigProcess.running = true
      })
      return
    }

    root.liveAnnotationZoomConfigPending = false
    root.liveAnnotationZoomOriginalConfig = {
      factor: values[0],
      rigid: values[1],
      detachedCamera: values[2]
    }
    root.applyLiveAnnotationZoomScale()
  }

  function failLiveAnnotationZoomConfig(detail) {
    root.liveAnnotationZoomConfigPending = false
    root.liveAnnotationZoomConfigValues = []
    root.pendingLiveAnnotationZoomScale = 1
    root.liveAnnotationZoomError = detail
    root.message = qsTr("Live zoom unavailable: %1").arg(detail)
    console.warn("ScreenshotService: unable to read Hyprland zoom settings.",
      detail)
  }

  function endLiveAnnotationZoom() {
    const original = root.liveAnnotationZoomOriginalConfig
    root.liveAnnotationZoomConfigPending = false
    if (original && root.liveAnnotationZoomConfigApplied) {
      root.dispatchLua(
        "hl.config({ cursor = { zoom_factor = " + original.factor
          + ", zoom_rigid = " + (original.rigid ? "true" : "false")
          + ", zoom_detached_camera = "
          + (original.detachedCamera ? "true" : "false") + " }})"
      )
    }
    root.liveAnnotationZoomScale = 1
    root.liveAnnotationZoomFactor = 1
    root.liveAnnotationZoomOriginalConfig = null
    root.liveAnnotationZoomConfigApplied = false
    root.liveAnnotationZoomConfigIndex = 0
    root.liveAnnotationZoomConfigValues = []
    root.pendingLiveAnnotationZoomScale = 1
    root.liveAnnotationZoomError = ""
  }

  function setShortcutStatus(message, isError) {
    root.shortcutStatus = message
    root.shortcutStatusIsError = isError
  }

  function setRequestedShortcutStatus(message, isError) {
    if (root.requestedShortcutAction === "liveAnnotation") {
      root.liveAnnotationShortcutStatus = message
      root.liveAnnotationShortcutStatusIsError = isError
    } else if (root.requestedShortcutAction === "passthrough") {
      root.passthroughShortcutStatus = message
      root.passthroughShortcutStatusIsError = isError
    } else {
      root.setShortcutStatus(message, isError)
    }
  }

  function startShortcutCheck() {
    if (root.shortcutCheckPending || bindCheckProcess.running
        || configBindCheckProcess.running)
      return false
    root.shortcutCheckPending = true
    root.compositorShortcutConflict = false
    root.requestedShortcutAlreadyBound = false
    root.setRequestedShortcutStatus(
      qsTr("Checking Hyprland shortcuts…"), false
    )
    bindCheckProcess.running = true
    return true
  }

  function restoreAuxiliaryShortcuts(force) {
    if (force) {
      const liveShortcut = WallpaperService.canonicalShortcut(
        SettingsData.liveAnnotationShortcut || "SUPER + X"
      )
      const passthroughShortcut = WallpaperService.canonicalShortcut(
        SettingsData.annotationPassthroughShortcut || "ALT + SHIFT + X"
      )
      if (root.activeLiveAnnotationShortcut
          && root.activeLiveAnnotationShortcut !== liveShortcut)
        root.unbindAuxiliaryShortcut(root.activeLiveAnnotationShortcut)
      if (root.boundPassthroughShortcut
          && root.boundPassthroughShortcut !== passthroughShortcut)
        root.unbindAuxiliaryShortcut(root.boundPassthroughShortcut)
      root.activeLiveAnnotationShortcut = ""
      root.activePassthroughShortcut = ""
      root.boundPassthroughShortcut = ""
    }
    root.pendingLiveAnnotationShortcut =
      SettingsData.liveAnnotationShortcut || "SUPER + X"
    root.pendingPassthroughShortcut =
      SettingsData.annotationPassthroughShortcut || "ALT + SHIFT + X"
    root.auxiliaryShortcutQueue = [
      {
        action: "liveAnnotation",
        shortcut: SettingsData.liveAnnotationShortcut || "SUPER + X"
      },
      {
        action: "passthrough",
        shortcut: SettingsData.annotationPassthroughShortcut
          || "ALT + SHIFT + X"
      }
    ]
    auxiliaryShortcutTimer.start()
  }

  function checkNextAuxiliaryShortcut() {
    if (root.auxiliaryShortcutQueue.length === 0)
      return
    if (root.shortcutCheckPending || bindCheckProcess.running
        || configBindCheckProcess.running) {
      auxiliaryShortcutTimer.start()
      return
    }

    const queue = root.auxiliaryShortcutQueue.slice()
    const request = queue.shift()
    root.auxiliaryShortcutQueue = queue
    root.requestedShortcutAction = request.action
    root.requestedShortcut = WallpaperService.canonicalShortcut(
      request.shortcut
    )
    root.shortcutApplyPending = false
    if (!root.requestedShortcut) {
      root.setRequestedShortcutStatus(
        qsTr("The saved shortcut is invalid."),
        true
      )
      auxiliaryShortcutTimer.start()
      return
    }
    const active = request.action === "liveAnnotation"
      ? root.activeLiveAnnotationShortcut
      : root.activePassthroughShortcut
    if (active === root.requestedShortcut) {
      auxiliaryShortcutTimer.start()
      return
    }
    if (WorkspacesService.backend !== "hyprland") {
      root.setRequestedShortcutStatus(
        qsTr("This shortcut requires a Hyprland session."),
        true
      )
      auxiliaryShortcutTimer.start()
      return
    }
    if (!root.startShortcutCheck())
      auxiliaryShortcutTimer.start()
  }

  function restoreConfiguredShortcut(force) {
    root.requestedShortcutAction = "screenshot"
    if (root.shortcutCheckPending || root.shortcutApplyPending)
      return
    if (WorkspacesService.backend !== "hyprland") {
      root.setShortcutStatus(
        qsTr("Screenshot shortcuts require a Hyprland session."),
        true
      )
      return
    }
    const shortcut = WallpaperService.canonicalShortcut(root.shortcut)
    if (!shortcut) {
      root.setShortcutStatus(
        qsTr("The saved screenshot shortcut is invalid. Record and apply a new one."),
        true
      )
      return
    }
    if (!force && root.shortcutBound && root.activeShortcut === shortcut) {
      root.pendingShortcut = shortcut
      root.setShortcutStatus(qsTr("Applied: %1").arg(shortcut), false)
      return
    }
    if (root.activeShortcut
        && (force || root.activeShortcut !== shortcut))
      root.unbindScreenshotShortcut(root.activeShortcut)
    root.bindScreenshotShortcut(shortcut)
    root.activeShortcut = shortcut
    root.shortcutBound = true
    root.pendingShortcut = shortcut
    root.requestedShortcut = ""
    root.shortcutCheckPending = false
    root.shortcutApplyPending = false
    root.setShortcutStatus(qsTr("Applied: %1").arg(shortcut), false)
  }

  function bindScreenshotShortcut(shortcut) {
    const command = "qs -p " + root.shellQuote(Quickshell.shellDir)
      + " ipc call screenshot capture"
    root.dispatchLua("hl.bind("
      + root.luaString(shortcut)
      + ", hl.dsp.exec_cmd(" + root.luaString(command) + ")"
      + ", { description = "
      + root.luaString("MyQuickshell screenshot tool") + " })")
  }

  function bindAuxiliaryShortcut(shortcut, action) {
    const ipcCall = action === "liveAnnotation"
      ? "annotation toggle" : "annotation passthrough"
    const description = action === "liveAnnotation"
      ? "MyQuickshell live annotation" : "MyQuickshell pointer passthrough"
    const command = "qs -p " + root.shellQuote(Quickshell.shellDir)
      + " ipc call " + ipcCall
    root.dispatchLua("hl.bind("
      + root.luaString(shortcut)
      + ", hl.dsp.exec_cmd(" + root.luaString(command) + ")"
      + ", { description = " + root.luaString(description) + " })")
  }

  function unbindScreenshotShortcut(shortcut) {
    if (shortcut)
      root.dispatchLua("hl.unbind(" + root.luaString(shortcut) + ")")
  }

  function unbindAuxiliaryShortcut(shortcut) {
    if (shortcut)
      root.dispatchLua("hl.unbind(" + root.luaString(shortcut) + ")")
  }

  function inspectAuxiliaryBindings(output, shortcut, action) {
    let bindings
    try {
      bindings = JSON.parse(output)
    } catch (error) {
      return { valid: false, conflict: false, alreadyBound: false }
    }
    if (!Array.isArray(bindings))
      return { valid: false, conflict: false, alreadyBound: false }

    const parts = shortcut.split(" + ")
    const key = parts.pop()
    const masks = { SHIFT: 1, CTRL: 4, ALT: 8, SUPER: 64 }
    let mask = 0
    for (const modifier of parts)
      mask |= masks[modifier]

    const ownedDescription = action === "liveAnnotation"
      ? "MyQuickshell live annotation"
      : "MyQuickshell pointer passthrough"
    let alreadyBound = false
    for (const binding of bindings) {
      if (!binding || typeof binding.key !== "string"
          || typeof binding.modmask !== "number"
          || !Number.isInteger(binding.modmask))
        return { valid: false, conflict: false, alreadyBound: false }
      if (binding.key.toUpperCase() !== key || binding.modmask !== mask)
        continue
      if (binding.description === ownedDescription)
        alreadyBound = true
      else
        return { valid: true, conflict: true, alreadyBound: false }
    }
    return { valid: true, conflict: false, alreadyBound: alreadyBound }
  }

  function syncPassthroughShortcutBinding() {
    const shouldBind = root.liveAnnotationActive
      && root.activePassthroughShortcut !== ""
    if (!shouldBind) {
      if (root.boundPassthroughShortcut)
        root.unbindAuxiliaryShortcut(root.boundPassthroughShortcut)
      root.boundPassthroughShortcut = ""
      return
    }

    if (root.boundPassthroughShortcut === root.activePassthroughShortcut)
      return
    if (root.boundPassthroughShortcut)
      root.unbindAuxiliaryShortcut(root.boundPassthroughShortcut)
    root.bindAuxiliaryShortcut(root.activePassthroughShortcut, "passthrough")
    root.boundPassthroughShortcut = root.activePassthroughShortcut
  }

  function activateRequestedShortcut() {
    const requested = root.requestedShortcut
    const action = root.requestedShortcutAction
    if (action !== "screenshot") {
      const previous = action === "liveAnnotation"
        ? root.activeLiveAnnotationShortcut
        : root.activePassthroughShortcut

      const settingKey = action === "liveAnnotation"
        ? "liveAnnotationShortcut" : "annotationPassthroughShortcut"
      const updates = {}
      updates[settingKey] = requested
      if (root.shortcutApplyPending
          && !SettingsData.setMany(updates)) {
        root.shortcutCheckPending = false
        root.shortcutApplyPending = false
        root.setRequestedShortcutStatus(
          qsTr("Could not save the shortcut; the previous bind was restored."),
          true
        )
        auxiliaryShortcutTimer.start()
        return
      }

      if (action === "liveAnnotation") {
        if (!root.requestedShortcutAlreadyBound)
          root.bindAuxiliaryShortcut(requested, action)
        if (previous && previous !== requested)
          root.unbindAuxiliaryShortcut(previous)
        root.activeLiveAnnotationShortcut = requested
        root.liveAnnotationShortcutStatus =
          qsTr("Applied: %1").arg(requested)
        root.liveAnnotationShortcutStatusIsError = false
      } else {
        root.activePassthroughShortcut = requested
        if (root.liveAnnotationActive
            && root.requestedShortcutAlreadyBound)
          root.boundPassthroughShortcut = requested
        else
          root.syncPassthroughShortcutBinding()
        root.passthroughShortcutStatus =
          root.liveAnnotationActive
            ? qsTr("Applied: %1").arg(requested)
            : qsTr("Saved; only bound during live annotation: %1")
              .arg(requested)
        root.passthroughShortcutStatusIsError = false
      }
      root.shortcutCheckPending = false
      root.shortcutApplyPending = false
      auxiliaryShortcutTimer.start()
      return
    }

    const previous = root.activeShortcut
    root.bindScreenshotShortcut(requested)
    if (previous && previous !== requested)
      root.unbindScreenshotShortcut(previous)

    if (root.shortcutApplyPending
        && !SettingsData.setMany({ screenshotShortcut: requested })) {
      root.unbindScreenshotShortcut(requested)
      if (previous)
        root.bindScreenshotShortcut(previous)
      root.activeShortcut = previous
      root.shortcutBound = previous !== ""
      root.shortcutCheckPending = false
      root.shortcutApplyPending = false
      root.setShortcutStatus(
        qsTr("The shortcut could not be saved; the previous bind was restored."),
        true
      )
      auxiliaryShortcutTimer.start()
      return
    }

    root.activeShortcut = requested
    root.shortcutBound = true
    root.pendingShortcut = requested
    root.shortcutCheckPending = false
    root.shortcutApplyPending = false
    root.setShortcutStatus(
      qsTr("Shortcut applied: %1").arg(requested),
      false
    )
    auxiliaryShortcutTimer.start()
  }

  function beginShortcutCapture() {
    if (root.shortcutCheckPending || root.shortcutApplyPending)
      return
    root.shortcutCaptureAction = "screenshot"
    root.shortcutCaptureActive = true
    root.setShortcutStatus(
      qsTr("Press a modifier and a letter, number, or F1–F12. Esc cancels."),
      false
    )
  }

  function cancelShortcutCapture() {
    const action = root.shortcutCaptureAction
    root.shortcutCaptureActive = false
    root.requestedShortcutAction = action
    root.setRequestedShortcutStatus(
      qsTr("Shortcut capture canceled."), false
    )
    root.requestedShortcutAction = "screenshot"
    root.shortcutCaptureAction = "screenshot"
  }

  function captureShortcut(key, modifiers) {
    if (!root.shortcutCaptureActive)
      return false
    if (key === Qt.Key_Escape) {
      root.cancelShortcutCapture()
      return true
    }

    let keyName = ""
    if (key >= Qt.Key_A && key <= Qt.Key_Z)
      keyName = String.fromCharCode(key)
    else if (key >= Qt.Key_0 && key <= Qt.Key_9)
      keyName = String.fromCharCode(key)
    else if (key >= Qt.Key_F1 && key <= Qt.Key_F12)
      keyName = "F" + (key - Qt.Key_F1 + 1)
    if (!keyName)
      return true

    const parts = []
    if ((modifiers & Qt.MetaModifier) !== 0) parts.push("SUPER")
    if ((modifiers & Qt.ControlModifier) !== 0) parts.push("CTRL")
    if ((modifiers & Qt.AltModifier) !== 0) parts.push("ALT")
    if ((modifiers & Qt.ShiftModifier) !== 0) parts.push("SHIFT")
    if (parts.length === 0) {
      root.setShortcutStatus(qsTr("Include at least one modifier key."), true)
      return true
    }

    parts.push(keyName)
    const captured = parts.join(" + ")
    if (root.shortcutCaptureAction === "liveAnnotation")
      root.pendingLiveAnnotationShortcut = captured
    else if (root.shortcutCaptureAction === "passthrough")
      root.pendingPassthroughShortcut = captured
    else
      root.pendingShortcut = captured
    root.shortcutCaptureActive = false
    const previousAction = root.requestedShortcutAction
    root.requestedShortcutAction = root.shortcutCaptureAction
    root.setRequestedShortcutStatus(
      qsTr("Captured %1. Apply it to check for conflicts.")
        .arg(captured),
      false
    )
    root.requestedShortcutAction = previousAction
    return true
  }

  function beginAuxiliaryShortcutCapture(action) {
    if (action !== "liveAnnotation" && action !== "passthrough")
      return
    if (root.shortcutCheckPending || root.shortcutApplyPending)
      return
    root.shortcutCaptureAction = action
    root.shortcutCaptureActive = true
    root.requestedShortcutAction = action
    root.setRequestedShortcutStatus(
      qsTr("Press a modifier and a letter, number, or F1–F12. Esc cancels."),
      false
    )
    root.requestedShortcutAction = "screenshot"
  }

  function applyAuxiliaryShortcut(action) {
    if (action !== "liveAnnotation" && action !== "passthrough")
      return false
    if (root.shortcutCaptureActive || root.shortcutCheckPending
        || root.shortcutApplyPending)
      return false

    root.requestedShortcutAction = action
    const pending = action === "liveAnnotation"
      ? root.pendingLiveAnnotationShortcut
      : root.pendingPassthroughShortcut
    const shortcut = WallpaperService.canonicalShortcut(pending)
    if (!shortcut) {
      root.setRequestedShortcutStatus(
        qsTr("Choose a supported shortcut with at least one modifier."),
        true
      )
      return false
    }
    root.requestedShortcut = shortcut
    root.shortcutApplyPending = true
    if (!root.startShortcutCheck())
      root.shortcutApplyPending = false
    return root.shortcutApplyPending
  }

  function applyShortcut() {
    if (root.shortcutCaptureActive) {
      root.setShortcutStatus(
        qsTr("Finish or cancel shortcut capture first."),
        true
      )
      return false
    }
    if (root.shortcutCheckPending || root.shortcutApplyPending)
      return false

    root.requestedShortcutAction = "screenshot"
    const shortcut = WallpaperService.canonicalShortcut(root.pendingShortcut)
    if (!shortcut) {
      root.setShortcutStatus(
        qsTr("Choose a supported shortcut with at least one modifier."),
        true
      )
      return false
    }
    root.pendingShortcut = shortcut
    if (shortcut === root.shortcut && shortcut === root.activeShortcut) {
      root.setShortcutStatus(qsTr("That shortcut is already configured."), false)
      return true
    }
    if (WorkspacesService.backend !== "hyprland") {
      root.setShortcutStatus(
        qsTr("Screenshot shortcuts require a Hyprland session."),
        true
      )
      return false
    }

    root.requestedShortcut = shortcut
    root.shortcutApplyPending = true
    if (!root.startShortcutCheck())
      root.shortcutApplyPending = false
    return root.shortcutApplyPending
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
        root.shortcutCheckPending = false
        root.shortcutApplyPending = false
        root.setRequestedShortcutStatus(
          detail
            ? qsTr("Not applied: couldn't check Hyprland binds. %1").arg(detail)
            : qsTr("Not applied: couldn't check Hyprland binds."),
          true
        )
        auxiliaryShortcutTimer.start()
        console.warn("ScreenshotService: unable to check Hyprland binds; shortcut was not installed.",
          detail)
        return
      }

      const result = root.inspectAuxiliaryBindings(
        bindCheckOutput.text,
        root.requestedShortcut,
        root.requestedShortcutAction
      )
      if (!result.valid || result.conflict) {
        root.shortcutCheckPending = false
        root.shortcutApplyPending = false
        root.setRequestedShortcutStatus(
          !result.valid
            ? qsTr("Not applied: couldn't verify existing Hyprland binds.")
            : qsTr("Not applied: %1 is already in use.")
              .arg(root.requestedShortcut),
          true
        )
        auxiliaryShortcutTimer.start()
        console.warn("ScreenshotService: shortcut is already in use or could not be verified; shortcut was not installed.",
          root.requestedShortcut)
        return
      }
      root.requestedShortcutAlreadyBound = result.alreadyBound
      root.setRequestedShortcutStatus(
        qsTr("Checking Hyprland Lua config…"), false
      )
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
        root.shortcutCheckPending = false
        root.shortcutApplyPending = false
        root.setRequestedShortcutStatus(
          detail
            ? qsTr("Not applied: couldn't read the Hyprland Lua config. %1").arg(detail)
            : qsTr("Not applied: couldn't read the Hyprland Lua config."),
          true
        )
        auxiliaryShortcutTimer.start()
        console.warn("ScreenshotService: unable to read the Hyprland Lua config; shortcut was not installed.",
          detail)
        return
      }

      const result = ShortcutConfig.inspectBindings(
        configBindCheckOutput.text,
        root.requestedShortcut,
        WallpaperService.canonicalShortcut
      )
      if (!result.valid || result.conflict) {
        root.shortcutCheckPending = false
        root.shortcutApplyPending = false
        root.setRequestedShortcutStatus(
          !result.valid
            ? qsTr("Not applied: couldn't verify shortcut binds in the Lua config.")
            : qsTr("Not applied: %1 is already used in the Lua config.")
              .arg(root.requestedShortcut),
          true
        )
        auxiliaryShortcutTimer.start()
        console.warn("ScreenshotService: shortcut is already in use or could not be verified in Lua config; shortcut was not installed.",
          root.requestedShortcut)
        return
      }
      root.activateRequestedShortcut()
    }
  }

  Process {
    id: mkdirProcess
    command: ["mkdir", "-p", root.screenshotDirectory]

    stderr: StdioCollector {
      id: mkdirError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.message = qsTr("Could not create the screenshot destination folder.")
        root.phase = root.saveReturnPhase
        console.warn("ScreenshotService:", mkdirError.text.trim())
        return
      }
      Qt.callLater(root.saveCapturedImage)
    }
  }

  Process {
    id: copyProcess
    command: []

    stderr: StdioCollector {
      id: copyError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      const copiedOnly = root.clipboardCopyOnly
      root.clipboardCopyOnly = false
      if (exitCode !== 0) {
        root.resultMessage = copiedOnly
          ? qsTr("Could not copy the screenshot to the clipboard.")
          : qsTr("Screenshot saved, but clipboard copy failed.")
        resultMessageTimer.restart()
        console.warn("ScreenshotService: clipboard copy failed; install wl-clipboard to enable image copying.",
          copyError.text.trim())
      } else if (copiedOnly) {
        root.resultMessage = qsTr("Screenshot copied to the clipboard.")
        resultMessageTimer.restart()
      }
      if (root.copyTempPath !== "") {
        copyCleanupProcess.command = ["rm", "-f", root.copyTempPath]
        copyCleanupProcess.running = true
        root.copyTempPath = ""
      } else {
        root.startClipboardCopy()
      }
    }
  }

  Process {
    id: copyCleanupProcess
    command: []

    stderr: StdioCollector {
      id: copyCleanupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not remove temporary clipboard image",
          copyCleanupError.text.trim())
      root.startClipboardCopy()
    }
  }

  Process {
    id: screenshotTextProcess
    command: []

    stdout: StdioCollector {
      id: screenshotTextOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: screenshotTextError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.resultMessage = qsTr("Text recognition failed. Check that Tesseract OCR is installed.")
        console.warn("ScreenshotService: Tesseract OCR failed; install tesseract-ocr to copy screenshot text.",
          screenshotTextError.text.trim())
      } else {
        root.textCopyClipboardText = screenshotTextOutput.text.trim()
        if (root.textCopyClipboardText) {
          screenshotTextClipboardProcess.command = [
            "sh", "-c",
            "printf '%s' \"$1\" | wl-copy --type text/plain;charset=utf-8",
            "myquickshell-screenshot-text-copy",
            root.textCopyClipboardText
          ]
          screenshotTextClipboardProcess.running = true
        } else {
          root.resultMessage = qsTr("No text found in the screenshot.")
        }
      }
      resultMessageTimer.restart()
      root.cleanupScreenshotTextImage()
    }
  }

  Process {
    id: screenshotTextClipboardProcess
    command: []

    stderr: StdioCollector {
      id: screenshotTextClipboardError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.resultMessage = exitCode === 0
        ? qsTr("Screenshot text copied to the clipboard.")
        : qsTr("Could not copy recognized text. Install wl-clipboard.")
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not copy recognized text; install wl-clipboard.",
          screenshotTextClipboardError.text.trim())
      resultMessageTimer.restart()
      root.textCopyClipboardText = ""
    }
  }

  Process {
    id: liveScreenshotSourceCleanupProcess
    command: []

    stderr: StdioCollector {
      id: liveScreenshotSourceCleanupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not remove live screenshot source",
          liveScreenshotSourceCleanupError.text.trim())
      root.startLiveScreenshotSourceCleanup()
    }
  }

  Process {
    id: liveAnnotationZoomConfigProcess
    command: []

    stdout: StdioCollector {
      id: liveAnnotationZoomConfigOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: liveAnnotationZoomConfigErrorOutput
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.completeLiveAnnotationZoomConfigQuery(
        exitCode,
        liveAnnotationZoomConfigOutput.text,
        liveAnnotationZoomConfigErrorOutput.text
      )
    }
  }

  Process {
    id: screenshotTextCleanupProcess
    command: []

    stderr: StdioCollector {
      id: screenshotTextCleanupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not remove temporary OCR image",
          screenshotTextCleanupError.text.trim())
      root.textCopyImagePath = ""
    }
  }

  Process {
    id: pixelPrepareProcess
    command: []

    stderr: StdioCollector {
      id: pixelPrepareError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      const sourcePath = root.pixelSampleSourcePath
      if (exitCode === 0 && sourcePath !== "") {
        root.pixelSampleSourcePath = ""
        root.pixelSampleSourceReady = true
        root.queuePixelSampleCleanup(sourcePath)
        root.pixelColorError = ""
        if (root.pendingPixelCopy)
          root.requestPixelSample(
            root.pendingPixelCopy.x, root.pendingPixelCopy.y
          )
        root.pixelColorSampled()
      } else if (exitCode !== 0 && sourcePath !== "") {
        root.pixelColorError = qsTr("Install ImageMagick to read pixel colors.")
        if (root.pendingPixelCopy)
          root.pendingPixelCopy = null
        console.warn("ScreenshotService: ImageMagick could not prepare pixel sampling; install ImageMagick's magick command.",
          pixelPrepareError.text.trim())
        root.clearPixelSampleSource()
      }
      root.startPixelSampleCleanup()
    }
  }

  Process {
    id: pixelColorProcess
    command: []

    stdout: StdioCollector {
      id: pixelColorOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: pixelColorErrorOutput
      waitForEnd: true
    }

    onExited: function(exitCode) {
      const request = root.activePixelQuery
      root.activePixelQuery = null
      const isCurrent = request
        && request.sequence === root.pixelQuerySequence
        && request.path === root.pixelSampleRawPath
      if (exitCode === 0 && isCurrent) {
        const values = pixelColorOutput.text.trim().split(/\s+/).map(Number)
        if (values.length === 4 && values.every(Number.isFinite)) {
          const red = Math.max(0, Math.min(255, Math.round(values[0])))
          const green = Math.max(0, Math.min(255, Math.round(values[1])))
          const blue = Math.max(0, Math.min(255, Math.round(values[2])))
          const alpha = Math.max(0, Math.min(255, Math.round(values[3])))
          function hexByte(value) {
            return value.toString(16).padStart(2, "0")
          }
          const alphaText = (alpha / 255).toFixed(2)
          root.pixelColorHex = "#" + hexByte(red) + hexByte(green)
            + hexByte(blue)
          root.pixelColorRgba = "rgba(" + red + ", " + green + ", "
            + blue + ", " + alphaText + ")"
          root.sampledPixelColor = Qt.rgba(
            red / 255, green / 255, blue / 255, alpha / 255
          )
          root.sampledPixelX = request.x
          root.sampledPixelY = request.y
          root.pixelColorError = ""
          if (root.pendingPixelCopy
              && root.pendingPixelCopy.x === request.x
              && root.pendingPixelCopy.y === request.y)
            root.copyCurrentPixelColor()
          root.pixelColorSampled()
        } else {
          root.pixelColorError = qsTr("Could not read pixel color.")
          console.warn("ScreenshotService: unexpected ImageMagick pixel output",
            pixelColorOutput.text.trim())
        }
      } else if (exitCode !== 0 && isCurrent) {
        root.pixelColorError = qsTr("Could not read pixel color.")
        if (root.pendingPixelCopy
            && root.pendingPixelCopy.x === request.x
            && root.pendingPixelCopy.y === request.y)
          root.pendingPixelCopy = null
        console.warn("ScreenshotService: could not read pixel data",
          pixelColorErrorOutput.text.trim())
      }
      root.startPixelSample()
      root.startPixelSampleCleanup()
    }
  }

  Process {
    id: pixelColorClipboardProcess
    command: []

    stderr: StdioCollector {
      id: pixelColorClipboardError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.resultMessage = qsTr("Pixel color copied to the clipboard.")
      } else {
        root.pixelColorError = qsTr("Could not copy pixel color to the clipboard.")
        root.resultMessage = qsTr("Could not copy pixel color. Install wl-clipboard.")
        console.warn("ScreenshotService: pixel color clipboard copy failed; install wl-clipboard.",
          pixelColorClipboardError.text.trim())
      }
      resultMessageTimer.restart()
    }
  }

  Process {
    id: pixelSampleCleanupProcess
    command: []

    stderr: StdioCollector {
      id: pixelSampleCleanupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not remove temporary pixel sample image",
          pixelSampleCleanupError.text.trim())
      root.startPixelSampleCleanup()
    }
  }

  Process {
    id: webpProcess
    command: []

    stderr: StdioCollector {
      id: webpError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.webpEncodeSucceeded = exitCode === 0
      webpCleanupProcess.command = ["rm", "-f", root.webpSourcePath]
      webpCleanupProcess.running = true
    }
  }

  Process {
    id: webpCleanupProcess
    command: []

    stderr: StdioCollector {
      id: webpCleanupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (!root.webpEncodeSucceeded) {
        root.message = qsTr("WebP encoding failed. Check that cwebp is installed.")
        root.phase = root.saveReturnPhase
        console.warn("ScreenshotService: cwebp failed to encode",
          root.outputPath, webpError.text.trim())
        if (exitCode !== 0)
          console.warn("ScreenshotService: could not remove temporary WebP files",
            webpCleanupError.text.trim())
        return
      }
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not remove temporary WebP source",
          webpCleanupError.text.trim())
      root.finishCapturedFile(root.outputPath)
    }
  }

  Process {
    id: avifProcess
    command: []

    stderr: StdioCollector {
      id: avifError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.avifEncodeSucceeded = exitCode === 0
      avifCleanupProcess.command = ["rm", "-f", root.avifSourcePath]
      avifCleanupProcess.running = true
    }
  }

  Process {
    id: avifCleanupProcess
    command: []

    stderr: StdioCollector {
      id: avifCleanupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (!root.avifEncodeSucceeded) {
        root.message = qsTr("AVIF encoding failed. Check that avifenc is installed.")
        root.phase = root.saveReturnPhase
        console.warn("ScreenshotService: avifenc failed to encode",
          root.outputPath, avifError.text.trim())
        if (exitCode !== 0)
          console.warn("ScreenshotService: could not remove temporary AVIF files",
            avifCleanupError.text.trim())
        return
      }
      if (exitCode !== 0)
        console.warn("ScreenshotService: could not remove temporary AVIF source",
          avifCleanupError.text.trim())
      root.finishCapturedFile(root.outputPath)
    }
  }

  Timer {
    id: resultMessageTimer
    interval: 6000
    repeat: false
    onTriggered: root.resultMessage = ""
  }

  Timer {
    id: captureDelayTimer
    interval: 0
    repeat: false
    onTriggered: root.prepareCapture()
  }

  Timer {
    id: liveScreenshotSourceZoomRestoreDelay
    interval: 1000
    repeat: false
    onTriggered: {
      root.liveScreenshotSourceRestoreAnimationPending = false
      root.finishScreenshotPreparationIfReady()
    }
  }

  Timer {
    id: screenshotTextCaptureDelay
    interval: 50
    repeat: false
    onTriggered: root.captureScreenshotTextImage(root.textCopySequence)
  }

  Timer {
    id: auxiliaryShortcutTimer
    interval: 100
    repeat: false
    onTriggered: root.checkNextAuxiliaryShortcut()
  }

  Timer {
    id: clickHighlightTimer
    interval: 600
    repeat: false
    onTriggered: root.clickHighlightVisible = false
  }

  Timer {
    id: preparationTimeout
    interval: 5000
    repeat: false
    running: root.phase === "preparing"
    onTriggered: {
      if (root.phase === "preparing") {
        root.phase = "error"
        root.message = qsTr("Screen capture is unavailable. Check Quickshell's Wayland screencopy support.")
      }
    }
  }

  Component.onCompleted: {
    root.lastSelection = SettingsData.screenshotLastRegion
    if (SettingsData._hasLoaded) {
      Qt.callLater(root.restoreConfiguredShortcut)
      Qt.callLater(root.restoreAuxiliaryShortcuts)
    }
  }

  Connections {
    target: SettingsData
    function onSettingsApplied() {
      root.pendingShortcut = SettingsData.screenshotShortcut
        || root.defaultShortcut
      root.restoreConfiguredShortcut()
      root.restoreAuxiliaryShortcuts()
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded")
        Qt.callLater(function() {
          root.restoreConfiguredShortcut(true)
          root.restoreAuxiliaryShortcuts(true)
        })
    }
  }

  Component.onDestruction: {
    if (root.activeShortcut)
      root.unbindScreenshotShortcut(root.activeShortcut)
    if (root.activeLiveAnnotationShortcut)
      root.unbindAuxiliaryShortcut(root.activeLiveAnnotationShortcut)
    if (root.boundPassthroughShortcut)
      root.unbindAuxiliaryShortcut(root.boundPassthroughShortcut)
  }
}
