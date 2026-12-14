import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Item {
  Variants {
    model: Quickshell.screens

    delegate: PanelWindow {
      id: focusWindow

      required property var modelData
      readonly property real spotlightRadius: Theme.spaceXL * 8
      readonly property real cursorX:
        CursorFocusService.cursorPosition.x - Number(modelData.x || 0)
      readonly property real cursorY:
        CursorFocusService.cursorPosition.y - Number(modelData.y || 0)
      property real animatedCursorX: cursorX
      property real animatedCursorY: cursorY

      Behavior on animatedCursorX {
        NumberAnimation {
          duration: 80
          easing.type: Easing.Linear
        }
      }

      Behavior on animatedCursorY {
        NumberAnimation {
          duration: 80
          easing.type: Easing.Linear
        }
      }

      screen: modelData
      visible: CursorFocusService.visible
        && CursorFocusService.targetScreenName === String(modelData.name)
      anchors {
        top: true
        right: true
        bottom: true
        left: true
      }
      color: "transparent"
      surfaceFormat.opaque: false
      focusable: false
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "myquickshell-cursor-focus"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      property var nativeInput: null
      property var nativeWindow: null
      property bool inputTransparencyAvailable: false

      function loadNativeInputController() {
        if (nativeInput)
          return true
        try {
          nativeInput = Qt.createQmlObject(
            "import \"../../NativeInput\"\nNativeInputController {}",
            focusWindow, "CursorFocusNativeInputController"
          )
        } catch (error) {
          console.warn(
            "CursorFocusManager: optional input helper is unavailable",
            error
          )
          return false
        }
        return !!nativeInput
      }

      function makeInputTransparent() {
        if (!nativeWindow)
          return
        if (!loadNativeInputController()) {
          inputTransparencyAvailable = false
          CursorFocusService.visible = false
          CursorFocusService.shortcutStatus = qsTr(
            "Shortcut is installed, but the input-transparent overlay helper is unavailable."
          )
          CursorFocusService.shortcutStatusIsError = true
          return
        }
        inputTransparencyAvailable =
          nativeInput.setTransparentForInput(nativeWindow, true)
        if (!inputTransparencyAvailable) {
          console.warn(
            "CursorFocusManager: could not make cursor overlay input-transparent"
          )
          CursorFocusService.visible = false
          CursorFocusService.shortcutStatus = qsTr(
            "Shortcut is installed, but the cursor overlay couldn't be made input-transparent."
          )
          CursorFocusService.shortcutStatusIsError = true
        }
      }

      Connections {
        target: focusWindow.WlrLayershell

        function onWindowConnected() {
          focusWindow.nativeWindow =
            focusWindow.WlrLayershell._backingWindow
          focusWindow.makeInputTransparent()
        }

        function onWindowDestroyed() {
          focusWindow.nativeWindow = null
        }
      }

      ShaderEffect {
        anchors.fill: parent
        property vector2d cursorPosition: Qt.vector2d(
          focusWindow.animatedCursorX, focusWindow.animatedCursorY
        )
        property vector2d screenSize: Qt.vector2d(width, height)
        property real spotlightRadius: focusWindow.spotlightRadius
        property real edgeSoftness: Theme.spaceXL * 3
        property color dimColor: Theme.withAlpha(Theme.scrim, 0.72)
        fragmentShader: Qt.resolvedUrl("CursorFocus.frag.qsb")
      }

      Rectangle {
        id: pulse
        x: focusWindow.animatedCursorX - width / 2
        y: focusWindow.animatedCursorY - height / 2
        width: Theme.spaceXL * 2
        height: width
        radius: Theme.pillRadius
        color: "transparent"
        border.width: Theme.spaceXXS
        border.color: Theme.primary
        opacity: 0
        scale: 0.4
      }

      ParallelAnimation {
        id: pulseAnimation
        NumberAnimation {
          target: pulse
          property: "scale"
          from: 0.4
          to: 2.8
          duration: 720
          easing.type: Easing.OutCubic
        }
        NumberAnimation {
          target: pulse
          property: "opacity"
          from: 0.85
          to: 0
          duration: 720
        }
      }

      Connections {
        target: CursorFocusService
        function onActivationSequenceChanged() {
          if (focusWindow.visible)
            pulseAnimation.restart()
        }
      }

      onVisibleChanged: {
        if (visible) {
          pulseAnimation.restart()
          Qt.callLater(makeInputTransparent)
        }
      }

      Component.onCompleted: {
        loadNativeInputController()
        if (WlrLayershell)
          nativeWindow = WlrLayershell._backingWindow
        Qt.callLater(makeInputTransparent)
      }
    }
  }
}
