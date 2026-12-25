import QtQuick
import MyQuickshell.GhosttyTerminal 1.0
import qs.Common

Item {
  id: root

  property string runtimeSocketPath: ""
  property string sessionId: ""
  property string mode: "control"
  readonly property bool acceptsKeyboardFocus: true
  readonly property bool sessionAttached: terminalItem.sessionAttached
  readonly property string sessionError: terminalItem.sessionError
  property alias terminal: terminalItem

  function syncAttachment() {
    if (!runtimeSocketPath || !sessionId) {
      terminalItem.detachSession()
      return
    }
    terminalItem.attachSession(runtimeSocketPath, sessionId, mode)
  }

  function createCommand(name, cwd, command) {
    if (!runtimeSocketPath)
      return false
    return terminalItem.createSession(runtimeSocketPath, name, cwd, command)
  }

  Component.onCompleted: syncAttachment()
  onRuntimeSocketPathChanged: syncAttachment()
  onSessionIdChanged: syncAttachment()
  onModeChanged: syncAttachment()

  GhosttyTerminal {
    id: terminalItem
    anchors.fill: parent
    fontFamily: Theme.monoFontFamily
    fontPixelSize: Theme.fontSizeSmall
  }
}
