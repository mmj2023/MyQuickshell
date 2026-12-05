import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Modules.Lock
import qs.Services

Item {
  id: root

  IpcHandler {
    target: "lock"

    function activate(): string {
      LockScreenService.activate()
      return "MyQuickshell session lock activated"
    }

    function isSecure(): bool {
      return sessionLock.secure
    }
  }

  WlSessionLock {
    id: sessionLock
    locked: LockScreenService.active

    WlSessionLockSurface {
      color: Theme.surface

      LockScreenSurface {
        anchors.fill: parent
        lockSecure: sessionLock.secure
      }
    }
  }
}
