pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property string homePath: String(Quickshell.env("HOME") || "")
  readonly property string termProgram: String(Quickshell.env("TERM_PROGRAM") || "").toLowerCase()
  readonly property string termType: String(Quickshell.env("TERM") || "").toLowerCase()
  readonly property bool kittySession: String(Quickshell.env("KITTY_WINDOW_ID") || "") !== ""
    || String(Quickshell.env("KITTY_PID") || "") !== ""
  readonly property bool ghosttySession: String(Quickshell.env("GHOSTTY_RESOURCES_DIR") || "") !== ""
    || String(Quickshell.env("GHOSTTY_BIN_DIR") || "") !== ""
    || termProgram === "ghostty" || termType.indexOf("ghostty") !== -1
  readonly property string terminal: kittySession ? "kitty"
    : (ghosttySession ? "ghostty" : "kitty")
  readonly property string palettePath: homePath + (terminal === "kitty"
    ? "/.config/kitty/dank-theme.conf"
    : "/.config/ghostty/config-generated-colors")

  property var palette: []
  property string foreground: ""
  property string background: ""
  property bool loaded: false

  function loadPalette(text) {
    const nextPalette = root.palette.slice()
    let nextForeground = root.foreground
    let nextBackground = root.background

    for (const line of String(text || "").split(/\r?\n/)) {
      const paletteMatch = root.terminal === "kitty"
        ? line.match(/^\s*color(\d+)\s+(#[0-9a-f]{6}(?:[0-9a-f]{2})?)/i)
        : line.match(/^\s*palette\s*=\s*(\d+)\s*=\s*(#[0-9a-f]{6}(?:[0-9a-f]{2})?)/i)
      if (paletteMatch) {
        const index = Number(paletteMatch[1])
        if (index >= 0 && index < 16)
          nextPalette[index] = paletteMatch[2]
      }

      const foregroundMatch = line.match(/^\s*foreground\s*=?\s*(#[0-9a-f]{6}(?:[0-9a-f]{2})?)/i)
      const backgroundMatch = line.match(/^\s*background\s*=?\s*(#[0-9a-f]{6}(?:[0-9a-f]{2})?)/i)
      if (foregroundMatch)
        nextForeground = foregroundMatch[1]
      if (backgroundMatch)
        nextBackground = backgroundMatch[1]
    }

    for (let index = 0; index < 16; index++) {
      if (!nextPalette[index]) {
        console.error("DesktopWidgetTerminalTheme: missing ANSI color " + index
          + " in " + root.palettePath)
        return
      }
    }
    if (!nextForeground || !nextBackground) {
      console.error("DesktopWidgetTerminalTheme: missing foreground or background in "
        + root.palettePath)
      return
    }

    root.palette = nextPalette
    root.foreground = nextForeground
    root.background = nextBackground
    root.loaded = true
  }

  FileView {
    id: paletteFile
    path: root.palettePath
    watchChanges: true
    atomicWrites: true
    onLoaded: root.loadPalette(paletteFile.text())
    onFileChanged: paletteFile.reload()
    onLoadFailed: console.error("DesktopWidgetTerminalTheme: failed to load " + root.palettePath)
  }
}
