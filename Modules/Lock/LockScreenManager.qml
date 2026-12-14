import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Modules.Lock
import qs.Services

Item {
  id: root

  property bool previewVisible: false
  property bool previewCapturePending: false
  property var nativeInput: null
  property bool lockBackgroundCapturePending: false
  property bool lockBackgroundCaptureForLock: false
  property int lockBackgroundCaptureCycle: 0
  property int pendingLockBackgroundScreens: 0
  property string lockBackgroundSourceForCapture: "screen"
  property var lockBackgroundFrames: ({})
  property var completedLockBackgroundCaptures: ({})
  property var previewBackgroundFrames: ({})

  function startLockBackgroundCapture(forLock) {
    root.lockBackgroundCaptureForLock = forLock
    const source = String(SettingsData.lockScreenBackgroundSource || "screen")
    root.lockBackgroundSourceForCapture =
      source === "global" || source === "workspace" || source === "opaque"
        ? source : "screen"
    if (root.lockBackgroundSourceForCapture === "global"
        || root.lockBackgroundSourceForCapture === "workspace")
      WallpaperService.beginLockBackgroundSourceCapture(
        root.lockBackgroundSourceForCapture
      )
    root.lockBackgroundCaptureCycle++
    root.lockBackgroundFrames = ({})
    root.completedLockBackgroundCaptures = ({})
    root.pendingLockBackgroundScreens =
      root.lockBackgroundSourceForCapture === "opaque"
        ? 0 : Quickshell.screens.length
    root.lockBackgroundCapturePending = true
    if (root.pendingLockBackgroundScreens > 0)
      lockBackgroundCaptureTimeout.restart()
    if (root.pendingLockBackgroundScreens === 0)
      root.finishLockBackgroundCapture()
  }

  function beginLockBackgroundCapture() {
    if (!LockScreenService.activationPending)
      return
    if (root.lockBackgroundCapturePending) {
      root.previewVisible = false
      root.previewCapturePending = false
      root.previewBackgroundFrames = ({})
      root.lockBackgroundCaptureForLock = true
      return
    }
    root.closePreview()
    root.startLockBackgroundCapture(true)
  }

  function beginPreviewBackgroundCapture() {
    root.previewCapturePending = true
    root.startLockBackgroundCapture(false)
  }

  function closePreview() {
    root.previewVisible = false
    root.previewCapturePending = false
    root.previewBackgroundFrames = ({})
    if (root.lockBackgroundCapturePending
        && !root.lockBackgroundCaptureForLock) {
      root.lockBackgroundCapturePending = false
      root.lockBackgroundCaptureCycle++
      root.pendingLockBackgroundScreens = 0
      root.lockBackgroundFrames = ({})
      root.completedLockBackgroundCaptures = ({})
      root.lockBackgroundCaptureForLock = false
      lockBackgroundCaptureTimeout.stop()
      WallpaperService.endLockBackgroundSourceCapture()
    }
    if (!root.lockBackgroundCapturePending)
      root.lockBackgroundFrames = ({})
  }

  function finishLockBackgroundCapture() {
    if (!root.lockBackgroundCapturePending)
      return
    const frames = root.lockBackgroundFrames
    const forLock = root.lockBackgroundCaptureForLock
    root.lockBackgroundCapturePending = false
    lockBackgroundCaptureTimeout.stop()
    root.lockBackgroundCaptureForLock = false
    if (forLock) {
      LockScreenService.activateWithBackgroundFrames(frames)
      WallpaperService.endLockBackgroundSourceCapture()
      return
    }
    root.previewCapturePending = false
    root.previewBackgroundFrames = frames
    if (!LockScreenService.active && !LockScreenService.activationPending)
      root.previewVisible = true
    WallpaperService.endLockBackgroundSourceCapture()
  }

  function completeLockBackgroundCapture(screenName, cycle, result) {
    if (!root.lockBackgroundCapturePending
        || cycle !== root.lockBackgroundCaptureCycle
        || root.completedLockBackgroundCaptures[screenName])
      return

    const completed = Object.assign(
      {}, root.completedLockBackgroundCaptures
    )
    completed[screenName] = true
    root.completedLockBackgroundCaptures = completed

    if (result && result.url) {
      const frames = Object.assign({}, root.lockBackgroundFrames)
      frames[screenName] = result
      root.lockBackgroundFrames = frames
    } else {
      console.warn("LockScreenManager: could not capture lock background for",
        screenName)
    }

    root.pendingLockBackgroundScreens = Math.max(
      0, root.pendingLockBackgroundScreens - 1
    )
    if (root.pendingLockBackgroundScreens === 0)
      root.finishLockBackgroundCapture()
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
      console.warn("LockScreenManager: preview input passthrough unavailable", error)
      return false
    }
    return !!root.nativeInput
  }

  function syncPreviewInput(window, enabled) {
    if (!window)
      return
    if (!root.loadNativeInputController())
      return
    if (!root.nativeInput.setTransparentForInput(window, enabled)) {
      console.warn("LockScreenManager: failed to update preview input passthrough")
      if (enabled)
        root.closePreview()
    }
  }

  IpcHandler {
    target: "lock"

    function activate(): string {
      root.closePreview()
      LockScreenService.activate()
      return "MyQuickshell session lock activated"
    }

    function isSecure(): bool {
      return sessionLock.secure
    }

    function togglePreview(): string {
      if (LockScreenService.active || LockScreenService.activationPending)
        return "Cannot preview while the session is locked"
      if (root.previewVisible || root.previewCapturePending) {
        root.closePreview()
        return "Lock screen preview hidden"
      }
      if (!root.loadNativeInputController())
        return "Cannot show preview: native input passthrough is unavailable"
      root.beginPreviewBackgroundCapture()
      return "Lock screen preview capture started; session is not locked"
    }
  }

  Connections {
    target: LockScreenService

    function onLockBackgroundCaptureRequested() {
      root.beginLockBackgroundCapture()
    }

    function onActiveChanged() {
      if (LockScreenService.active)
        root.closePreview()
    }
  }

  Timer {
    id: lockBackgroundCaptureTimeout
    interval: root.lockBackgroundSourceForCapture === "screen" ? 1200 : 3500
    repeat: false
    onTriggered: {
      if (root.pendingLockBackgroundScreens > 0) {
        console.warn("LockScreenManager: lock background capture timed out; "
          + "using an opaque background on displays without a frame")
      }
      root.finishLockBackgroundCapture()
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: PanelWindow {
      id: lockBackgroundCaptureWindow
      required property var modelData
      property int requestedCaptureCycle: -1
      readonly property var wallpaperStackContent:
        WallpaperService.wallpaperStackContentForScreen(modelData)

      function requestFrameCapture(item) {
        const cycle = root.lockBackgroundCaptureCycle
        if (!root.lockBackgroundCapturePending || !item
            || requestedCaptureCycle === cycle)
          return
        if ((root.lockBackgroundSourceForCapture === "global"
            || root.lockBackgroundSourceForCapture === "workspace")
            && (!item.ready || item.width <= 0 || item.height <= 0))
          return

        const screenName = String(modelData.name)
        requestedCaptureCycle = cycle
        Qt.callLater(function() {
          if (!root.lockBackgroundCapturePending
              || cycle !== root.lockBackgroundCaptureCycle)
            return
          const requested = item.grabToImage(result => {
            root.completeLockBackgroundCapture(screenName, cycle, result)
          })
          if (!requested)
            root.completeLockBackgroundCapture(screenName, cycle, null)
        })
      }

      onWallpaperStackContentChanged: {
        const content = wallpaperStackContent
        if (content && root.lockBackgroundCapturePending
            && content.ready) {
          Qt.callLater(function() {
            lockBackgroundCaptureWindow.requestFrameCapture(content)
          })
        }
      }

      screen: modelData
      visible: root.lockBackgroundCapturePending
        && root.lockBackgroundSourceForCapture !== "opaque"
      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      surfaceFormat.opaque: false
      WlrLayershell.namespace: "myquickshell-lock-background-capture"
      WlrLayershell.layer: WlrLayer.Background
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      ScreencopyView {
        id: lockBackgroundCapture
        anchors.fill: parent
        visible: lockBackgroundCaptureWindow.visible
          && root.lockBackgroundSourceForCapture === "screen"
        captureSource: lockBackgroundCaptureWindow.visible
          && root.lockBackgroundSourceForCapture === "screen"
          ? lockBackgroundCaptureWindow.modelData : null
        live: false

        onHasContentChanged: {
          if (hasContent)
            lockBackgroundCaptureWindow.requestFrameCapture(
              lockBackgroundCapture
            )
        }
      }

      Connections {
        target: lockBackgroundCaptureWindow.wallpaperStackContent

        function onReadyChanged() {
          if (root.lockBackgroundCapturePending
              && (root.lockBackgroundSourceForCapture === "global"
                || root.lockBackgroundSourceForCapture === "workspace"))
            lockBackgroundCaptureWindow.requestFrameCapture(
              lockBackgroundCaptureWindow.wallpaperStackContent
            )
        }
      }

      onVisibleChanged: {
        if (visible && (root.lockBackgroundSourceForCapture === "global"
            || root.lockBackgroundSourceForCapture === "workspace")) {
          Qt.callLater(function() {
            lockBackgroundCaptureWindow.requestFrameCapture(
              lockBackgroundCaptureWindow.wallpaperStackContent
            )
          })
        }
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: PanelWindow {
      id: previewWindow
      required property var modelData
      screen: modelData
      visible: root.previewVisible && !LockScreenService.active
      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.namespace: "myquickshell-lock-preview"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: visible
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      onVisibleChanged: root.syncPreviewInput(
        previewWindow.WlrLayershell._backingWindow, visible)

      Connections {
        target: previewWindow.WlrLayershell

        function onWindowConnected() {
          root.syncPreviewInput(
            previewWindow.WlrLayershell._backingWindow,
            previewWindow.visible
          )
        }
      }

      LockScreenSurface {
        anchors.fill: parent
        lockSecure: true
        previewMode: true
        backgroundFrame:
          root.previewBackgroundFrames[String(previewWindow.modelData.name)]
        backgroundDisplayName: String(previewWindow.modelData.name)
        onDismissPreview: root.closePreview()
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: PanelWindow {
      required property var modelData
      screen: modelData
      visible: root.previewVisible && !LockScreenService.active
      implicitWidth: previewCloseControl.width
      implicitHeight: previewCloseControl.height
      anchors {
        top: true
        right: true
      }
      margins {
        top: Theme.spaceM
        right: Theme.spaceM
      }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.namespace: "myquickshell-lock-preview-controls"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Rectangle {
        id: previewCloseControl
        width: previewCloseLabel.implicitWidth + Theme.spaceM * 2
        height: Theme.spaceXL + Theme.spaceS
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.96)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.5)

        Text {
          id: previewCloseLabel
          anchors.centerIn: parent
          text: "Close preview"
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          font.weight: Font.Medium
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.closePreview()
        }
      }
    }
  }

  WlSessionLock {
    id: sessionLock
    locked: LockScreenService.active

    WlSessionLockSurface {
      id: lockSurface
      color: "transparent"

      LockScreenSurface {
        anchors.fill: parent
        lockSecure: sessionLock.secure
        backgroundFrame:
          LockScreenService.lockBackgroundFrames[
            String(lockSurface.screen ? lockSurface.screen.name : "")
          ]
        backgroundDisplayName:
          String(lockSurface.screen ? lockSurface.screen.name : "unknown display")
        z: 1
      }
    }
  }
}
