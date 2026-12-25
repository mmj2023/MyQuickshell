import QtQuick
import QtQuick.Dialogs
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

PanelWindow {
  id: root

  required property var targetScreen
  readonly property bool liveThisScreen:
    ScreenshotService.liveAnnotationActive
    && String(root.targetScreen.name) === ScreenshotService.liveScreenName
  readonly property bool liveSourceFrameScreen:
    ScreenshotService.captureLiveSourcePath !== ""
    && ScreenshotService.captureLiveSourceScreenName
      === String(root.targetScreen.name)
    && ScreenshotService.phase !== "idle"
    && ScreenshotService.phase !== "delaying"
  readonly property var captureSourceItem:
    root.liveSourceFrameScreen ? liveSourceFrame : frozenFrame
  readonly property var captureSourceSize:
    root.captureSourceItem.sourceSize
  readonly property bool captureSourceReady:
    root.liveSourceFrameScreen
      ? liveSourceFrame.status === Image.Ready : frozenFrame.hasContent
  readonly property bool selectingThisScreen:
    ScreenshotService.selectedScreen === root.targetScreen
  readonly property bool savingThisScreen:
    ScreenshotService.phase === "saving" && root.selectingThisScreen
  readonly property string screenshotFormat:
    ["png", "webp", "avif"].indexOf(SettingsData.screenshotFormat) >= 0
      ? SettingsData.screenshotFormat : "png"
  readonly property bool dimCaptureBackground:
    ((ScreenshotService.phase === "select"
      || ScreenshotService.phase === "annotate")
      && ScreenshotService.hasSelection)
    || (!ScreenshotService.liveAnnotationActive
      && ScreenshotService.phase === "error")
  readonly property bool showToolbar: ScreenshotService.selectedScreen
    ? root.selectingThisScreen
    : root.targetScreen === Quickshell.screens[0]
  readonly property real regionX: root.selectingThisScreen
    ? ScreenshotService.selectionX : 0
  readonly property real regionY: root.selectingThisScreen
    ? ScreenshotService.selectionY : 0
  readonly property real regionWidth: root.selectingThisScreen
    ? ScreenshotService.selectionWidth : 0
  readonly property real regionHeight: root.selectingThisScreen
    ? ScreenshotService.selectionHeight : 0
  readonly property bool fullFrameSelected:
    root.selectingThisScreen
    && ScreenshotService.hasSelection
    && root.regionX <= 0
    && root.regionY <= 0
    && root.regionWidth >= root.targetScreen.width
    && root.regionHeight >= root.targetScreen.height
  property real pointerX: 0
  property real pointerY: 0
  property bool pointerInside: false
  property real canvasZoom: 1
  property real canvasPanX: 0
  property real canvasPanY: 0
  property real savedLiveCanvasZoom: 1
  property real savedLiveCanvasPanX: 0
  property real savedLiveCanvasPanY: 0
  property bool hasSavedLiveCanvasZoom: false
  property bool zoomSnapshotPending: false
  property bool zoomSnapshotActive: false
  property int zoomSnapshotCaptureStage: 0
  property bool zoomSnapshotFrameSwapFallback: false
  property real zoomSnapshotRequestedScale: 1
  property real zoomSnapshotRequestedPanX: 0
  property real zoomSnapshotRequestedPanY: 0
  property real panStartX: 0
  property real panStartY: 0
  property real panStartOffsetX: 0
  property real panStartOffsetY: 0
  property bool magnifierTextureCaptured: false
  property bool pixelSampleCapturePending: false
  property bool toolbarShown: true
  property bool annotationListOpen: false
  property bool toolbarMessageTooltipOpen: false
  property var suspendedScreenshotUiStates: []
  property bool colorPickerOpen: false
  property var nativeWindow: null
  property bool liveSourceCaptureScheduled: false
  property bool liveSourceCaptureWasFrozen: false
  property bool liveSourceCaptureIncludesUi: false
  property int liveSourceCaptureStage: 0
  property real pickerHue: 0
  property real pickerSaturation: 1
  property real pickerValue: 1
  property real pickerAlpha: 1
  property color pickerColor: Theme.primary
  property string pickerHexText: ""
  property var suspendedLiveOverlayUiState: null
  property var nativeInput: null
  readonly property var activeShapeAnnotation: {
    const index = ScreenshotService.activeAnnotationIndex
    if (ScreenshotService.annotationTool !== "select"
        || index < 0 || index >= ScreenshotService.annotations.length)
      return null
    const annotation = ScreenshotService.annotations[index]
    return annotation.tool === "shape" ? annotation : null
  }
  readonly property bool showShapeOptions:
    ScreenshotService.phase === "annotate"
    && (ScreenshotService.annotationTool === "shape"
      || !!root.activeShapeAnnotation)
  readonly property bool showPixelateOptions:
    ScreenshotService.phase === "annotate"
    && ScreenshotService.annotationTool === "pixelate"
  readonly property bool showEraserOptions:
    ScreenshotService.phase === "annotate"
    && ScreenshotService.annotationTool === "eraser"
  readonly property string shapeKindValue:
    root.activeShapeAnnotation
      ? root.activeShapeAnnotation.shapeKind || "rectangle"
      : ScreenshotService.shapeKind
  readonly property string shapeStyleValue:
    root.activeShapeAnnotation
      ? root.activeShapeAnnotation.shapeStyle || "outline"
      : ScreenshotService.shapeStyle
  readonly property int polygonSidesValue:
    root.activeShapeAnnotation
      ? Number(root.activeShapeAnnotation.polygonSides) || 5
      : ScreenshotService.polygonSides
  readonly property real zoomedPointerX:
    root.canvasPanX + root.pointerX * root.canvasZoom
  readonly property real zoomedPointerY:
    root.canvasPanY + root.pointerY * root.canvasZoom
  readonly property bool nativeLiveZoomMode:
    root.liveThisScreen
    && ScreenshotService.liveAnnotationActive
    && !ScreenshotService.freezeFrame
  readonly property real zoomControlScale:
    root.nativeLiveZoomMode
      ? ScreenshotService.liveAnnotationZoomScale : root.canvasZoom
  readonly property bool counterTransformHud:
    root.nativeLiveZoomMode
    && root.pointerInside
    && !ScreenshotService.passthroughEnabled
    && ScreenshotService.liveAnnotationZoomFactor > 1
  readonly property real hudZoomFactor:
    root.counterTransformHud
      ? ScreenshotService.liveAnnotationZoomFactor : 1

  function syncCanvasZoom() {
    ScreenshotService.setZoomViewport(
      root.targetScreen.name, root.width, root.height, root.canvasZoom,
      root.canvasPanX, root.canvasPanY
    )
  }

  function clampCanvasPan() {
    root.canvasPanX = Math.min(0, Math.max(
      root.width * (1 - root.canvasZoom), root.canvasPanX
    ))
    root.canvasPanY = Math.min(0, Math.max(
      root.height * (1 - root.canvasZoom), root.canvasPanY
    ))
  }

  function setCanvasZoom(value) {
    const nextZoom = Math.max(1, Math.min(8, Number(value) || 1))
    if (root.nativeLiveZoomMode) {
      if (!root.pointerInside) {
        ScreenshotService.message = qsTr(
          "Move the pointer onto this display to use live zoom."
        )
        return
      }
      ScreenshotService.setLiveAnnotationZoomScale(nextZoom)
      return
    }
    const currentZoom = root.zoomSnapshotPending
      ? root.zoomSnapshotRequestedScale : root.canvasZoom
    const currentPanX = root.zoomSnapshotPending
      ? root.zoomSnapshotRequestedPanX : root.canvasPanX
    const currentPanY = root.zoomSnapshotPending
      ? root.zoomSnapshotRequestedPanY : root.canvasPanY
    const ratio = nextZoom / currentZoom
    const nextPanX = root.width / 2
      - (root.width / 2 - currentPanX) * ratio
    const nextPanY = root.height / 2
      - (root.height / 2 - currentPanY) * ratio
    if (root.zoomSnapshotPending) {
      if (nextZoom <= 1) {
        root.resetCanvasZoom()
        return
      }
      root.zoomSnapshotRequestedScale = nextZoom
      root.zoomSnapshotRequestedPanX = nextPanX
      root.zoomSnapshotRequestedPanY = nextPanY
      return
    }
    if (root.liveThisScreen && !ScreenshotService.freezeFrame
        && !root.zoomSnapshotActive && nextZoom > 1) {
      if ((!root.nativeInput && !root.loadNativeInputController())
          || !root.nativeInput.supportsWaylandFrameCallbacks()) {
        ScreenshotService.message = qsTr(
          "Live zoom requires the native Wayland frame helper."
        )
        console.warn(
          "ScreenshotOverlay: live zoom needs the native Wayland frame helper"
        )
        return
      }
      root.zoomSnapshotRequestedScale = nextZoom
      root.zoomSnapshotRequestedPanX = nextPanX
      root.zoomSnapshotRequestedPanY = nextPanY
      root.zoomSnapshotPending = true
      root.zoomSnapshotCaptureStage = 1
      zoomSnapshotTimeout.restart()
      Qt.callLater(root.beginZoomSnapshotCapture)
      return
    }
    if (nextZoom <= 1)
      root.zoomSnapshotActive = false
    root.canvasPanX = nextPanX
    root.canvasPanY = nextPanY
    root.canvasZoom = nextZoom
    root.clampCanvasPan()
    root.syncCanvasZoom()
  }

  function beginZoomSnapshotCapture() {
    if (!root.zoomSnapshotPending || root.zoomSnapshotCaptureStage !== 1)
      return
    const renderWindow = root.nativeWindow
    if (!renderWindow) {
      root.cancelZoomSnapshotCapture()
      ScreenshotService.message = qsTr(
        "Could not synchronize the clean zoom capture."
      )
      console.warn(
        "ScreenshotOverlay: PanelWindow has no backing window"
      )
      return
    }
    if (!root.nativeInput.requestWaylandFrameCallback(renderWindow)) {
      if (typeof root.nativeInput.cancelWaylandFrameCallback === "function")
        root.nativeInput.cancelWaylandFrameCallback()
      console.warn(
        "ScreenshotOverlay: native frame callback unavailable; "
          + "using the rendered-frame barrier"
      )
      root.zoomSnapshotFrameSwapFallback = true
    } else {
      root.zoomSnapshotFrameSwapFallback = false
    }
    root.zoomSnapshotCaptureStage = 2
    renderWindow.update()
  }

  function captureZoomSnapshotFrame() {
    if (!root.zoomSnapshotPending || root.zoomSnapshotCaptureStage !== 3)
      return
    root.zoomSnapshotCaptureStage = 4
    Qt.callLater(function() {
      if (root.zoomSnapshotPending && root.zoomSnapshotCaptureStage === 4)
        frozenFrame.captureFrame()
    })
  }

  function finishZoomSnapshotCapture() {
    if (!root.zoomSnapshotPending || root.zoomSnapshotCaptureStage !== 4)
      return
    zoomSnapshotTimeout.stop()
    root.zoomSnapshotPending = false
    root.zoomSnapshotCaptureStage = 0
    root.zoomSnapshotFrameSwapFallback = false
    root.zoomSnapshotActive = true
    root.canvasZoom = root.zoomSnapshotRequestedScale
    root.canvasPanX = root.zoomSnapshotRequestedPanX
    root.canvasPanY = root.zoomSnapshotRequestedPanY
    root.clampCanvasPan()
    root.syncCanvasZoom()
  }

  function cancelZoomSnapshotCapture() {
    zoomSnapshotTimeout.stop()
    if (root.nativeInput
        && typeof root.nativeInput.cancelWaylandFrameCallback === "function")
      root.nativeInput.cancelWaylandFrameCallback()
    root.zoomSnapshotPending = false
    root.zoomSnapshotCaptureStage = 0
    root.zoomSnapshotFrameSwapFallback = false
  }

  function zoomCanvasBy(factor) {
    if (root.nativeLiveZoomMode) {
      root.setCanvasZoom(ScreenshotService.liveAnnotationZoomScale * factor)
      return
    }
    const currentZoom = root.zoomSnapshotPending
      ? root.zoomSnapshotRequestedScale : root.canvasZoom
    root.setCanvasZoom(currentZoom * factor)
  }

  function resetCanvasZoom() {
    root.cancelZoomSnapshotCapture()
    if (root.nativeLiveZoomMode)
      ScreenshotService.endLiveAnnotationZoom()
    root.zoomSnapshotActive = false
    root.canvasZoom = 1
    root.canvasPanX = 0
    root.canvasPanY = 0
    root.syncCanvasZoom()
  }

  function cycleZoomExportMode() {
    const modes = ["off", "native-crop", "scaled-frame"]
    const currentIndex = modes.indexOf(ScreenshotService.zoomExportMode)
    ScreenshotService.zoomExportMode =
      modes[(currentIndex + 1 + modes.length) % modes.length]
    ScreenshotService.zoomExportApplied = false
  }

  function ensureCaptureFrame() {
    if (ScreenshotService.phase !== "select" || ScreenshotService.hasSelection)
      return true
    return ScreenshotService.selectFullScreen(
      root.targetScreen, captureViewport, root.captureSourceSize
    )
  }

  function editCaptureFrame() {
    if (ScreenshotService.phase === "select" && !ScreenshotService.hasSelection
        && !root.ensureCaptureFrame())
      return
    ScreenshotService.editSelection()
  }

  function copyCaptureFrame() {
    if (root.ensureCaptureFrame())
      ScreenshotService.copyScreenshot()
  }

  function copyCaptureText() {
    if (root.ensureCaptureFrame())
      ScreenshotService.copyScreenshotText()
  }

  function ocrCharacterWeight(character) {
    const codepoint = character.codePointAt(0)
    return codepoint >= 0x2e80
      || (codepoint >= 0x1100 && codepoint <= 0x11ff) ? 1 : 0.5
  }

  function isOcrCombiningMark(codepoint) {
    return (codepoint >= 0x0300 && codepoint <= 0x036f)
      || (codepoint >= 0x1ab0 && codepoint <= 0x1aff)
      || (codepoint >= 0x1dc0 && codepoint <= 0x1dff)
      || (codepoint >= 0x20d0 && codepoint <= 0x20ff)
      || (codepoint >= 0xfe20 && codepoint <= 0xfe2f)
  }

  function screenshotOcrTextLayout() {
    const words = ScreenshotService.screenshotOcrWords
    const layout = []
    let textOffset = 0
    for (let index = 0; index < words.length; index++) {
      const word = words[index]
      const line = word.line !== undefined ? String(word.line) : String(index)
      if (index > 0)
        textOffset++
      const text = String(word.text)
      const characters = Array.from(text)
      const weights = characters.map(function(character) {
        return root.isOcrCombiningMark(character.codePointAt(0))
          ? 0 : root.ocrCharacterWeight(character)
      })
      const totalWeight = Math.max(
        0.001, weights.reduce(function(total, weight) {
          return total + weight
        }, 0)
      )
      const left = word.left
      const top = word.top
      const width = word.width
      const glyphs = []
      let characterOffset = textOffset
      let cursor = left
      for (let characterIndex = 0;
          characterIndex < characters.length; characterIndex++) {
        const character = characters[characterIndex]
        const codepoint = character.codePointAt(0)
        const characterEnd = characterOffset + character.length
        if (root.isOcrCombiningMark(codepoint) && glyphs.length > 0) {
          glyphs[glyphs.length - 1].endOffset = characterEnd
          characterOffset = characterEnd
          continue
        }
        const next = cursor + width * weights[characterIndex] / totalWeight
        glyphs.push({
          startOffset: characterOffset,
          endOffset: characterEnd,
          left: cursor,
          right: next
        })
        cursor = next
        characterOffset = characterEnd
      }
      layout.push({
        line: line,
        startOffset: textOffset,
        endOffset: characterOffset,
        left: left,
        top: top,
        right: left + width,
        bottom: top + word.height,
        glyphs: glyphs
      })
      textOffset = characterOffset
    }
    return layout
  }

  function ocrTextPositionAt(x, y, nearest) {
    const words = root.screenshotOcrTextLayout()
    let closest = null
    let closestDistance = Infinity
    for (const word of words) {
      if (x >= word.left && x <= word.right
          && y >= word.top && y <= word.bottom) {
        closest = word
        break
      }
      const dx = x < word.left ? word.left - x
        : x > word.right ? x - word.right : 0
      const dy = y < word.top ? word.top - y
        : y > word.bottom ? y - word.bottom : 0
      const distance = dx * dx + dy * dy
      if (distance < closestDistance) {
        closest = word
        closestDistance = distance
      }
    }
    if (!closest || (!nearest
        && !(x >= closest.left && x <= closest.right
          && y >= closest.top && y <= closest.bottom)))
      return -1
    for (const glyph of closest.glyphs) {
      if (x < (glyph.left + glyph.right) / 2)
        return glyph.startOffset
    }
    return closest.endOffset
  }

  function beginOcrTextSelection(x, y) {
    const offset = root.ocrTextPositionAt(x, y, false)
    ScreenshotService.screenshotOcrSelectionStart = offset
    ScreenshotService.screenshotOcrSelectionEnd = offset
  }

  function extendOcrTextSelection(x, y) {
    const offset = root.ocrTextPositionAt(x, y, true)
    if (offset >= 0)
      ScreenshotService.screenshotOcrSelectionEnd = offset
  }

  function selectedOcrTextRuns() {
    const first = Math.min(
      ScreenshotService.screenshotOcrSelectionStart,
      ScreenshotService.screenshotOcrSelectionEnd
    )
    const last = Math.max(
      ScreenshotService.screenshotOcrSelectionStart,
      ScreenshotService.screenshotOcrSelectionEnd
    )
    if (first < 0 || last < 0)
      return []

    const runs = []
    let run = null
    for (const word of root.screenshotOcrTextLayout()) {
      for (const glyph of word.glyphs) {
        if (glyph.endOffset <= first || glyph.startOffset >= last)
          continue
        if (!run || run.line !== word.line) {
          run = {
            line: word.line,
            left: glyph.left,
            top: word.top,
            right: glyph.right,
            bottom: word.bottom
          }
          runs.push(run)
        } else {
          run.left = Math.min(run.left, glyph.left)
          run.top = Math.min(run.top, word.top)
          run.right = Math.max(run.right, glyph.right)
          run.bottom = Math.max(run.bottom, word.bottom)
        }
      }
    }
    return runs
  }

  function saveCaptureFrame(copyToClipboard) {
    if (root.ensureCaptureFrame())
      ScreenshotService.confirm(copyToClipboard)
  }

  function saveCaptureFrameAs(path) {
    if (root.ensureCaptureFrame())
      ScreenshotService.confirmSaveAs(path)
  }

  function captureNestedScreenshotFrame(path) {
    if (!ScreenshotService.isNestedScreenshotFramePending(path))
      return
    if (root.zoomSnapshotPending) {
      ScreenshotService.completeNestedScreenshotFrame(
        path, String(root.targetScreen.name), false,
        qsTr("Finish zooming before taking a debug screenshot.")
      )
      return
    }

    const sourceSize = root.captureSourceSize
    const targetSize = Qt.size(
      Math.max(1, Math.round(
        Number(sourceSize.width) > 0 ? sourceSize.width : root.width
      )),
      Math.max(1, Math.round(
        Number(sourceSize.height) > 0 ? sourceSize.height : root.height
      ))
    )
    if (!overlay.grabToImage(function(result) {
      if (!ScreenshotService.isNestedScreenshotFramePending(path))
        return
      const saved = result.saveToFile(path)
      ScreenshotService.completeNestedScreenshotFrame(
        path, String(root.targetScreen.name), saved
      )
    }, targetSize)) {
      ScreenshotService.completeNestedScreenshotFrame(
        path, String(root.targetScreen.name), false,
        qsTr("Could not capture the visible screenshot editor.")
      )
    }
  }

  function captureLiveScreenshotSource() {
    if (!root.liveThisScreen || ScreenshotService.phase !== "annotate"
        || root.liveSourceCaptureScheduled)
      return
    root.suspendedLiveOverlayUiState = {
      toolbarShown: root.toolbarShown,
      annotationListOpen: root.annotationListOpen,
      toolbarMessageTooltipOpen: root.toolbarMessageTooltipOpen,
      colorPickerOpen: root.colorPickerOpen,
      pickerHue: root.pickerHue,
      pickerSaturation: root.pickerSaturation,
      pickerValue: root.pickerValue,
      pickerAlpha: root.pickerAlpha,
      pickerColor: root.pickerColor,
      pickerHexText: root.pickerHexText,
      colorHexInputText: colorHexInput.text,
      colorHexInputFocused: colorHexInput.activeFocus,
      pointerX: root.pointerX,
      pointerY: root.pointerY,
      pointerInside: root.pointerInside
    }
    root.liveSourceCaptureScheduled = true
    liveSourceCaptureDelay.interval = 100
    root.liveSourceCaptureWasFrozen = ScreenshotService.freezeFrame
    root.liveSourceCaptureIncludesUi =
      ScreenshotService.includeLiveAnnotationUiInScreenshot
    if (root.liveSourceCaptureIncludesUi) {
      if (!root.liveSourceCaptureWasFrozen)
        ScreenshotService.freezeFrame = true
      root.liveSourceCaptureStage = 1
    } else {
      if (!ScreenshotService.beginCleanLiveScreenshotSourceCapture(
          root.liveSourceCaptureWasFrozen)) {
        root.liveSourceCaptureScheduled = false
        root.liveSourceCaptureStage = 0
        root.suspendedLiveOverlayUiState = null
        ScreenshotService.failLiveScreenshotSource("", qsTr(
          "Could not capture a clean screenshot source."
        ))
        return
      }
      root.liveSourceCaptureStage = 1
    }
    liveSourceCaptureDelay.start()
  }

  function restoreSuspendedLiveOverlayUiState() {
    const state = root.suspendedLiveOverlayUiState
    if (!state)
      return
    root.suspendedLiveOverlayUiState = null
    root.toolbarShown = state.toolbarShown
    root.annotationListOpen = state.annotationListOpen
    root.toolbarMessageTooltipOpen = state.toolbarMessageTooltipOpen
    root.colorPickerOpen = state.colorPickerOpen
    root.pickerHue = state.pickerHue
    root.pickerSaturation = state.pickerSaturation
    root.pickerValue = state.pickerValue
    root.pickerAlpha = state.pickerAlpha
    root.pickerColor = state.pickerColor
    root.pickerHexText = state.pickerHexText
    colorHexInput.text = state.colorHexInputText
    root.pointerX = state.pointerX
    root.pointerY = state.pointerY
    root.pointerInside = state.pointerInside
    if (state.colorHexInputFocused)
      Qt.callLater(function() {
        if (root.liveThisScreen && root.colorPickerOpen)
          colorHexInput.forceActiveFocus()
      })
  }

  function updatePointerFromHover() {
    if (!overlayHoverHandler.hovered)
      return
    const pointer = overlayHoverHandler.point.position
    root.pointerInside = true
    if (ScreenshotService.liveAnnotationActive) {
      root.pointerX = pointer.x
      root.pointerY = pointer.y
      return
    }
    const canvasPoint = zoomCanvas.mapFromItem(overlay, pointer.x, pointer.y)
    root.pointerX = canvasPoint.x
    root.pointerY = canvasPoint.y
  }

  function qtShortcutSequence(value) {
    const parts = String(value).split("+").map(function(part) {
      return part.trim()
    }).filter(function(part) {
      return part !== ""
    })
    return parts.map(function(part) {
      switch (part.toUpperCase()) {
      case "SUPER": return "Meta"
      case "CTRL":
      case "CONTROL": return "Ctrl"
      case "ALT": return "Alt"
      case "SHIFT": return "Shift"
      default:
        return part.length === 1 ? part.toUpperCase() : part
      }
    }).join("+")
  }

  function isLiveScreenshotShortcut(event) {
    if (event.isAutoRepeat || !root.liveThisScreen
        || (ScreenshotService.phase !== "annotate"
          && ScreenshotService.phase !== "preparing")
        || ScreenshotService.passthroughEnabled)
      return false
    const parts = WallpaperService.canonicalShortcut(
      ScreenshotService.shortcut
    ).split(" + ")
    if (parts.length < 2)
      return false
    const keyName = parts.pop()
    const key = keyName.length === 1
      ? keyName.charCodeAt(0)
      : Qt.Key_F1 + Number(keyName.slice(1)) - 1
    let expectedModifiers = 0
    if (parts.indexOf("SUPER") >= 0)
      expectedModifiers |= Qt.MetaModifier
    if (parts.indexOf("SHIFT") >= 0)
      expectedModifiers |= Qt.ShiftModifier
    if (parts.indexOf("CTRL") >= 0)
      expectedModifiers |= Qt.ControlModifier
    if (parts.indexOf("ALT") >= 0)
      expectedModifiers |= Qt.AltModifier
    const shortcutModifiers = Qt.MetaModifier | Qt.ShiftModifier
      | Qt.ControlModifier | Qt.AltModifier
    return event.key === key
      && (event.modifiers & shortcutModifiers) === expectedModifiers
  }

  function syncInputPassthrough() {
    if (!root.nativeWindow)
      return
    const enabled = root.liveThisScreen
      && ScreenshotService.passthroughEnabled
    if (!root.nativeInput && !root.loadNativeInputController())
      return
    if (!root.nativeInput.setTransparentForInput(root.nativeWindow, enabled))
      console.warn("ScreenshotOverlay: failed to update live annotation input passthrough")
  }

  function loadNativeInputController() {
    if (root.nativeInput)
      return true
    try {
      root.nativeInput = Qt.createQmlObject(
        "import \"../../NativeInput\"\nNativeInputController {}",
        root, "NativeInputController"
      )
    } catch (error) {
      ScreenshotService.passthroughAvailable = false
      console.warn("ScreenshotOverlay: optional input helper is unavailable", error)
      return false
    }
    ScreenshotService.passthroughAvailable = !!root.nativeInput
    return !!root.nativeInput
  }

  readonly property var editingTextAnnotation:
    ScreenshotService.currentAnnotation
  readonly property real editingTextScaleX:
    editingTextAnnotation
      ? (Number(editingTextAnnotation.zoom) || 1)
        * (Number(editingTextAnnotation.stretchX) || 1) : 1
  readonly property real editingTextScaleY:
    editingTextAnnotation
      ? (Number(editingTextAnnotation.zoom) || 1)
        * (Number(editingTextAnnotation.stretchY) || 1) : 1
  readonly property real editingTextX: {
    const annotation = root.editingTextAnnotation
    if (!annotation || !annotation.points || annotation.points.length === 0)
      return 0
    const bounds = ScreenshotService.annotationBounds(annotation, false, true)
    if (!bounds)
      return annotation.points[0].x
    const center = (bounds.left + bounds.right) / 2
    return center + (annotation.points[0].x - center) * root.editingTextScaleX
  }
  readonly property real editingTextY: {
    const annotation = root.editingTextAnnotation
    if (!annotation || !annotation.points || annotation.points.length === 0)
      return 0
    const bounds = ScreenshotService.annotationBounds(annotation, false, true)
    if (!bounds)
      return annotation.points[0].y
    const center = (bounds.top + bounds.bottom) / 2
    return center + (annotation.points[0].y - center) * root.editingTextScaleY
  }

  function hexByte(value) {
    const hex = Math.round(Math.max(0, Math.min(1, value)) * 255)
      .toString(16).toUpperCase()
    return hex.length < 2 ? "0" + hex : hex
  }

  function hexForColor(color) {
    return "#" + hexByte(color.r) + hexByte(color.g) + hexByte(color.b)
      + hexByte(color.a)
  }

  function colorForHsv(hue, saturation, value, alpha) {
    const sector = (((hue % 1) + 1) % 1) * 6
    const index = Math.floor(sector)
    const fraction = sector - index
    const p = value * (1 - saturation)
    const q = value * (1 - fraction * saturation)
    const t = value * (1 - (1 - fraction) * saturation)
    let red = value
    let green = t
    let blue = p
    switch (index % 6) {
    case 1:
      red = q
      green = value
      break
    case 2:
      red = p
      green = value
      blue = t
      break
    case 3:
      red = p
      green = q
      blue = value
      break
    case 4:
      red = t
      green = p
      blue = value
      break
    case 5:
      red = value
      green = p
      blue = q
      break
    }
    return Qt.rgba(red, green, blue, alpha)
  }

  function setPickerColor(color) {
    const red = color.r
    const green = color.g
    const blue = color.b
    const maximum = Math.max(red, green, blue)
    const minimum = Math.min(red, green, blue)
    const delta = maximum - minimum
    let hue = root.pickerHue
    if (delta > 0) {
      if (maximum === red)
        hue = ((green - blue) / delta) % 6
      else if (maximum === green)
        hue = (blue - red) / delta + 2
      else
        hue = (red - green) / delta + 4
      hue /= 6
      if (hue < 0)
        hue += 1
    }
    root.pickerHue = hue
    root.pickerSaturation = maximum === 0 ? 0 : delta / maximum
    root.pickerValue = maximum
    root.pickerAlpha = color.a
    root.pickerColor = color
    root.pickerHexText = root.hexForColor(color)
    if (colorHexInput)
      colorHexInput.text = root.pickerHexText
    pickerSquareCanvas.requestPaint()
    pickerAlphaCanvas.requestPaint()
  }

  function updatePickerColor() {
    root.pickerColor = root.colorForHsv(
      root.pickerHue, root.pickerSaturation, root.pickerValue,
      root.pickerAlpha
    )
    root.pickerHexText = root.hexForColor(root.pickerColor)
    if (colorHexInput)
      colorHexInput.text = root.pickerHexText
    pickerSquareCanvas.requestPaint()
    pickerAlphaCanvas.requestPaint()
  }

  function setPickerHue(hue) {
    root.pickerHue = Math.max(0, Math.min(1, hue))
    root.updatePickerColor()
  }

  function setPickerSaturationValue(x, y, width, height) {
    root.pickerSaturation = Math.max(0, Math.min(1, x / width))
    root.pickerValue = 1 - Math.max(0, Math.min(1, y / height))
    root.updatePickerColor()
  }

  function updatePickerFromHex() {
    const value = root.pickerHexText.trim().replace(/^#/, "")
    if (!/^(?:[0-9a-f]{6}|[0-9a-f]{8})$/i.test(value))
      return false
    const alpha = value.length === 8
      ? parseInt(value.slice(6, 8), 16) / 255 : 1
    root.setPickerColor(Qt.rgba(
      parseInt(value.slice(0, 2), 16) / 255,
      parseInt(value.slice(2, 4), 16) / 255,
      parseInt(value.slice(4, 6), 16) / 255,
      alpha
    ))
    return true
  }

  function applyPickerColor() {
    if (!root.updatePickerFromHex()) {
      root.pickerHexText = root.hexForColor(root.pickerColor)
      colorHexInput.text = root.pickerHexText
      return
    }
    ScreenshotService.setAnnotationColor(root.pickerColor)
    root.closeColorPicker()
  }

  function closeColorPicker() {
    root.colorPickerOpen = false
    colorHexInput.focus = false
    Qt.callLater(function() {
      if (root.visible && root.showToolbar)
        overlay.forceActiveFocus()
    })
  }

  function handlePickerKey(event) {
    if (!root.colorPickerOpen)
      return false
    if (event.key === Qt.Key_Escape) {
      root.closeColorPicker()
      event.accepted = true
      return true
    }
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      root.applyPickerColor()
      event.accepted = true
      return true
    }
    const modifiers = Number(event.modifiers) || 0
    const control = (modifiers & Qt.ControlModifier) !== 0
    const altOrMeta = (modifiers & (Qt.AltModifier | Qt.MetaModifier)) !== 0
    const redo = control && !altOrMeta
      && (event.key === Qt.Key_Y
        || ((modifiers & Qt.ShiftModifier) !== 0
          && event.key === Qt.Key_Z))
    if (redo) {
      ScreenshotService.redoAnnotation()
      event.accepted = true
      return true
    }
    const undo = control
      && (modifiers & (Qt.ShiftModifier | Qt.AltModifier | Qt.MetaModifier)) === 0
      && event.key === Qt.Key_Z
    if (undo) {
      ScreenshotService.undoAnnotation()
      event.accepted = true
      return true
    }
    return false
  }

  function annotationDisplayName(index) {
    const annotation = ScreenshotService.annotations[index]
    if (!annotation)
      return ""
    const labels = {
      pen: qsTr("Pen"),
      arrow: qsTr("Arrow"),
      rectangle: qsTr("Outline box"),
      rectangleFill: qsTr("Solid box"),
      rectangleHighlight: qsTr("Highlight box"),
      line: qsTr("Line"),
      ellipse: qsTr("Oval"),
      marker: qsTr("Marker"),
      text: qsTr("Text"),
      pixelate: qsTr("Pixelate"),
      invert: qsTr("Invert"),
      blur: qsTr("Blur"),
      censor: qsTr("Censor"),
      eraser: qsTr("Transparent erase"),
      circlecount: qsTr("Count")
    }
    let label = labels[annotation.tool] || qsTr("Annotation")
    if (annotation.tool === "pixelate"
        && annotation.pixelateMode === "secure")
      label = qsTr("Secure pixelate")
    if (annotation.tool === "text" && annotation.text)
      label += ": " + annotation.text
    if (annotation.tool === "circlecount")
      label += " " + annotation.count
    return qsTr("%1. %2").arg(index + 1).arg(label)
  }

  function captureMagnifierTexture() {
    if (!magnifier.visible || !root.captureSourceReady
        || root.magnifierTextureCaptured)
      return
    magnifierTexture.scheduleUpdate()
    root.magnifierTextureCaptured = true
  }

  function captureTargetSize(item, pixelSize) {
    const rawScale = item && item.window
      ? Number(item.window.devicePixelRatio) : 1
    const scale = Number.isFinite(rawScale) && rawScale > 0 ? rawScale : 1
    // grabToImage scales its requested logical size by the window DPR.
    return Qt.size(
      Math.max(1, Math.round(pixelSize.width / scale)),
      Math.max(1, Math.round(pixelSize.height / scale))
    )
  }

  function capturePixelSampleSource() {
    if (!magnifier.visible || !root.captureSourceReady
        || root.pixelSampleCapturePending
        || ScreenshotService.pixelSampleSourcePath !== ""
        || ScreenshotService.pixelSampleRawPath !== "")
      return
    const path = ScreenshotService.createPixelSamplePath()
    if (!path) {
      ScreenshotService.pixelColorError =
        qsTr("Could not create a temporary pixel sample.")
      return
    }
    const captureSize = root.captureTargetSize(
      root.captureSourceItem, root.captureSourceSize
    )
    root.pixelSampleCapturePending = true
    ScreenshotService.registerPixelSampleSource(
      path, root.captureSourceSize.width, root.captureSourceSize.height
    )
    root.captureSourceItem.grabToImage(function(result) {
      root.pixelSampleCapturePending = false
      if (ScreenshotService.pixelSampleSourcePath !== path)
        return
      if (!magnifier.visible) {
        ScreenshotService.clearPixelSampleSource()
        return
      }
      const saved = result.saveToFile(path)
      ScreenshotService.finishPixelSampleCapture(path, saved)
      if (saved)
        root.schedulePixelSample()
    }, captureSize)
  }

  function schedulePixelSample() {
    if (magnifier.visible && ScreenshotService.pixelSampleSourceReady)
      pixelSampleTimer.restart()
  }

  screen: root.targetScreen
  visible: ScreenshotService.liveAnnotationActive
    ? root.liveThisScreen
    : ScreenshotService.phase !== "idle"
      && ScreenshotService.phase !== "delaying"
  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }
  exclusionMode: ExclusionMode.Ignore
  color: "transparent"
  surfaceFormat.opaque: false
  WlrLayershell.namespace: "myquickshell-screenshot"
  WlrLayershell.layer: ScreenshotService.phase === "preparing"
      && !ScreenshotService.captureIsDebugScreenshot
    ? WlrLayer.Background : WlrLayer.Overlay
  WlrLayershell.keyboardFocus: !ScreenshotService.passthroughEnabled
    && ((ScreenshotService.phase === "select"
    || ScreenshotService.phase === "annotate"
    || ScreenshotService.phase === "error") && root.showToolbar)
    ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

  Shortcut {
    sequence: root.qtShortcutSequence(ScreenshotService.shortcut)
    context: Qt.ApplicationShortcut
    autoRepeat: false
    enabled: root.liveThisScreen
      && (ScreenshotService.phase === "annotate"
        || ScreenshotService.phase === "preparing")
      && !ScreenshotService.passthroughEnabled
    onActivated: ScreenshotService.start()
  }

  Item {
    id: overlay
    anchors.fill: parent
    opacity: root.zoomSnapshotPending ? 0 : 1
    focus: (ScreenshotService.phase === "select"
      || ScreenshotService.phase === "annotate"
      || ScreenshotService.phase === "error") && root.showToolbar

    Item {
      id: zoomCanvas
      x: root.canvasPanX
      y: root.canvasPanY
      width: root.width
      height: root.height
      scale: root.canvasZoom
      transformOrigin: Item.TopLeft
      clip: true
    }

    Item {
      id: hudLayer
      x: root.counterTransformHud
        ? root.pointerX * (1 - 1 / root.hudZoomFactor) : 0
      y: root.counterTransformHud
        ? root.pointerY * (1 - 1 / root.hudZoomFactor) : 0
      width: root.width
      height: root.height
      scale: 1 / root.hudZoomFactor
      transformOrigin: Item.TopLeft
      z: 50

      Rectangle {
        id: ocrLoadingIndicator
        visible: SettingsData.screenshotShowOcrLoading
          && ScreenshotService.screenshotOcrLoading
          && root.selectingThisScreen
        width: Theme.spaceXL * 11
        height: Theme.spaceXL * 3
        x: Math.max(Theme.spaceM, Math.min(
          hudLayer.width - width - Theme.spaceM,
          root.regionX + root.regionWidth / 2 - width / 2
        ))
        y: Math.max(Theme.spaceM, Math.min(
          hudLayer.height - height - Theme.spaceM,
          root.regionY + root.regionHeight / 2 - height / 2
        ))
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainer, 0.94)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)
        z: 100

        Row {
          anchors.centerIn: parent
          spacing: Theme.spaceS

          Item {
            id: ocrLoadingSpinner
            width: Theme.spaceL
            height: Theme.spaceL

            NumberAnimation on rotation {
              from: 0
              to: 360
              duration: 900
              loops: Animation.Infinite
              running: ocrLoadingIndicator.visible
            }

            Repeater {
              model: 8
              delegate: Rectangle {
                required property int index
                readonly property real angle: index * Math.PI / 4
                width: Theme.spaceXS
                height: Theme.spaceXS
                x: ocrLoadingSpinner.width / 2
                  + Math.cos(angle) * Theme.spaceS - width / 2
                y: ocrLoadingSpinner.height / 2
                  + Math.sin(angle) * Theme.spaceS - height / 2
                radius: Theme.pillRadius
                color: Theme.primary
                opacity: 0.3 + (index + 1) * 0.08
              }
            }
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Recognizing text…")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }
        }
      }
    }

    HoverHandler {
      id: overlayHoverHandler
      acceptedDevices: PointerDevice.Mouse
      onPointChanged: root.updatePointerFromHover()
      onHoveredChanged: {
        root.pointerInside = hovered
        if (hovered)
          root.updatePointerFromHover()
        if (!hovered && ScreenshotService.liveAnnotationActive)
          ScreenshotService.endLiveAnnotationZoom()
      }
    }

    MouseArea {
      anchors.fill: parent
      enabled: root.canvasZoom > 1
        && (root.showToolbar || root.selectingThisScreen || root.liveThisScreen)
      acceptedButtons: Qt.MiddleButton
      z: 1
      onPressed: function(mouse) {
        root.panStartX = mouse.x
        root.panStartY = mouse.y
        root.panStartOffsetX = root.canvasPanX
        root.panStartOffsetY = root.canvasPanY
      }
      onPositionChanged: function(mouse) {
        if (!pressed)
          return
        root.canvasPanX = root.panStartOffsetX + mouse.x - root.panStartX
        root.canvasPanY = root.panStartOffsetY + mouse.y - root.panStartY
        root.clampCanvasPan()
        root.syncCanvasZoom()
      }
    }

    Item {
      id: captureViewport
      parent: zoomCanvas
      x: root.savingThisScreen ? root.regionX : 0
      y: root.savingThisScreen ? root.regionY : 0
      width: root.savingThisScreen ? root.regionWidth : root.width
      height: root.savingThisScreen ? root.regionHeight : root.height
      clip: true

      Item {
        id: transparencyBackground
        anchors.fill: parent
        visible: root.selectingThisScreen
          && ScreenshotService.phase === "annotate"
          && ScreenshotService.annotations.some(
          function(annotation) {
            return annotation.tool === "eraser"
              && annotation.eraserMode === "pixels"
          }
        )

        onVisibleChanged: {
          if (visible)
            transparencyCheckerboard.requestPaint()
        }

        Rectangle {
          anchors.fill: parent
          color: Theme.surface
        }

        Canvas {
          id: transparencyCheckerboard
          anchors.fill: parent

          onPaint: {
            const context = getContext("2d")
            context.clearRect(0, 0, width, height)
            context.fillStyle = Theme.inverseSurface
            const squareSize = Theme.spaceL
            const columns = Math.ceil(width / squareSize)
            const rows = Math.ceil(height / squareSize)
            for (let row = 0; row < rows; row++) {
              for (let column = 0; column < columns; column++) {
                if ((row + column) % 2 === 0)
                  context.fillRect(
                    column * squareSize, row * squareSize,
                    squareSize, squareSize
                  )
              }
            }
          }

          onWidthChanged: requestPaint()
          onHeightChanged: requestPaint()

          Connections {
            target: Theme
            function onSurfaceChanged() {
              transparencyCheckerboard.requestPaint()
            }
            function onInverseSurfaceChanged() {
              transparencyCheckerboard.requestPaint()
            }
          }
        }
      }

      Item {
        id: baseImageLayer
        anchors.fill: parent
        opacity: ScreenshotService.liveAnnotationActive
          && !ScreenshotService.freezeFrame
          && !root.zoomSnapshotActive
          && root.canvasZoom <= 1 ? 0 : 1
        layer.enabled: root.selectingThisScreen
          && ScreenshotService.annotations.some(
          function(annotation) {
            return annotation.tool === "eraser"
              && annotation.eraserMode === "pixels"
          }
        )
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: ShaderEffectSource {
            sourceItem: pixelEraserMask
            hideSource: true
            live: true
          }
        }

        ScreencopyView {
          id: frozenFrame
          x: root.savingThisScreen ? -root.regionX : 0
          y: root.savingThisScreen ? -root.regionY : 0
          width: root.width
          height: root.height
          captureSource: ScreenshotService.phase === "idle"
            || (ScreenshotService.liveAnnotationActive
              && !root.liveThisScreen)
            || (root.zoomSnapshotPending
              && root.zoomSnapshotCaptureStage < 4)
            || root.liveSourceCaptureStage === 2
            || root.liveSourceFrameScreen
            ? null : root.targetScreen
          paintCursor: SettingsData.screenshotShowPointer
          live: ScreenshotService.liveAnnotationActive
            && !ScreenshotService.freezeFrame
            && !root.zoomSnapshotPending
            && !root.zoomSnapshotActive

          onHasContentChanged: {
            if (root.zoomSnapshotPending) {
              if (hasContent && root.zoomSnapshotCaptureStage === 4) {
                root.finishZoomSnapshotCapture()
              }
            }
            if (hasContent) {
              if (root.liveSourceCaptureStage === 3
                  && ScreenshotService.liveScreenshotSourceCapturePending)
                ScreenshotService.outputReady(
                  root.targetScreen, captureViewport, sourceSize, true
                )
              else
                ScreenshotService.outputReady(
                  root.targetScreen, captureViewport, sourceSize
                )
              root.captureMagnifierTexture()
              root.capturePixelSampleSource()
            } else
              root.magnifierTextureCaptured = false
          }
        }

        Image {
          id: liveSourceFrame
          x: root.savingThisScreen ? -root.regionX : 0
          y: root.savingThisScreen ? -root.regionY : 0
          width: root.width
          height: root.height
          visible: root.liveSourceFrameScreen
          source: visible
            ? "file://" + ScreenshotService.captureLiveSourcePath : ""
          fillMode: Image.Stretch
          asynchronous: true
          cache: false
          smooth: false

          onStatusChanged: {
            if (status === Image.Ready) {
              if (ScreenshotService.phase === "preparing")
                ScreenshotService.outputReady(
                  root.targetScreen, captureViewport, sourceSize
                )
              root.captureMagnifierTexture()
              root.capturePixelSampleSource()
            } else if (status === Image.Error
                && ScreenshotService.phase === "preparing") {
              ScreenshotService.failLiveScreenshotSourceLoad()
            }
          }
        }
      }

      Canvas {
        id: spotlightCanvas
        parent: zoomCanvas
        anchors.fill: parent
        visible: root.liveThisScreen
          && ScreenshotService.presenterMode === "spotlight"

        onPaint: {
          const context = getContext("2d")
          context.clearRect(0, 0, width, height)
          context.fillStyle = Theme.withAlpha(Theme.scrim, 0.62)
          context.fillRect(0, 0, width, height)
          context.globalCompositeOperation = "destination-out"
          context.beginPath()
          context.arc(
            root.pointerX, root.pointerY, Theme.spaceXL * 7, 0, Math.PI * 2
          )
          context.fill()
        }

        onVisibleChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
      }

      Canvas {
        id: pixelEraserMask
        parent: zoomCanvas
        anchors.fill: parent
        visible: false

        onPaint: {
          const context = getContext("2d")
          context.clearRect(0, 0, width, height)
          context.fillStyle = "white"
          context.fillRect(0, 0, width, height)
          context.save()
          context.translate(
            -(root.savingThisScreen ? root.regionX : 0),
            -(root.savingThisScreen ? root.regionY : 0)
          )
          context.globalCompositeOperation = "destination-out"
          context.lineCap = "round"
          context.lineJoin = "round"
          const annotations = ScreenshotService.annotations
          for (let i = 0; i < annotations.length; i++) {
            const annotation = i === ScreenshotService.annotationEditIndex
                && ScreenshotService.currentAnnotation
              ? ScreenshotService.currentAnnotation : annotations[i]
            if (annotation.tool !== "eraser"
                || annotation.eraserMode !== "pixels")
              continue
            const points = annotation.points || []
            if (points.length === 0)
              continue
            context.lineWidth = Math.max(1, Number(annotation.width) || 3)
            context.beginPath()
            context.moveTo(points[0].x, points[0].y)
            if (points.length === 1) {
              context.lineTo(points[0].x, points[0].y)
            } else {
              for (let point = 1; point < points.length; point++)
                context.lineTo(points[point].x, points[point].y)
            }
            context.stroke()
          }
          context.restore()
        }

        Connections {
          target: ScreenshotService
          function onAnnotationsChanged() {
            pixelEraserMask.requestPaint()
          }
          function onCurrentAnnotationChanged() {
            pixelEraserMask.requestPaint()
          }
          function onAnnotationEditIndexChanged() {
            pixelEraserMask.requestPaint()
          }
          function onPhaseChanged() {
            pixelEraserMask.requestPaint()
          }
        }
      }

      Repeater {
        parent: zoomCanvas
        model: ScreenshotService.annotations.length

        delegate: Item {
          id: annotationDelegate
          required property int index
          readonly property var modelData:
            index === ScreenshotService.annotationEditIndex
              && ScreenshotService.currentAnnotation
              ? ScreenshotService.currentAnnotation
              : ScreenshotService.annotations[index]
          width: root.width
          height: root.height

          ScreenshotAnnotationNode {
            modelData: annotationDelegate.modelData
            index: annotationDelegate.index
            sourceItem: root.captureSourceItem
            sourcePixelSize: root.captureSourceSize
            saving: root.savingThisScreen
            regionX: root.regionX
            regionY: root.regionY
          }
        }
      }

      // Keep OCR geometry in captured pixels so drawing and hit-testing share
      // the same crop-to-canvas transform.
      Item {
        id: screenshotOcrCoordinates
        x: ScreenshotService.screenshotOcrRegionX
        y: ScreenshotService.screenshotOcrRegionY
        width: ScreenshotService.screenshotOcrImageWidth
        height: ScreenshotService.screenshotOcrImageHeight
        visible: root.selectingThisScreen
          && ScreenshotService.screenshotOcrTextLayerVisible
          && ScreenshotService.screenshotOcrWordsMappingVersion
            === ScreenshotService.screenshotOcrMappingVersion
          && ScreenshotService.screenshotOcrRegionMatchesSelection()
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate")
        z: 4
        transform: Scale {
          origin.x: 0
          origin.y: 0
          xScale: screenshotOcrCoordinates.width > 0
            ? ScreenshotService.screenshotOcrRegionWidth
              / screenshotOcrCoordinates.width : 1
          yScale: screenshotOcrCoordinates.height > 0
            ? ScreenshotService.screenshotOcrRegionHeight
              / screenshotOcrCoordinates.height : 1
        }

        Repeater {
          model: root.screenshotOcrTextLayout()

          delegate: Rectangle {
            required property var modelData
            x: modelData.left
            y: modelData.top
            width: Math.max(1, modelData.right - modelData.left)
            height: Math.max(1, modelData.bottom - modelData.top)
            color: Theme.withAlpha(Theme.primary, 0.2)
          }
        }

        Repeater {
          model: root.selectedOcrTextRuns()

          delegate: Rectangle {
            required property var modelData
            x: modelData.left
            y: modelData.top
            width: Math.max(0, modelData.right - modelData.left)
            height: Math.max(0, modelData.bottom - modelData.top)
            color: Theme.withAlpha(Theme.primary, 0.48)
          }
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton
          cursorShape: root.ocrTextPositionAt(mouseX, mouseY, false) >= 0
            ? Qt.IBeamCursor : Qt.ArrowCursor
          preventStealing: true
          z: 2
          onPressed: function(mouse) {
            mouse.accepted = true
            root.beginOcrTextSelection(mouse.x, mouse.y)
          }
          onPositionChanged: function(mouse) {
            if (pressed)
              root.extendOcrTextSelection(mouse.x, mouse.y)
          }
          onReleased: function(mouse) {
            root.extendOcrTextSelection(mouse.x, mouse.y)
          }
        }
      }

      Rectangle {
        parent: zoomCanvas
        visible: root.liveThisScreen
          && ScreenshotService.presenterMode === "laser"
          && root.pointerInside
        x: root.pointerX - width / 2
        y: root.pointerY - height / 2
        width: Theme.spaceL
        height: Theme.spaceL
        radius: Theme.pillRadius
        color: Theme.error
        border.width: 1
        border.color: Theme.surface
        z: 2
      }

      Rectangle {
        parent: zoomCanvas
        visible: root.liveThisScreen
          && ScreenshotService.clickHighlightVisible
        x: ScreenshotService.clickHighlightX - width / 2
        y: ScreenshotService.clickHighlightY - height / 2
        width: Theme.spaceXL * 2
        height: width
        radius: Theme.pillRadius
        color: "transparent"
        border.width: 2
        border.color: Theme.primary
        opacity: ScreenshotService.clickHighlightVisible ? 0.9 : 0
        z: 3
      }

      Rectangle {
        parent: zoomCanvas
        visible: ScreenshotService.phase === "annotate"
          && ScreenshotService.annotationMarqueeActive
          && root.selectingThisScreen
        x: Math.min(
          ScreenshotService.annotationMarqueeStartX,
          ScreenshotService.annotationMarqueeEndX
        )
        y: Math.min(
          ScreenshotService.annotationMarqueeStartY,
          ScreenshotService.annotationMarqueeEndY
        )
        width: Math.abs(
          ScreenshotService.annotationMarqueeEndX
            - ScreenshotService.annotationMarqueeStartX
        )
        height: Math.abs(
          ScreenshotService.annotationMarqueeEndY
            - ScreenshotService.annotationMarqueeStartY
        )
        color: Theme.withAlpha(Theme.primary, 0.14)
        border.width: 1
        border.color: Theme.primary
        z: 1
      }
    }

    Rectangle {
      id: magnifier
      parent: hudLayer
      readonly property real lensSize: Theme.spaceXL * 5
      readonly property real pixelScaleX: root.captureSourceSize.width > 0
        && root.width > 0 ? root.captureSourceSize.width / root.width : 1
      readonly property real pixelScaleY: root.captureSourceSize.height > 0
        && root.height > 0 ? root.captureSourceSize.height / root.height : 1
      readonly property real zoom: 16 * Math.max(pixelScaleX, pixelScaleY)
      readonly property int sourcePixelX: Math.max(0, Math.min(
        root.captureSourceSize.width - 1,
        Math.floor(root.pointerX * pixelScaleX)
      ))
      readonly property int sourcePixelY: Math.max(0, Math.min(
        root.captureSourceSize.height - 1,
        Math.floor(root.pointerY * pixelScaleY)
      ))
      readonly property real pointedPixelX: root.captureSourceSize.width > 0
        ? Math.min(root.captureSourceSize.width - 0.5, Math.max(
          0.5, sourcePixelX + 0.5
        )) / pixelScaleX : root.pointerX
      readonly property real pointedPixelY: root.captureSourceSize.height > 0
        ? Math.min(root.captureSourceSize.height - 0.5, Math.max(
          0.5, sourcePixelY + 0.5
        )) / pixelScaleY : root.pointerY
      readonly property int samplePixelX:
        ScreenshotService.pixelSampleSourceWidth > 0
        && root.captureSourceSize.width > 0
          ? Math.max(0, Math.min(
            ScreenshotService.pixelSampleSourceWidth - 1,
            Math.floor((sourcePixelX + 0.5)
              * ScreenshotService.pixelSampleSourceWidth
              / root.captureSourceSize.width)
          )) : sourcePixelX
      readonly property int samplePixelY:
        ScreenshotService.pixelSampleSourceHeight > 0
        && root.captureSourceSize.height > 0
          ? Math.max(0, Math.min(
            ScreenshotService.pixelSampleSourceHeight - 1,
            Math.floor((sourcePixelY + 0.5)
              * ScreenshotService.pixelSampleSourceHeight
              / root.captureSourceSize.height)
          )) : sourcePixelY
      readonly property bool sampleMatchesPointer:
        ScreenshotService.sampledPixelX === samplePixelX
        && ScreenshotService.sampledPixelY === samplePixelY
      readonly property color sampleOutlineColor:
        sampleMatchesPointer && ScreenshotService.pixelColorHex !== ""
          ? ScreenshotService.sampledPixelColor : Theme.primary
      visible: SettingsData.screenshotShowMagnifier
        && ScreenshotService.magnifierEnabled
        && root.pointerInside && root.selectingThisScreen
        && (ScreenshotService.phase === "select"
          || ScreenshotService.phase === "annotate")
      width: lensSize
      height: lensSize
      x: Math.max(Theme.spaceXS, Math.min(
        overlay.width - width - Theme.spaceXS,
        root.zoomedPointerX + Theme.spaceM
      ))
      y: Math.max(Theme.spaceXS, Math.min(
        overlay.height - height - Theme.spaceXS,
        root.zoomedPointerY + Theme.spaceM
      ))
      radius: SettingsData.screenshotMagnifierSquare
        ? Theme.cornerRadius : Theme.pillRadius
      clip: true
      color: Theme.surfaceContainer
      border.width: 0
      z: 3

      onVisibleChanged: {
        if (visible) {
          root.captureMagnifierTexture()
          root.capturePixelSampleSource()
          root.schedulePixelSample()
        }
      }

      ShaderEffectSource {
        id: magnifierTexture
        x: magnifier.width / 2 - magnifier.pointedPixelX * magnifier.zoom
        y: magnifier.height / 2 - magnifier.pointedPixelY * magnifier.zoom
        width: root.width
        height: root.height
        scale: magnifier.zoom
        transformOrigin: Item.TopLeft
        sourceItem: root.captureSourceItem
        textureSize: root.captureSourceSize
        smooth: false
        live: false
      }

      Rectangle {
        anchors.centerIn: parent
        width: 1
        height: parent.height
        color: Theme.primary
        opacity: 0.75
      }

      Rectangle {
        anchors.centerIn: parent
        width: parent.width
        height: 1
        color: Theme.primary
        opacity: 0.75
      }

      Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.spaceXS
        width: parent.width - Theme.spaceS * 2
        height: Theme.spaceXL * 2
        radius: Theme.hoverRadius
        color: Theme.withAlpha(
          Theme.surfaceContainer, SettingsData.popupTransparency
        )
        z: 2

        Column {
          anchors.fill: parent
          anchors.margins: Theme.spaceXS
          spacing: 0

          Text {
            width: parent.width
            height: parent.height / 2
            text: magnifier.sampleMatchesPointer
              && ScreenshotService.pixelColorHex !== ""
              ? ScreenshotService.pixelColorHex
              : ScreenshotService.pixelColorError || qsTr("Sampling…")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            height: parent.height / 2
            text: magnifier.sampleMatchesPointer
              && ScreenshotService.pixelColorRgba !== ""
              ? ScreenshotService.pixelColorRgba
              : qsTr("Ctrl+Shift+C copies")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 3
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
          }
        }
      }

      Timer {
        id: pixelSampleTimer
        interval: 80
        repeat: false
        onTriggered: {
          if (magnifier.visible)
            ScreenshotService.samplePixelAt(
              magnifier.samplePixelX, magnifier.samplePixelY
            )
        }
      }
    }

    Rectangle {
      parent: hudLayer
      visible: magnifier.visible
      x: magnifier.x - Theme.spaceXS
      y: magnifier.y - Theme.spaceXS
      width: magnifier.width + Theme.spaceXS * 2
      height: magnifier.height + Theme.spaceXS * 2
      color: "transparent"
      border.width: Theme.spaceXS
      border.color: magnifier.sampleOutlineColor
      z: 4
    }

    Rectangle {
      parent: zoomCanvas
      anchors.fill: parent
      visible: root.dimCaptureBackground
        && !(root.selectingThisScreen && ScreenshotService.hasSelection)
      color: Theme.withAlpha(Theme.scrim, 0.46)
      z: 1
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: 0
      y: 0
      width: root.width
      height: root.regionY
      color: Theme.withAlpha(Theme.scrim, 0.24)
      z: 1
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: 0
      y: root.regionY + root.regionHeight
      width: root.width
      height: Math.max(0, root.height - y)
      color: Theme.withAlpha(Theme.scrim, 0.24)
      z: 1
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: 0
      y: root.regionY
      width: root.regionX
      height: root.regionHeight
      color: Theme.withAlpha(Theme.scrim, 0.24)
      z: 1
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: root.regionX
      y: 0
      width: root.regionWidth
      height: root.regionY
      color: Theme.withAlpha(Theme.scrim, 0.46)
      z: 2
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: root.regionX
      y: root.regionY + root.regionHeight
      width: root.regionWidth
      height: Math.max(0, root.height - y)
      color: Theme.withAlpha(Theme.scrim, 0.46)
      z: 2
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: root.regionX + root.regionWidth
      y: root.regionY
      width: Math.max(0, root.width - x)
      height: root.regionHeight
      color: Theme.withAlpha(Theme.scrim, 0.24)
      z: 1
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: 0
      y: root.regionY
      width: root.regionX
      height: root.regionHeight
      color: Theme.withAlpha(Theme.scrim, 0.46)
      z: 2
    }

    Rectangle {
      parent: zoomCanvas
      visible: root.dimCaptureBackground && root.selectingThisScreen
      x: root.regionX + root.regionWidth
      y: root.regionY
      width: Math.max(0, root.width - x)
      height: root.regionHeight
      color: Theme.withAlpha(Theme.scrim, 0.46)
      z: 2
    }

    Rectangle {
      parent: zoomCanvas
      visible: (ScreenshotService.phase === "select"
        || ScreenshotService.phase === "annotate")
        && root.selectingThisScreen && ScreenshotService.hasSelection
      x: root.regionX
      y: root.regionY
      width: root.regionWidth
      height: root.regionHeight
      color: "transparent"
      border.width: root.fullFrameSelected ? 0 : 2
      border.color: Theme.primary
      z: 3

      Repeater {
        model: ScreenshotService.phase === "select"
          && !root.fullFrameSelected
          ? [
            { handle: "nw" }, { handle: "n" }, { handle: "ne" },
            { handle: "e" }, { handle: "se" }, { handle: "s" },
            { handle: "sw" }, { handle: "w" }
          ] : []

        delegate: Rectangle {
          required property var modelData
          readonly property bool west: modelData.handle.indexOf("w") >= 0
          readonly property bool east: modelData.handle.indexOf("e") >= 0
          readonly property bool north: modelData.handle.indexOf("n") >= 0
          readonly property bool south: modelData.handle.indexOf("s") >= 0
          width: west || east ? Theme.spaceS : Theme.spaceM
          height: north || south ? Theme.spaceS : Theme.spaceM
          x: west ? -Theme.spaceXS
            : east ? parent.width - width + Theme.spaceXS
            : (parent.width - width) / 2
          y: north ? -Theme.spaceXS
            : south ? parent.height - height + Theme.spaceXS
            : (parent.height - height) / 2
          radius: Theme.hoverRadius
          color: Theme.surfaceContainer
          border.width: 1
          border.color: Theme.primary
          z: 2

          MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: function(mouse) {
              const point = parent.mapToItem(zoomCanvas, mouse.x, mouse.y)
              ScreenshotService.beginSelectionResize(
                root.targetScreen, modelData.handle, point.x, point.y
              )
            }
            onPositionChanged: function(mouse) {
              if (!pressed)
                return
              const point = parent.mapToItem(zoomCanvas, mouse.x, mouse.y)
              ScreenshotService.updateSelection(
                root.targetScreen, point.x, point.y
              )
            }
            onReleased: ScreenshotService.finishSelection(root.targetScreen)
          }
        }
      }
    }

    MouseArea {
      parent: zoomCanvas
      anchors.fill: parent
      enabled: ScreenshotService.phase === "select"
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      onEntered: root.pointerInside = true
      onPositionChanged: function(mouse) {
        root.pointerX = mouse.x
        root.pointerY = mouse.y
        root.schedulePixelSample()
        if (pressed)
          ScreenshotService.updateSelection(root.targetScreen, mouse.x, mouse.y)
      }
      onPressed: function(mouse) {
        ScreenshotService.beginSelection(
          root.targetScreen, mouse.x, mouse.y, captureViewport,
          root.captureSourceSize
        )
      }
      onReleased: ScreenshotService.finishSelection(root.targetScreen)
    }

    MouseArea {
      parent: zoomCanvas
      visible: ScreenshotService.phase === "annotate"
        && root.selectingThisScreen
      x: root.regionX
      y: root.regionY
      width: root.regionWidth
      height: root.regionHeight
      acceptedButtons: Qt.LeftButton
      hoverEnabled: true
      onEntered: root.pointerInside = true
      onPositionChanged: function(mouse) {
        root.pointerInside = true
        root.pointerX = mouse.x + root.regionX
        root.pointerY = mouse.y + root.regionY
        root.schedulePixelSample()
        if (ScreenshotService.presenterMode === "spotlight")
          spotlightCanvas.requestPaint()
        if (pressed && ScreenshotService.annotationTool !== "text")
          ScreenshotService.updateAnnotation(
            root.targetScreen, root.pointerX, root.pointerY
          )
      }
      onPressed: function(mouse) {
        ScreenshotService.showClickHighlight(
          mouse.x + root.regionX, mouse.y + root.regionY
        )
        ScreenshotService.beginAnnotation(
          root.targetScreen, mouse.x + root.regionX, mouse.y + root.regionY,
          mouse.modifiers
        )
      }
      onReleased: {
        if (ScreenshotService.presenterMode === "")
          ScreenshotService.finishAnnotation(root.targetScreen)
      }
      onDoubleClicked: function(mouse) {
        if (ScreenshotService.presenterMode !== "")
          return
        ScreenshotService.selectAnnotationAt(
          root.targetScreen, mouse.x + root.regionX, mouse.y + root.regionY
        )
        ScreenshotService.editSelectedText()
      }
    }

    TextInput {
      id: annotationTextInput
      parent: zoomCanvas
      visible: ScreenshotService.phase === "annotate"
        && root.selectingThisScreen
        && ScreenshotService.currentAnnotation
        && ScreenshotService.currentAnnotation.tool === "text"
      x: visible ? Math.max(root.regionX, Math.min(
        root.regionX + root.regionWidth - width,
          root.editingTextX
      )) : 0
      y: visible ? Math.max(root.regionY, Math.min(
        root.regionY + root.regionHeight - height,
          root.editingTextY
      )) : 0
      width: Math.min(220, root.regionWidth)
      height: Theme.spaceXL
      color: ScreenshotService.currentAnnotation
        ? ScreenshotService.currentAnnotation.color : Theme.surfaceText
      selectionColor: Theme.withAlpha(Theme.primary, 0.35)
      selectedTextColor: Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Theme.fontSizeMedium
      focus: visible
      clip: true
      transform: Scale {
        origin.x: 0
        origin.y: 0
        xScale: root.editingTextScaleX
        yScale: root.editingTextScaleY
      }

      Rectangle {
        z: -1
        anchors.fill: parent
        color: Theme.withAlpha(Theme.surfaceContainer, 0.9)
        border.width: 1
        border.color: Theme.primary
        radius: Theme.hoverRadius
      }

      onTextEdited: ScreenshotService.updateAnnotationText(text)
      onActiveFocusChanged: {
        if (!activeFocus && ScreenshotService.currentAnnotation
            && ScreenshotService.currentAnnotation.tool === "text")
          ScreenshotService.commitTextAnnotation()
      }
      onVisibleChanged: {
        if (visible && ScreenshotService.currentAnnotation)
          text = ScreenshotService.currentAnnotation.text || ""
      }
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          ScreenshotService.cancelCurrentAnnotation()
          event.accepted = true
        } else if (event.key === Qt.Key_Return
            || event.key === Qt.Key_Enter) {
          ScreenshotService.commitTextAnnotation()
          event.accepted = true
        }
      }
    }

    Rectangle {
      parent: hudLayer
      visible: root.annotationListOpen
        && root.toolbarShown
        && ScreenshotService.phase === "annotate"
        && ScreenshotService.annotationTool === "select"
        && root.selectingThisScreen
      x: Math.max(Theme.spaceM, overlay.width - width - Theme.spaceM)
      y: Theme.spaceM
      width: Math.min(280, Math.max(1, overlay.width - Theme.spaceL * 2))
      height: Math.min(360, Math.max(1, overlay.height - Theme.spaceL * 2))
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)
      z: 4

      Column {
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS

        Row {
          id: annotationListHeader
          width: parent.width
          height: Theme.spaceXL
          spacing: Theme.spaceS

          Text {
            width: parent.width - clearSelectionText.width - parent.spacing
            height: parent.height
            text: qsTr("Objects (%1)").arg(ScreenshotService.annotations.length)
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
          }

          Text {
            id: clearSelectionText
            width: implicitWidth
            height: parent.height
            text: qsTr("Clear")
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            verticalAlignment: Text.AlignVCenter

            MouseArea {
              anchors.fill: parent
              onClicked: ScreenshotService.setSelectedAnnotationIndexes([])
            }
          }
        }

        Text {
          id: annotationListHint
          width: parent.width
          text: qsTr("Click to select, Ctrl/Shift-click to extend, or drag a box on the image.")
          color: Theme.surfaceVariantText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          wrapMode: Text.Wrap
        }

        Column {
          id: annotationTransformEditor
          width: parent.width
          visible: ScreenshotService.activeAnnotationIndex >= 0
            && ScreenshotService.activeAnnotationIndex
              < ScreenshotService.annotations.length
          spacing: Theme.spaceXS

          Repeater {
            model: {
              if (!annotationTransformEditor.visible)
                return []
              const annotation = ScreenshotService.annotations[
                ScreenshotService.activeAnnotationIndex
              ]
              const rows = [
                {
                  label: qsTr("Zoom"),
                  property: "zoom",
                  value: Number(annotation.zoom) || 1
                },
                {
                  label: qsTr("Stretch X"),
                  property: "stretchX",
                  value: Number(annotation.stretchX) || 1
                },
                {
                  label: qsTr("Stretch Y"),
                  property: "stretchY",
                  value: Number(annotation.stretchY) || 1
                }
              ]
              if (annotation.tool === "blur") {
                rows.push({
                  label: qsTr("Blur"),
                  property: "blur",
                  value: Number(annotation.blur) || 0.55
                })
              }
              return rows
            }

            delegate: Row {
              required property var modelData
              width: annotationTransformEditor.width
              height: Theme.spaceL
              spacing: Theme.spaceXS

              Text {
                width: parent.width - Theme.spaceL * 2 - parent.spacing * 2
                height: parent.height
                text: modelData.label + " "
                  + Math.round(modelData.value * 100) + "%"
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                verticalAlignment: Text.AlignVCenter
              }

              Rectangle {
                width: Theme.spaceL
                height: parent.height
                radius: Theme.hoverRadius
                color: transformDownMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

                Text {
                  anchors.fill: parent
                  text: "−"
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                  id: transformDownMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: ScreenshotService.setSelectedAnnotationTransform(
                    modelData.property, modelData.value - 0.1
                  )
                }
              }

              Rectangle {
                width: Theme.spaceL
                height: parent.height
                radius: Theme.hoverRadius
                color: transformUpMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

                Text {
                  anchors.fill: parent
                  text: "+"
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                  id: transformUpMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: ScreenshotService.setSelectedAnnotationTransform(
                    modelData.property, modelData.value + 0.1
                  )
                }
              }
            }
          }
        }

        Flickable {
          width: parent.width
          height: Math.max(
            1, parent.height - annotationListHeader.height
              - annotationListHint.implicitHeight
              - annotationTransformEditor.implicitHeight
              - parent.spacing * 3
          )
          contentHeight: annotationListColumn.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          Column {
            id: annotationListColumn
            width: parent.width
            spacing: Theme.spaceXS

            Repeater {
              model: ScreenshotService.annotations.length

              delegate: Rectangle {
                required property int index
                readonly property var modelData:
                  ScreenshotService.annotations[index]
                readonly property bool selected:
                  ScreenshotService.selectedAnnotationIndexes.indexOf(index) >= 0
                width: annotationListColumn.width
                height: Theme.spaceXL + Theme.spaceXS
                radius: Theme.hoverRadius
                color: selected
                  ? Theme.withAlpha(Theme.primary, 0.2)
                  : itemMouse.containsMouse
                    ? Theme.withAlpha(Theme.surfaceText, 0.1)
                    : "transparent"

                Row {
                  anchors.fill: parent
                  anchors.margins: Theme.spaceXS
                  spacing: Theme.spaceS

                  Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.spaceM
                    height: Theme.spaceM
                    radius: Theme.pillRadius
                    color: modelData.colorCss || modelData.color
                      || ScreenshotService.annotationColor
                    border.width: 1
                    border.color: Theme.surfaceText
                  }

                  Text {
                    width: parent.width - Theme.spaceM - parent.spacing
                    height: parent.height
                    text: root.annotationDisplayName(index)
                    color: Theme.surfaceText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                  }
                }

                MouseArea {
                  id: itemMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: function(mouse) {
                    ScreenshotService.selectAnnotation(index, mouse.modifiers)
                  }
                }
              }
            }
          }
        }
      }
    }

    Rectangle {
      id: toolbar
      parent: hudLayer
      visible: root.showToolbar
        && root.toolbarShown
        && (ScreenshotService.phase === "select"
          || ScreenshotService.phase === "annotate"
          || ScreenshotService.phase === "error")
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Theme.spaceXL
      width: toolbarRow.width + Theme.spaceL * 2
      height: toolbarRow.implicitHeight + Theme.spaceM * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)
      z: 2

      Flow {
        id: toolbarRow
        anchors.centerIn: parent
        width: Math.max(
          1, Math.min(
            overlay.width - Theme.spaceL * 2, Theme.spaceXL * 38
          )
        )
        spacing: Theme.spaceM

        Text {
          id: toolbarMessageText
          visible: ScreenshotService.phase !== "saving"
          width: visible ? Math.min(overlay.width * 0.36, 240) : 0
          height: Theme.spaceXL * 2
          text: ScreenshotService.screenshotSessionStack.length > 0
            ? qsTr("Debug capture active · Save or cancel to resume the previous screenshot.")
            : ScreenshotService.phase === "annotate"
            && ScreenshotService.annotationTool === "eraser"
            ? (SettingsData.screenshotShowMagnifier
              ? qsTr("Space: toolbar · Ctrl +/-: zoom · Middle-drag: pan · 1:1: reset · C: Loupe · Item removes touched objects · Stroke erases annotation parts · Pixels creates transparent holes")
              : qsTr("Space: toolbar · Ctrl +/-: zoom · Middle-drag: pan · 1:1: reset · Item removes touched objects · Stroke erases annotation parts · Pixels creates transparent holes"))
            : ScreenshotService.phase === "annotate"
            && ScreenshotService.annotationTool === "pixelate"
            ? (ScreenshotService.pixelateMode === "secure"
              ? qsTr("Secure mosaic never samples pixels inside its marked area")
              : qsTr("Standard pixelation is not secure redaction"))
            : ScreenshotService.phase === "annotate"
              ? (SettingsData.screenshotShowMagnifier
                ? qsTr("Space: toolbar · Ctrl +/-: zoom · Middle-drag: pan · 1:1: reset · C: Loupe · Select/move · Ctrl+Z/Y undo/redo · Delete removes · Esc cancels")
                : qsTr("Space: toolbar · Ctrl +/-: zoom · Middle-drag: pan · 1:1: reset · Select/move · Ctrl+Z/Y undo/redo · Delete removes · Esc cancels"))
              : SettingsData.screenshotShowMagnifier
                ? qsTr("Space: toolbar · Ctrl +/-: zoom · Middle-drag: pan · 1:1: reset · C: Loupe · %1").arg(ScreenshotService.message
                  || qsTr("Drag/move · Handles resize · Arrows move · Shift+arrows resize"))
                : qsTr("Space: toolbar · Ctrl +/-: zoom · Middle-drag: pan · 1:1: reset · %1").arg(ScreenshotService.message
                    || qsTr("Drag/move · Handles resize · Arrows move · Shift+arrows resize"))
          color: ScreenshotService.phase === "error"
            ? Theme.error : Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          verticalAlignment: Text.AlignVCenter
          wrapMode: Text.Wrap
          maximumLineCount: 2
          elide: Text.ElideRight

          MouseArea {
            id: toolbarMessageMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onEntered: {
              toolbarMessageTooltipHideTimer.stop()
              root.toolbarMessageTooltipOpen = true
            }
            onExited: toolbarMessageTooltipHideTimer.restart()
          }
        }

        Row {
          visible: ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate"
          spacing: Theme.spaceXS

          Rectangle {
            width: Theme.spaceXL
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: zoomOutMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: "-"
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeMedium
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: zoomOutMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: root.zoomCanvasBy(0.8)
            }
          }

          Text {
            width: Theme.spaceXL * 2
            height: Theme.spaceXL
            text: Math.round(root.zoomControlScale * 100) + "%"
            color: Theme.surfaceText
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          Rectangle {
            width: Theme.spaceXL
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: zoomInMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: "+"
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeMedium
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: zoomInMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: root.zoomCanvasBy(1.25)
            }
          }

          Rectangle {
            width: Theme.spaceXL * 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: zoomResetMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: "1:1"
              color: Theme.surfaceText
              font.family: Theme.monoFontFamily
              font.pixelSize: Theme.fontSizeSmall
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: zoomResetMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: root.resetCanvasZoom()
            }
          }

          Rectangle {
            width: zoomExportLabel.implicitWidth + Theme.spaceM * 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: ScreenshotService.zoomExportMode !== "off"
              ? Theme.withAlpha(Theme.primary, 0.2)
              : zoomExportMouse.containsMouse
                ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              id: zoomExportLabel
              anchors.centerIn: parent
              text: ScreenshotService.zoomExportMode === "native-crop"
                ? qsTr("Export: Crop")
                : ScreenshotService.zoomExportMode === "scaled-frame"
                  ? qsTr("Export: Scale")
                  : qsTr("Export: Off")
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
              id: zoomExportMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: root.cycleZoomExportMode()
            }
          }
        }

        Repeater {
          model: ScreenshotService.phase === "annotate"
            ? [
                { label: qsTr("Select"), tool: "select", icon: "near_me" },
                { label: qsTr("Pen"), tool: "pen", icon: "gesture" },
                { label: qsTr("Arrow"), tool: "arrow", icon: "arrow_right_alt" },
                { label: qsTr("Shape"), tool: "shape", icon: "category" },
                { label: qsTr("Line"), tool: "line", icon: "horizontal_rule" },
                { label: qsTr("Mark"), tool: "marker", icon: "ink_highlighter" },
                { label: qsTr("Text"), tool: "text", icon: "text_fields" },
                { label: qsTr("Pixelate"), tool: "pixelate", icon: "grid_on" },
                { label: qsTr("Invert"), tool: "invert", icon: "invert_colors" },
                { label: qsTr("Blur"), tool: "blur", icon: "blur_on" },
                { label: qsTr("Censor"), tool: "censor", icon: "block" },
                { label: qsTr("Erase"), tool: "eraser", icon: "ink_eraser" },
                { label: qsTr("Count"), tool: "circlecount", icon: "looks_one" }
              ] : []

          delegate: Rectangle {
            required property var modelData
            width: Theme.spaceXL + Theme.spaceS
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: ScreenshotService.annotationTool === modelData.tool
              ? Theme.withAlpha(Theme.primary, 0.2)
              : toolMouse.containsMouse
                ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            DmsIcon {
              anchors.centerIn: parent
              name: modelData.icon
              size: Theme.iconSizeSmall
              color: Theme.surfaceText
            }

            MouseArea {
              id: toolMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: {
                ScreenshotService.setAnnotationTool(modelData.tool)
                if (modelData.tool !== "select")
                  root.annotationListOpen = false
              }
            }

            Rectangle {
              visible: toolMouse.containsMouse
              anchors.horizontalCenter: parent.horizontalCenter
              anchors.bottom: parent.top
              anchors.bottomMargin: Theme.spaceXS
              width: toolTooltip.implicitWidth + Theme.spaceM
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: Theme.withAlpha(
                Theme.surfaceContainer, SettingsData.popupTransparency
              )
              z: 10

              Text {
                id: toolTooltip
                anchors.centerIn: parent
                text: modelData.label
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }
            }

          }
        }

        Row {
          visible: root.showPixelateOptions
          spacing: Theme.spaceXS

          Repeater {
            model: [
              { label: qsTr("Standard"), value: "standard" },
              { label: qsTr("Secure"), value: "secure" }
            ]

            delegate: Rectangle {
              required property var modelData
              width: pixelateModeText.implicitWidth + Theme.spaceS * 2
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: ScreenshotService.pixelateMode === modelData.value
                ? Theme.withAlpha(Theme.primary, 0.2)
                : pixelateModeMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

              Text {
                id: pixelateModeText
                anchors.centerIn: parent
                text: modelData.label
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }

              MouseArea {
                id: pixelateModeMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: ScreenshotService.setPixelateMode(modelData.value)
              }
            }
          }
        }

        Row {
          visible: root.showShapeOptions
          spacing: Theme.spaceXS

          Repeater {
            model: [
              { label: qsTr("Box"), value: "rectangle" },
              { label: qsTr("Oval"), value: "ellipse" },
              { label: qsTr("Poly"), value: "polygon" }
            ]

            delegate: Rectangle {
              required property var modelData
              width: shapeKindText.implicitWidth + Theme.spaceS * 2
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: root.shapeKindValue === modelData.value
                ? Theme.withAlpha(Theme.primary, 0.2)
                : shapeKindMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

              Text {
                id: shapeKindText
                anchors.centerIn: parent
                text: modelData.label
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }

              MouseArea {
                id: shapeKindMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: ScreenshotService.setShapeOption(
                  "shapeKind", modelData.value
                )
              }
            }
          }

          Repeater {
            model: [
              { label: qsTr("Outline"), value: "outline" },
              { label: qsTr("Highlight"), value: "highlight" },
              { label: qsTr("Solid"), value: "solid" }
            ]

            delegate: Rectangle {
              required property var modelData
              width: shapeStyleText.implicitWidth + Theme.spaceS * 2
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: root.shapeStyleValue === modelData.value
                ? Theme.withAlpha(Theme.primary, 0.2)
                : shapeStyleMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

              Text {
                id: shapeStyleText
                anchors.centerIn: parent
                text: modelData.label
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }

              MouseArea {
                id: shapeStyleMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: ScreenshotService.setShapeOption(
                  "shapeStyle", modelData.value
                )
              }
            }
          }

          Row {
            visible: root.shapeKindValue === "polygon"
            spacing: Theme.spaceXS

            Repeater {
              model: [
                { label: "−", delta: -1 },
                { label: "+", delta: 1 }
              ]

              delegate: Rectangle {
                required property var modelData
                width: Theme.spaceXL
                height: Theme.spaceXL
                radius: Theme.hoverRadius
                color: sideCountMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

                Text {
                  anchors.fill: parent
                  text: modelData.label
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeMedium
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                  id: sideCountMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: ScreenshotService.setShapeOption(
                    "polygonSides", root.polygonSidesValue + modelData.delta
                  )
                }
              }
            }

            Text {
              height: Theme.spaceXL
              text: qsTr("%1 sides").arg(root.polygonSidesValue)
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              verticalAlignment: Text.AlignVCenter
            }
          }
        }

        Row {
          visible: root.showEraserOptions
          spacing: Theme.spaceXS

          Repeater {
            model: [
              { label: qsTr("Item"), value: "item" },
              { label: qsTr("Stroke"), value: "annotation" },
              { label: qsTr("Pixels"), value: "pixels" }
            ]

            delegate: Rectangle {
              required property var modelData
              width: eraserModeText.implicitWidth + Theme.spaceS * 2
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: ScreenshotService.eraserMode === modelData.value
                ? Theme.withAlpha(Theme.primary, 0.2)
                : eraserModeMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

              Text {
                id: eraserModeText
                anchors.centerIn: parent
                text: modelData.label
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
              }

              MouseArea {
                id: eraserModeMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: ScreenshotService.setEraserMode(modelData.value)
              }
            }
          }
        }

        Rectangle {
          visible: ScreenshotService.phase === "annotate"
            && ScreenshotService.annotationTool === "select"
          width: Theme.spaceXL + Theme.spaceS
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: root.annotationListOpen
            ? Theme.withAlpha(Theme.primary, 0.2)
            : objectListMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          DmsIcon {
            anchors.centerIn: parent
            name: "format_list_bulleted"
            size: Theme.iconSizeSmall
            color: Theme.surfaceText
          }

          Text {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: ScreenshotService.selectedAnnotationIndexes.length
            color: Theme.primary
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeSmall
            visible: ScreenshotService.selectedAnnotationIndexes.length > 0
          }

          MouseArea {
            id: objectListMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.annotationListOpen = !root.annotationListOpen
          }
        }

        Rectangle {
          visible: ScreenshotService.phase === "annotate"
          width: Theme.spaceXL + Theme.spaceS
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: colorPickerMouse.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          DmsIcon {
            anchors.centerIn: parent
            name: "palette"
            size: Theme.iconSizeSmall
            color: Theme.surfaceText
          }

          Rectangle {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: Theme.spaceS
            height: Theme.spaceS
            radius: Theme.pillRadius
            color: ScreenshotService.annotationColorTarget
            border.width: 1
            border.color: Theme.surfaceText
          }

          MouseArea {
            id: colorPickerMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
              root.setPickerColor(ScreenshotService.annotationColorTarget)
              root.colorPickerOpen = true
            }
          }

          Rectangle {
            visible: colorPickerMouse.containsMouse
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: Theme.spaceXS
            width: colorPickerTooltip.implicitWidth + Theme.spaceM
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: Theme.withAlpha(
              Theme.surfaceContainer, SettingsData.popupTransparency
            )
            z: 10

            Text {
              id: colorPickerTooltip
              anchors.centerIn: parent
              text: qsTr("Choose color")
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }
          }
        }

        Row {
          visible: ScreenshotService.phase === "annotate"
          spacing: Theme.spaceXS

          Rectangle {
            width: Theme.spaceXL
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: sizeDownMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"
            Text {
              anchors.fill: parent
              text: "−"
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeMedium
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }
            MouseArea {
              id: sizeDownMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: ScreenshotService.setAnnotationWidth(
                (ScreenshotService.annotationTool === "select"
                  && ScreenshotService.activeAnnotationIndex >= 0
                  ? ScreenshotService.annotations[
                    ScreenshotService.activeAnnotationIndex
                  ].width || 3
                  : ScreenshotService.annotationWidth) - 1
              )
            }
          }

          Text {
            width: Theme.spaceL
            height: Theme.spaceXL
            text: Math.round(
              ScreenshotService.annotationTool === "select"
                && ScreenshotService.activeAnnotationIndex >= 0
                ? ScreenshotService.annotations[
                  ScreenshotService.activeAnnotationIndex
                ].width || 3
                : ScreenshotService.annotationWidth
            )
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          Rectangle {
            width: Theme.spaceXL
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: sizeUpMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"
            Text {
              anchors.fill: parent
              text: "+"
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeMedium
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }
            MouseArea {
              id: sizeUpMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: ScreenshotService.setAnnotationWidth(
                (ScreenshotService.annotationTool === "select"
                  && ScreenshotService.activeAnnotationIndex >= 0
                  ? ScreenshotService.annotations[
                    ScreenshotService.activeAnnotationIndex
                  ].width || 3
                  : ScreenshotService.annotationWidth) + 1
              )
            }
          }
        }

        Rectangle {
          visible: ScreenshotService.phase === "select"
          width: Theme.spaceXL * 2
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: editMouse.containsMouse
            ? Theme.withAlpha(Theme.primary, 0.2) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Edit")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: editMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.editCaptureFrame()
          }
        }

        Rectangle {
          visible: ScreenshotService.phase === "annotate"
          width: Theme.spaceXL * 2
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: undoMouse.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Undo")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: undoMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.undoAnnotation()
          }
        }

          Rectangle {
            visible: ScreenshotService.phase === "annotate"
            width: Theme.spaceXL * 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: redoMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: qsTr("Redo")
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: redoMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: ScreenshotService.redoAnnotation()
            }
          }

          Rectangle {
            visible: ScreenshotService.phase === "annotate"
              && ScreenshotService.activeAnnotationIndex >= 0
            width: Theme.spaceXL * 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: deleteMouse.containsMouse
              ? Theme.withAlpha(Theme.error, 0.18) : "transparent"

            Text {
              anchors.fill: parent
              text: qsTr("Delete")
              color: Theme.error
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: deleteMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: ScreenshotService.deleteSelectedAnnotation()
            }
          }

        Rectangle {
          visible: ScreenshotService.phase === "select"
            || (ScreenshotService.phase === "annotate"
              && !ScreenshotService.liveAnnotationActive)
          width: Theme.spaceXL * 2
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: copyMouse.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Copy")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: copyMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.copyCaptureFrame()
          }
        }

        Rectangle {
          visible: ScreenshotService.phase === "select"
            || (ScreenshotService.phase === "annotate"
              && !ScreenshotService.liveAnnotationActive)
          width: Theme.spaceXL * 3
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: copyTextMouse.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Copy text")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: copyTextMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.copyCaptureText()
          }
        }

        Rectangle {
          visible: ScreenshotService.phase === "select"
            || (ScreenshotService.phase === "annotate"
              && !ScreenshotService.liveAnnotationActive)
          width: Theme.spaceXL * 4
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: ScreenshotService.screenshotOcrTextLayerVisible
            ? Theme.withAlpha(Theme.primary, 0.2)
            : selectTextMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Select text")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: selectTextMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
              if (root.ensureCaptureFrame())
                ScreenshotService.toggleScreenshotOcrTextLayer()
            }
          }
        }

        Rectangle {
          visible: ScreenshotService.liveAnnotationActive
          width: Theme.spaceXL * 3
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: ScreenshotService.presenterMode === "laser"
            ? Theme.withAlpha(Theme.primary, 0.2)
            : presenterLaserMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Laser")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: presenterLaserMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.togglePresenterMode("laser")
          }
        }

        Rectangle {
          visible: ScreenshotService.liveAnnotationActive
          width: Theme.spaceXL * 3
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: ScreenshotService.presenterMode === "spotlight"
            ? Theme.withAlpha(Theme.primary, 0.2)
            : presenterSpotlightMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Spotlight")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: presenterSpotlightMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.togglePresenterMode("spotlight")
          }
        }

        Rectangle {
          visible: ScreenshotService.liveAnnotationActive
          width: Theme.spaceXL * 3
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: ScreenshotService.freezeFrame
            ? Theme.withAlpha(Theme.primary, 0.2)
            : presenterFreezeMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: ScreenshotService.freezeFrame
              ? qsTr("Unfreeze") : qsTr("Freeze")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: presenterFreezeMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.toggleFreezeFrame()
          }
        }

        Rectangle {
          visible: ScreenshotService.liveAnnotationActive
          width: Theme.spaceXL * 4
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: ScreenshotService.includeLiveAnnotationUiInScreenshot
            ? Theme.withAlpha(Theme.primary, 0.2)
            : includeUiMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Include UI")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: includeUiMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.includeLiveAnnotationUiInScreenshot =
              !ScreenshotService.includeLiveAnnotationUiInScreenshot
          }
        }

        Rectangle {
          visible: ScreenshotService.liveAnnotationActive
          width: Theme.spaceXL * 4
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: passThroughMouse.containsMouse
            ? Theme.withAlpha(Theme.primary, 0.22) : Theme.primary

          Text {
            anchors.fill: parent
            text: ScreenshotService.passthroughEnabled
              ? qsTr("Resume")
              : qsTr("Pass-through")
            color: Theme.primaryText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: passThroughMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.togglePassthrough()
          }
        }

        Rectangle {
          width: Theme.spaceXL * 2
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: saveMouse.containsMouse
            ? Theme.withAlpha(Theme.primary, 0.22) : Theme.primary
          opacity: 1

          Text {
            anchors.fill: parent
            text: ScreenshotService.liveAnnotationActive
              || ScreenshotService.activeCaptureMode === "display"
              ? qsTr("Capture") : qsTr("Save")
            color: Theme.primaryText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: saveMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.liveAnnotationActive
              ? ScreenshotService.requestLiveScreenshot()
              : root.saveCaptureFrame(false)
          }
        }

          Rectangle {
            visible: ScreenshotService.phase === "select"
            width: Theme.spaceXL * 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: saveAsMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: qsTr("Save as")
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: saveAsMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: {
                if (root.ensureCaptureFrame())
                  saveDialog.open()
              }
            }
          }

          Rectangle {
            visible: ScreenshotService.phase === "annotate"
              && !ScreenshotService.liveAnnotationActive
            width: Theme.spaceXL * 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: saveAsAnnotateMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: qsTr("Save as")
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: saveAsAnnotateMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: saveDialog.open()
            }
          }

        Rectangle {
          width: Theme.spaceXL * 2
          height: Theme.spaceXL
          radius: Theme.hoverRadius
          color: cancelMouse.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

          Text {
            anchors.fill: parent
            text: qsTr("Cancel")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }

          MouseArea {
            id: cancelMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: ScreenshotService.cancel()
          }
        }
      }
    }

    Rectangle {
      id: toolbarMessageTooltip
      parent: hudLayer
      visible: root.toolbarMessageTooltipOpen
        && root.toolbarShown
        && ScreenshotService.phase === "annotate"
      x: Math.max(
        Theme.spaceS,
        Math.min(
          overlay.width - width - Theme.spaceS,
          toolbar.x + toolbarRow.x + toolbarMessageText.x
        )
      )
      y: Math.max(Theme.spaceS, toolbar.y - height - Theme.spaceXS)
      width: toolbarMessageTooltipText.width + Theme.spaceM * 2
      height: toolbarMessageTooltipText.implicitHeight + Theme.spaceS * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)
      z: 10

      Text {
        id: toolbarMessageTooltipText
        x: Theme.spaceS
        y: Theme.spaceS
        width: Math.max(
          1, Math.min(
            overlay.width - Theme.spaceM * 2, Theme.spaceXL * 16
          )
        )
        height: implicitHeight
        text: toolbarMessageText.text
        color: Theme.surfaceText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
      }

      MouseArea {
        id: toolbarMessageTooltipMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: toolbarMessageTooltipHideTimer.stop()
        onExited: toolbarMessageTooltipHideTimer.restart()
      }
    }

    Timer {
      id: toolbarMessageTooltipHideTimer
      interval: 250
      repeat: false
      onTriggered: {
        if (!toolbarMessageMouse.containsMouse
            && !toolbarMessageTooltipMouse.containsMouse)
          root.toolbarMessageTooltipOpen = false
      }
    }

    Rectangle {
      id: colorPickerPanel
      parent: hudLayer
      visible: root.colorPickerOpen
        && root.toolbarShown
        && ScreenshotService.phase === "annotate"
        && root.selectingThisScreen
      width: Math.min(Theme.spaceXL * 11, root.width - Theme.spaceM * 2)
      height: Theme.spaceXL * 11
      x: Math.max(
        Theme.spaceM,
        Math.min(
          root.width - width - Theme.spaceM,
          toolbar.x + (toolbar.width - width) / 2
        )
      )
      y: Math.max(Theme.spaceM, toolbar.y - height - Theme.spaceXS)
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)
      z: 10

      Column {
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS

        Row {
          width: parent.width
          height: Theme.spaceXL
          spacing: Theme.spaceS

          Text {
            width: parent.width - Theme.spaceXL - parent.spacing
            height: parent.height
            text: qsTr("Choose annotation color")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
          }

          Rectangle {
            width: Theme.spaceXL
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: root.pickerColor
            border.width: 1
            border.color: Theme.surfaceText
          }
        }

        Text {
          width: parent.width
          height: Theme.spaceM
          text: ScreenshotService.annotationTool === "select"
              && ScreenshotService.activeAnnotationIndex >= 0
            ? ScreenshotService.selectedAnnotationIndexes.length > 1
              ? qsTr("Applies only to the active object (%1 selected)")
                .arg(ScreenshotService.selectedAnnotationIndexes.length)
              : qsTr("Applies to the selected object")
            : ScreenshotService.currentAnnotation
                && ScreenshotService.currentAnnotation.tool === "text"
              ? qsTr("Applies to the text being edited")
              : qsTr("Sets the color for future annotations")
          color: Theme.surfaceVariantText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          verticalAlignment: Text.AlignVCenter
          elide: Text.ElideRight
        }

        Rectangle {
          id: pickerSquare
          width: parent.width
          height: Theme.spaceXL * 4
          radius: Theme.hoverRadius
          color: root.colorForHsv(root.pickerHue, 1, 1, 1)
          clip: true

          Canvas {
            id: pickerSquareCanvas
            anchors.fill: parent

            onPaint: {
              const context = getContext("2d")
              context.clearRect(0, 0, width, height)
              const saturationGradient = context.createLinearGradient(
                0, 0, width, 0
              )
              saturationGradient.addColorStop(0, Qt.rgba(1, 1, 1, 1))
              saturationGradient.addColorStop(1, Qt.rgba(1, 1, 1, 0))
              context.fillStyle = saturationGradient
              context.fillRect(0, 0, width, height)
              const valueGradient = context.createLinearGradient(
                0, 0, 0, height
              )
              valueGradient.addColorStop(0, Qt.rgba(0, 0, 0, 0))
              valueGradient.addColorStop(1, Qt.rgba(0, 0, 0, 1))
              context.fillStyle = valueGradient
              context.fillRect(0, 0, width, height)
            }
          }

          MouseArea {
            anchors.fill: parent
            onPressed: function(mouse) {
              root.setPickerSaturationValue(
                mouse.x, mouse.y, width, height
              )
            }
            onPositionChanged: function(mouse) {
              if (pressed)
                root.setPickerSaturationValue(
                  mouse.x, mouse.y, width, height
                )
            }
          }

          Rectangle {
            width: Theme.spaceM
            height: Theme.spaceM
            x: Math.max(
              0,
              Math.min(
                pickerSquare.width - width,
                root.pickerSaturation * pickerSquare.width - width / 2
              )
            )
            y: Math.max(
              0,
              Math.min(
                pickerSquare.height - height,
                (1 - root.pickerValue) * pickerSquare.height - height / 2
              )
            )
            radius: Theme.pillRadius
            color: "transparent"
            border.width: 2
            border.color: Theme.surfaceText
            z: 2
          }
        }

        Rectangle {
          id: pickerHueTrack
          width: parent.width
          height: Theme.spaceM
          radius: Theme.hoverRadius
          gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.hsla(0, 1, 0.5, 1) }
            GradientStop { position: 0.17; color: Qt.hsla(0.17, 1, 0.5, 1) }
            GradientStop { position: 0.33; color: Qt.hsla(0.33, 1, 0.5, 1) }
            GradientStop { position: 0.5; color: Qt.hsla(0.5, 1, 0.5, 1) }
            GradientStop { position: 0.67; color: Qt.hsla(0.67, 1, 0.5, 1) }
            GradientStop { position: 0.83; color: Qt.hsla(0.83, 1, 0.5, 1) }
            GradientStop { position: 1; color: Qt.hsla(1, 1, 0.5, 1) }
          }

          MouseArea {
            anchors.fill: parent
            onPressed: function(mouse) {
              root.setPickerHue(mouse.x / width)
            }
            onPositionChanged: function(mouse) {
              if (pressed)
                root.setPickerHue(mouse.x / width)
            }
          }

          Rectangle {
            width: Theme.spaceXS
            height: parent.height + Theme.spaceXS
            x: Math.max(
              0,
              Math.min(parent.width - width, root.pickerHue * parent.width - width / 2)
            )
            anchors.verticalCenter: parent.verticalCenter
            color: "transparent"
            border.width: 1
            border.color: Theme.surfaceText
            z: 2
          }
        }

        Rectangle {
          id: pickerAlphaTrack
          width: parent.width
          height: Theme.spaceM
          radius: Theme.hoverRadius
          color: Theme.surfaceContainerHigh

          Canvas {
            id: pickerAlphaCanvas
            anchors.fill: parent

            onPaint: {
              const context = getContext("2d")
              context.clearRect(0, 0, width, height)
              const alphaGradient = context.createLinearGradient(
                0, 0, width, 0
              )
              alphaGradient.addColorStop(
                0,
                Qt.rgba(
                  root.pickerColor.r, root.pickerColor.g,
                  root.pickerColor.b, 0
                )
              )
              alphaGradient.addColorStop(
                1,
                Qt.rgba(
                  root.pickerColor.r, root.pickerColor.g,
                  root.pickerColor.b, 1
                )
              )
              context.fillStyle = alphaGradient
              context.fillRect(0, 0, width, height)
            }
          }

          MouseArea {
            anchors.fill: parent
            onPressed: function(mouse) {
              root.pickerAlpha = Math.max(0, Math.min(1, mouse.x / width))
              root.updatePickerColor()
            }
            onPositionChanged: function(mouse) {
              if (pressed) {
                root.pickerAlpha = Math.max(
                  0, Math.min(1, mouse.x / width)
                )
                root.updatePickerColor()
              }
            }
          }
        }

        Row {
          width: parent.width
          height: Theme.spaceXL
          spacing: Theme.spaceS

          Text {
            width: Theme.spaceXL * 2
            height: parent.height
            text: qsTr("HEX")
            color: Theme.surfaceVariantText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            verticalAlignment: Text.AlignVCenter
          }

          Rectangle {
            width: parent.width - Theme.spaceXL * 2 - parent.spacing
            height: parent.height
            radius: Theme.hoverRadius
            color: Theme.surfaceContainerHigh
            border.width: colorHexInput.activeFocus ? 1 : 0
            border.color: Theme.primary

            TextInput {
              id: colorHexInput
              anchors.fill: parent
              anchors.margins: Theme.spaceS
              color: Theme.surfaceText
              selectionColor: Theme.withAlpha(Theme.primary, 0.35)
              selectedTextColor: Theme.surfaceText
              font.family: Theme.monoFontFamily
              font.pixelSize: Theme.fontSizeSmall
              verticalAlignment: TextInput.AlignVCenter
              selectByMouse: true
              inputMethodHints: Qt.ImhNoPredictiveText
              onTextEdited: root.pickerHexText = text
              onEditingFinished: root.updatePickerFromHex()
              Keys.priority: Keys.BeforeItem
              Keys.onPressed: function(event) {
                root.handlePickerKey(event)
              }
            }
          }
        }

        Item {
          width: parent.width
          height: Theme.spaceXL

          Row {
            anchors.right: parent.right
            height: parent.height
            spacing: Theme.spaceS

            Rectangle {
              width: Theme.spaceXL * 2
              height: parent.height
              radius: Theme.hoverRadius
              color: Theme.withAlpha(
                Theme.surfaceText,
                cancelColorPickerMouse.containsMouse ? 0.2 : 0.12
              )

              Text {
                anchors.fill: parent
                text: qsTr("Cancel")
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
              }

              MouseArea {
                id: cancelColorPickerMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.closeColorPicker()
              }
            }

            Rectangle {
              width: Theme.spaceXL * 2
              height: parent.height
              radius: Theme.hoverRadius
              color: Theme.withAlpha(
                Theme.primary,
                applyColorPickerMouse.containsMouse ? 0.36 : 0.24
              )

              Text {
                anchors.fill: parent
                text: qsTr("Apply")
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
              }

              MouseArea {
                id: applyColorPickerMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.applyPickerColor()
              }
            }
          }
        }
      }
    }

    Keys.priority: Keys.BeforeItem
    Keys.onPressed: function(event) {
      if (root.isLiveScreenshotShortcut(event)) {
        ScreenshotService.start()
        event.accepted = true
        return
      }
      const isScreenshotSaveShortcut = event.key === Qt.Key_S
        && (event.modifiers & Qt.ControlModifier) !== 0
        && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
      const isPixelColorCopyShortcut = event.key === Qt.Key_C
        && (event.modifiers & Qt.ControlModifier) !== 0
        && (event.modifiers & Qt.ShiftModifier) !== 0
        && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
      if (root.colorPickerOpen) {
        if (root.handlePickerKey(event))
          return
        if (colorHexInput.activeFocus && !isScreenshotSaveShortcut)
          return
      }
      if (annotationTextInput.activeFocus
          && event.key !== Qt.Key_Escape
          && event.key !== Qt.Key_Return
          && event.key !== Qt.Key_Enter
          && !(event.key === Qt.Key_C
            && (event.modifiers & Qt.ControlModifier) !== 0)
          && !isScreenshotSaveShortcut)
        return
      if (annotationTextInput.activeFocus
          && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter))
        return
      if (event.key === Qt.Key_Escape) {
        if (ScreenshotService.screenshotOcrTextLayerVisible)
          ScreenshotService.toggleScreenshotOcrTextLayer()
        else if (ScreenshotService.currentAnnotation)
          ScreenshotService.cancelCurrentAnnotation()
        else if (root.annotationListOpen)
          root.annotationListOpen = false
        else
          ScreenshotService.cancel()
        event.accepted = true
      } else if (event.key === Qt.Key_Space
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate"
            || ScreenshotService.phase === "error")) {
        if (!event.isAutoRepeat) {
          root.toolbarShown = !root.toolbarShown
          root.toolbarMessageTooltipOpen = false
          if (!root.toolbarShown) {
            root.annotationListOpen = false
            root.colorPickerOpen = false
            colorHexInput.focus = false
          }
        }
        event.accepted = true
      } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
        if (ScreenshotService.currentAnnotation
            && ScreenshotService.currentAnnotation.tool === "text")
          ScreenshotService.commitTextAnnotation()
        else if (ScreenshotService.currentAnnotation)
          event.accepted = true
        else if (ScreenshotService.phase === "select")
          root.editCaptureFrame()
        else
          ScreenshotService.confirm()
        event.accepted = true
      } else if ((event.modifiers & Qt.ControlModifier) !== 0
          && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
          && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)) {
        root.zoomCanvasBy(1.25)
        event.accepted = true
      } else if ((event.modifiers & Qt.ControlModifier) !== 0
          && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
          && event.key === Qt.Key_Minus) {
        root.zoomCanvasBy(0.8)
        event.accepted = true
      } else if ((event.modifiers & Qt.ControlModifier) !== 0
          && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
          && event.key === Qt.Key_0) {
        root.resetCanvasZoom()
        event.accepted = true
      } else if (isPixelColorCopyShortcut
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate")) {
        if (magnifier.visible) {
          ScreenshotService.copyPixelColorAt(
            magnifier.samplePixelX, magnifier.samplePixelY
          )
        }
        event.accepted = true
      } else if (event.key === Qt.Key_C
          && (event.modifiers & Qt.ControlModifier) !== 0
          && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
          && ScreenshotService.screenshotOcrTextLayerVisible
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate")) {
        ScreenshotService.copySelectedScreenshotOcrText()
        event.accepted = true
      } else if (event.key === Qt.Key_C
          && (event.modifiers & Qt.ControlModifier) !== 0
          && (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) === 0
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate")) {
        root.copyCaptureFrame()
        event.accepted = true
      } else if (isScreenshotSaveShortcut
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate")) {
        root.saveCaptureFrame(
          (event.modifiers & Qt.ShiftModifier) !== 0
        )
        event.accepted = true
      } else if (event.key === Qt.Key_C
          && (ScreenshotService.phase === "select"
            || ScreenshotService.phase === "annotate")
          && (event.modifiers
            & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
        ScreenshotService.magnifierEnabled =
          !ScreenshotService.magnifierEnabled
        event.accepted = true
      } else if ((event.modifiers & Qt.ControlModifier) !== 0
          && (event.key === Qt.Key_Y
            || ((event.modifiers & Qt.ShiftModifier) !== 0
              && event.key === Qt.Key_Z))) {
        ScreenshotService.redoAnnotation()
        event.accepted = true
      } else if ((event.modifiers & Qt.ControlModifier) !== 0
          && event.key === Qt.Key_Z) {
        ScreenshotService.undoAnnotation()
        event.accepted = true
      } else if (event.key === Qt.Key_Delete
          || event.key === Qt.Key_Backspace) {
        ScreenshotService.deleteSelectedAnnotation()
        event.accepted = true
      } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right
          || event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
        const step = (event.modifiers & Qt.ControlModifier) !== 0 ? 10 : 1
        const dx = event.key === Qt.Key_Left ? -step
          : event.key === Qt.Key_Right ? step : 0
        const dy = event.key === Qt.Key_Up ? -step
          : event.key === Qt.Key_Down ? step : 0
        if (ScreenshotService.phase === "select") {
          ScreenshotService.nudgeSelection(
            dx, dy, (event.modifiers & Qt.ShiftModifier) !== 0
          )
        } else if (ScreenshotService.phase === "annotate") {
          ScreenshotService.nudgeSelectedAnnotation(dx, dy)
        }
        event.accepted = true
      }
    }

    Connections {
      target: ScreenshotService
      function onLiveScreenshotSourceRequested() {
        if (root.liveThisScreen)
          root.captureLiveScreenshotSource()
      }
      function onLiveScreenshotSourceFrameReady(screenName) {
        if (root.liveSourceCaptureScheduled
            && root.liveSourceCaptureStage === 3
            && String(screenName) === String(root.targetScreen.name)) {
          liveSourceCaptureDelay.stop()
          root.liveSourceCaptureScheduled = false
          root.liveSourceCaptureStage = 0
          liveSourceCaptureDelay.interval = 100
        }
      }
      function onPhaseChanged() {
        root.syncInputPassthrough()
        if (ScreenshotService.phase !== "annotate") {
          root.annotationListOpen = false
          root.colorPickerOpen = false
          colorHexInput.focus = false
        }
        if (ScreenshotService.phase === "preparing") {
          root.toolbarShown = true
          root.magnifierTextureCaptured = false
        }
      }
      function onScreenshotSessionSuspended() {
        if (!root.selectingThisScreen
            && !(ScreenshotService.selectedScreen === null
              && root.showToolbar))
          return
        const states = root.suspendedScreenshotUiStates.slice()
        states.push({
          screenName: String(root.targetScreen.name),
          canvasZoom: root.canvasZoom,
          canvasPanX: root.canvasPanX,
          canvasPanY: root.canvasPanY,
          zoomSnapshotActive: root.zoomSnapshotActive,
          toolbarShown: root.toolbarShown,
          annotationListOpen: root.annotationListOpen,
          toolbarMessageTooltipOpen: root.toolbarMessageTooltipOpen,
          colorPickerOpen: root.colorPickerOpen,
          pickerHue: root.pickerHue,
          pickerSaturation: root.pickerSaturation,
          pickerValue: root.pickerValue,
          pickerAlpha: root.pickerAlpha,
          pickerColor: root.pickerColor,
          pickerHexText: root.pickerHexText,
          colorHexInputText: colorHexInput.text
        })
        root.suspendedScreenshotUiStates = states
        root.cancelZoomSnapshotCapture()
        root.zoomSnapshotActive = false
        root.canvasZoom = 1
        root.canvasPanX = 0
        root.canvasPanY = 0
        root.toolbarShown = true
        root.annotationListOpen = false
        root.colorPickerOpen = false
        root.syncCanvasZoom()
      }
      function onNestedScreenshotFrameRequested(screenName, outputPath) {
        if (String(root.targetScreen.name) === String(screenName))
          root.captureNestedScreenshotFrame(outputPath)
      }
      function onScreenshotSessionResumed() {
        const states = root.suspendedScreenshotUiStates.slice()
        if (states.length === 0)
          return
        const state = states[states.length - 1]
        if (state.screenName !== String(root.targetScreen.name))
          return
        states.pop()
        root.suspendedScreenshotUiStates = states
        root.canvasZoom = state.canvasZoom
        root.canvasPanX = state.canvasPanX
        root.canvasPanY = state.canvasPanY
        root.zoomSnapshotActive = state.zoomSnapshotActive
        root.toolbarShown = state.toolbarShown
        root.annotationListOpen = state.annotationListOpen
        root.toolbarMessageTooltipOpen =
          state.toolbarMessageTooltipOpen
        root.colorPickerOpen = state.colorPickerOpen
        root.pickerHue = state.pickerHue
        root.pickerSaturation = state.pickerSaturation
        root.pickerValue = state.pickerValue
        root.pickerAlpha = state.pickerAlpha
        root.pickerColor = state.pickerColor
        root.pickerHexText = state.pickerHexText
        colorHexInput.text = state.colorHexInputText
        root.magnifierTextureCaptured = false
        root.syncCanvasZoom()
        Qt.callLater(function() {
          root.captureMagnifierTexture()
          root.capturePixelSampleSource()
        })
      }
      function onPixelColorSampled() {
        root.schedulePixelSample()
      }
      function onLiveAnnotationActiveChanged() {
        root.syncInputPassthrough()
        if (ScreenshotService.liveAnnotationActive) {
          const hadSuspendedLiveUi =
            root.suspendedLiveOverlayUiState !== null
          root.savedLiveCanvasZoom = root.canvasZoom
          root.savedLiveCanvasPanX = root.canvasPanX
          root.savedLiveCanvasPanY = root.canvasPanY
          root.hasSavedLiveCanvasZoom = true
          root.cancelZoomSnapshotCapture()
          root.zoomSnapshotActive = false
          root.canvasZoom = 1
          root.canvasPanX = 0
          root.canvasPanY = 0
          if (root.liveThisScreen && root.savedLiveCanvasZoom > 1
              && !ScreenshotService.freezeFrame)
            root.setCanvasZoom(root.savedLiveCanvasZoom)
          root.restoreSuspendedLiveOverlayUiState()
          if (!hadSuspendedLiveUi) {
            root.pointerX = 0
            root.pointerY = 0
            root.pointerInside = false
            root.updatePointerFromHover()
          }
        } else {
          root.cancelZoomSnapshotCapture()
          root.zoomSnapshotActive = false
          if (root.hasSavedLiveCanvasZoom) {
            root.canvasZoom = root.savedLiveCanvasZoom
            root.canvasPanX = root.savedLiveCanvasPanX
            root.canvasPanY = root.savedLiveCanvasPanY
            root.clampCanvasPan()
          }
          root.hasSavedLiveCanvasZoom = false
          root.pointerX = 0
          root.pointerY = 0
          root.pointerInside = false
          root.updatePointerFromHover()
        }
        if (root.liveThisScreen || root.selectingThisScreen)
          root.syncCanvasZoom()
      }
      function onSelectedScreenChanged() {
        if (root.selectingThisScreen)
          root.syncCanvasZoom()
      }
      function onPassthroughEnabledChanged() {
        root.syncInputPassthrough()
      }
      function onFreezeFrameChanged() {
        if (ScreenshotService.liveAnnotationActive
            && ScreenshotService.freezeFrame
            && !root.zoomSnapshotPending
            && !root.zoomSnapshotActive)
          Qt.callLater(frozenFrame.captureFrame)
        else if (ScreenshotService.liveAnnotationActive
            && !ScreenshotService.freezeFrame
            && root.liveThisScreen
            && root.canvasZoom > 1) {
          const frozenZoom = root.canvasZoom
          root.canvasZoom = 1
          root.canvasPanX = 0
          root.canvasPanY = 0
          root.zoomSnapshotActive = false
          root.syncCanvasZoom()
          root.setCanvasZoom(frozenZoom)
        }
      }
    }

    Connections {
      target: root.nativeInput

      function onWaylandFramePresented() {
        if (!root.zoomSnapshotPending)
          return
        if (root.zoomSnapshotFrameSwapFallback)
          return
        if (root.zoomSnapshotCaptureStage !== 2)
          return
        root.zoomSnapshotCaptureStage = 3
        Qt.callLater(root.captureZoomSnapshotFrame)
      }
    }

    Connections {
      target: root.WlrLayershell

      function onWindowConnected() {
        root.nativeWindow = root.WlrLayershell._backingWindow
        root.syncInputPassthrough()
      }

      function onWindowDestroyed() {
        root.nativeWindow = null
      }
    }

    Connections {
      target: root.nativeWindow

      function onFrameSwapped() {
        if (!root.zoomSnapshotPending
            || !root.zoomSnapshotFrameSwapFallback
            || root.zoomSnapshotCaptureStage !== 2)
          return
        root.zoomSnapshotFrameSwapFallback = false
        root.zoomSnapshotCaptureStage = 3
        Qt.callLater(root.captureZoomSnapshotFrame)
      }
    }

    Timer {
      id: zoomSnapshotTimeout
      interval: 2000
      repeat: false

      onTriggered: {
        if (!root.zoomSnapshotPending)
          return
        root.cancelZoomSnapshotCapture()
        ScreenshotService.message = qsTr(
          "Could not capture a clean zoom frame."
        )
        console.warn("ScreenshotOverlay: zoom snapshot capture timed out")
      }
    }

    Timer {
      id: liveSourceCaptureDelay
      interval: 100
      repeat: false

      onTriggered: {
        if (root.liveSourceCaptureIncludesUi) {
          if (!root.liveThisScreen
              || ScreenshotService.phase !== "annotate") {
            root.liveSourceCaptureScheduled = false
            root.liveSourceCaptureStage = 0
            root.suspendedLiveOverlayUiState = null
            return
          }
          const path = ScreenshotService.createLiveScreenshotSourcePath()
          const sourceSize = root.captureSourceSize
          const captureSize = Qt.size(
            Math.max(1, Math.round(sourceSize.width || root.width)),
            Math.max(1, Math.round(sourceSize.height || root.height))
          )
          if (!overlay.grabToImage(function(result) {
            root.liveSourceCaptureScheduled = false
            root.liveSourceCaptureStage = 0
            if (!result.saveToFile(path)) {
              root.suspendedLiveOverlayUiState = null
              ScreenshotService.failLiveScreenshotSource(path, qsTr(
                "Could not capture the live screenshot source."
              ))
              if (!root.liveSourceCaptureWasFrozen)
                ScreenshotService.freezeFrame = false
              return
            }
            const completed = ScreenshotService.completeLiveScreenshotSource(
              path, String(root.targetScreen.name), true,
              root.liveSourceCaptureWasFrozen
            )
            if (!completed) {
              root.suspendedLiveOverlayUiState = null
              if (!root.liveSourceCaptureWasFrozen)
                ScreenshotService.freezeFrame = false
            }
          }, captureSize)) {
            root.liveSourceCaptureScheduled = false
            root.liveSourceCaptureStage = 0
            root.suspendedLiveOverlayUiState = null
            ScreenshotService.failLiveScreenshotSource(path, qsTr(
              "Could not capture the live screenshot source."
            ))
            if (!root.liveSourceCaptureWasFrozen)
              ScreenshotService.freezeFrame = false
          }
          return
        }

        if (ScreenshotService.phase !== "preparing") {
          root.liveSourceCaptureScheduled = false
          root.liveSourceCaptureStage = 0
          ScreenshotService.failLiveScreenshotSourceCapture("", qsTr(
            "Could not capture a clean screenshot source."
          ))
          return
        }
        if (root.liveSourceCaptureStage === 1) {
          root.liveSourceCaptureStage = 2
          liveSourceCaptureDelay.start()
          return
        }
        if (root.liveSourceCaptureStage === 2) {
          liveSourceCaptureDelay.interval = 1000
          root.liveSourceCaptureStage = 3
          Qt.callLater(frozenFrame.captureFrame)
          liveSourceCaptureDelay.start()
          return
        }
        if (root.liveSourceCaptureStage === 3) {
          const sourceSize = frozenFrame.sourceSize
          if (!frozenFrame.hasContent || sourceSize.width <= 0
              || sourceSize.height <= 0) {
            root.liveSourceCaptureScheduled = false
            root.liveSourceCaptureStage = 0
            ScreenshotService.failLiveScreenshotSourceCapture("", qsTr(
              "Could not capture a clean screenshot source."
            ))
            return
          }
          ScreenshotService.outputReady(
            root.targetScreen, captureViewport, sourceSize, true
          )
          if (!ScreenshotService.liveScreenshotSourceCapturePending)
            return
          root.liveSourceCaptureScheduled = false
          root.liveSourceCaptureStage = 0
          ScreenshotService.failLiveScreenshotSourceCapture("", qsTr(
            "Could not capture a clean screenshot source."
          ))
          return
        }
      }
    }

    Connections {
      target: root
      function onVisibleChanged() {
        root.syncInputPassthrough()
        if (root.visible && ScreenshotService.phase === "preparing")
          Qt.callLater(frozenFrame.captureFrame)
      }
      function onWidthChanged() {
        root.clampCanvasPan()
        root.syncCanvasZoom()
      }
      function onHeightChanged() {
        root.clampCanvasPan()
        root.syncCanvasZoom()
      }
    }
  }

  Component.onCompleted: {
    root.loadNativeInputController()
    if (root.WlrLayershell)
      root.nativeWindow = root.WlrLayershell._backingWindow
    root.syncCanvasZoom()
    Qt.callLater(root.syncInputPassthrough)
  }

  FileDialog {
    id: saveDialog
    title: qsTr("Save screenshot")
    fileMode: FileDialog.SaveFile
    currentFolder: ScreenshotService.urlForPath(
      ScreenshotService.screenshotDirectory + "/"
    )
    currentFile: ScreenshotService.urlForPath(
      ScreenshotService.screenshotDirectory + "/MyQuickshell."
        + root.screenshotFormat
    )
    nameFilters: [
      qsTr("PNG image (*.png)"),
      qsTr("WebP image (*.webp)"),
      qsTr("AVIF image (*.avif)"),
      qsTr("All files (*)")
    ]
    defaultSuffix: root.screenshotFormat
    onAccepted: {
      let path = ScreenshotService.pathFromUrl(selectedFile)
      const selectedFilter = saveDialog.selectedNameFilter
      const selectedFormat = selectedFilter.indexOf("AVIF") >= 0 ? "avif"
        : selectedFilter.indexOf("WebP") >= 0 ? "webp"
        : selectedFilter.indexOf("PNG") >= 0 ? "png" : ""
      if (selectedFormat) {
        path = /\.(png|webp|avif)$/i.test(path)
          ? path.replace(/\.(png|webp|avif)$/i, "." + selectedFormat)
          : path + "." + selectedFormat
      }
      root.saveCaptureFrameAs(path)
    }
  }
}
