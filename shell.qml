//@ pragma UseQApplication
//@ pragma AppId com.myquickshell.shell

import QtQuick
import Quickshell
import Quickshell.Io
import qs.Modules.Bar
import qs.Modules.Screenshot
import qs.Modules.Lock
import qs.Modules.Wallpaper
import qs.Modules.Launcher
import qs.Modules.CursorFocus
import qs.Modules.Mouseless
import qs.Modules.Desktop
import qs.Services

// Entry point for the MyQuickshell shell. Wires shared singletons and mounts
// the bar. A future native backend can be started here (or spawned by dms).
ShellRoot {
  id: shell

  Component.onCompleted: NativeBuildService.checkForMissingHelpers()

  Bar { id: bar }
  LockScreenManager { }
  ScreenshotManager { }
  WallpaperManager { }
  WindowSwitcher { }
  Launcher { }
  CursorFocusManager { }
  MouselessManager { }
  DesktopWidgetsManager { }
}
