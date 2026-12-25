import QtQuick
import MyQuickshell.GhosttyTerminal 1.0
import qs.Common
import qs.Services

FocusScope {
  id: root
  focus: true

  property string runtimeSocketPath: ""
  property var workspace: null
  property color backgroundColor: "#111411"
  property color foregroundColor: "#e1e3dd"
  property var colorPalette: []
  property real backgroundOpacity: 0.85
  property bool dynamicFontSize: true
  property int activePane: 1
  property var workspacePanes: []
  property real splitRatio: 0.68
  property real committedSplitRatio: 0.68
  property bool splitRatioUpdatePending: false
  property var navigationBindings: typeof SettingsData !== "undefined"
    ? SettingsData.terminalPaneBindings : ({
      left: "CTRL+H", down: "CTRL+J", up: "CTRL+K", right: "CTRL+L"
    })
  property real fastfetchOutputWidth: 0
  property int fastfetchOutputRows: 0
  readonly property bool acceptsKeyboardFocus: true
  readonly property bool sessionAttached:
    topTerminal.sessionAttached && bottomTerminal.sessionAttached
  readonly property string sessionError:
    bottomTerminal.sessionError || topTerminal.sessionError
  property alias terminal: bottomTerminal
  readonly property real topCellWidth: topTerminalFontMetrics.averageCharacterWidth
  readonly property real topCellHeight: topTerminalFontMetrics.height
  readonly property real bottomCellWidth: baseTerminalFontMetrics.averageCharacterWidth
  readonly property real bottomCellHeight: baseTerminalFontMetrics.height
  readonly property real fastfetchContentWidth: fastfetchOutputWidth > 0
    ? fastfetchOutputWidth
    : 180 * baseTerminalFontMetrics.averageCharacterWidth
  readonly property real fastfetchContentHeight: fastfetchOutputRows > 0
    ? fastfetchOutputRows * baseTerminalFontMetrics.height
    : 30 * baseTerminalFontMetrics.height

  function measureFastfetchOutput() {
    if (fastfetchOutputWidth > 0)
      return
    const lines = topTerminal.screenText.split("\n")
    let lastContentRow = 0
    let widestLine = 0
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].replace(/\s+$/, "")
      if (!line)
        continue
      lastContentRow = i + 1
      widestLine = Math.max(widestLine,
        baseTerminalFontMetrics.advanceWidth(line))
    }
    if (widestLine > 0) {
      fastfetchOutputWidth = widestLine
        + baseTerminalFontMetrics.averageCharacterWidth
      fastfetchOutputRows = lastContentRow
    }
  }

  readonly property int topTerminalFontPixelSize: {
    const baseSize = Math.max(1, Math.round(Theme.fontSizeSmall))
    if (!dynamicFontSize)
      return baseSize

    const widthScale = topTerminal.width / Math.max(1, fastfetchContentWidth)
    const heightScale = topTerminal.height / Math.max(1, fastfetchContentHeight)
    return Math.max(1, Math.min(256,
      Math.floor(baseSize * Math.min(widthScale, heightScale))))
  }

  onSessionErrorChanged: if (sessionError)
    console.warn("InteractiveTerminalPane:", sessionError)

  function updateWorkspacePanes() {
    const panes = workspace && workspace.panes
    workspacePanes = Array.isArray(panes) ? panes.slice() : []
  }

  function syncSplitRatioFromWorkspace() {
    const ratio = Number(workspace && workspace.layout
      ? workspace.layout.ratio : 0.68)
    const value = Number.isFinite(ratio)
      ? Math.max(0.1, Math.min(0.9, ratio)) : 0.68
    splitRatio = value
    committedSplitRatio = value
  }

  function updateSplitRatioFromHandle(pointerY) {
    const availableHeight = root.height - splitHandle.height
    if (availableHeight <= 0)
      return
    const position = splitHandle.mapToItem(root, 0, pointerY).y
    splitRatio = Math.max(0.1, Math.min(0.9,
      (position - splitHandle.height / 2) / availableHeight))
  }

  function commitSplitRatio() {
    const workspaceId = String(workspace && workspace.id || "")
    if (!workspaceId
        || Math.abs(splitRatio - committedSplitRatio) < 0.005)
      return
    splitRatioUpdatePending = true
    if (!TerminalSessionService.updateWorkspaceSplitRatio(
      workspaceId, splitRatio)) {
      splitRatioUpdatePending = false
      splitRatio = committedSplitRatio
      console.warn("InteractiveTerminalPane: could not update workspace split ratio")
    }
  }

  function attachWorkspace() {
    if (!runtimeSocketPath || workspacePanes.length < 2)
      return false

    topTerminal.detachSession()
    bottomTerminal.detachSession()
    topTerminal.attachSession(
      runtimeSocketPath, String(workspacePanes[0].session_id || ""),
      "read_only")
    bottomTerminal.attachSession(
      runtimeSocketPath, String(workspacePanes[1].session_id || ""),
      "control")
    activePane = 1
    bottomTerminal.forceActiveFocus(Qt.MouseFocusReason)
    Qt.callLater(root.syncTerminalSizes)
    return true
  }

  function syncTerminalSizes() {
    topTerminal.resize(
      Math.max(1, Math.floor(topTerminal.width / Math.max(1, topCellWidth))),
      Math.max(1, Math.floor(topTerminal.height / Math.max(1, topCellHeight))))
    bottomTerminal.resize(
      Math.max(1, Math.floor(bottomTerminal.width / Math.max(1, bottomCellWidth))),
      Math.max(1, Math.floor(bottomTerminal.height / Math.max(1, bottomCellHeight))))
  }

  onRuntimeSocketPathChanged: attachWorkspace()
  onWorkspaceChanged: {
    updateWorkspacePanes()
    syncSplitRatioFromWorkspace()
    attachWorkspace()
  }
  onSplitRatioChanged: Qt.callLater(root.syncTerminalSizes)
  onWidthChanged: Qt.callLater(root.syncTerminalSizes)
  onHeightChanged: Qt.callLater(root.syncTerminalSizes)
  onTopTerminalFontPixelSizeChanged: Qt.callLater(root.syncTerminalSizes)

  function focusPane(direction) {
    const currentPane = workspacePanes[activePane]
    if (!currentPane || !currentPane.neighbors)
      return
    const targetId = currentPane.neighbors[direction]
    if (!targetId)
      return
    const targetIndex = workspacePanes.findIndex(pane => pane.id === targetId)
    if (targetIndex !== 1)
      return
    activePane = targetIndex
    bottomTerminal.forceActiveFocus(Qt.OtherFocusReason)
  }

  Connections {
    target: DesktopWidgetTerminalTheme
    function onLoadedChanged() {
      if (!DesktopWidgetTerminalTheme.loaded)
        return
      root.backgroundColor = DesktopWidgetTerminalTheme.background
      root.foregroundColor = DesktopWidgetTerminalTheme.foreground
      root.colorPalette = DesktopWidgetTerminalTheme.palette
    }
  }

  Connections {
    target: TerminalSessionService
    function onWorkspaceSplitRatioUpdated(workspaceId, ratio) {
      if (String(root.workspace && root.workspace.id || "") !== workspaceId)
        return
      root.committedSplitRatio = ratio
      root.splitRatio = ratio
      root.splitRatioUpdatePending = false
    }
    function onWorkspaceSplitRatioUpdateFailed(workspaceId, error) {
      if (String(root.workspace && root.workspace.id || "") !== workspaceId)
        return
      root.splitRatioUpdatePending = false
      root.splitRatio = root.committedSplitRatio
      console.warn("InteractiveTerminalPane: workspace split ratio update failed:",
        error)
    }
  }

  Component.onCompleted: {
    updateWorkspacePanes()
    syncSplitRatioFromWorkspace()
    attachWorkspace()
    Qt.callLater(root.syncTerminalSizes)
    bottomTerminal.forceActiveFocus(Qt.OtherFocusReason)
  }

  FontMetrics {
    id: baseTerminalFontMetrics
    font.family: Theme.monoFontFamily
    font.pixelSize: Theme.fontSizeSmall
  }

  FontMetrics {
    id: topTerminalFontMetrics
    font.family: Theme.monoFontFamily
    font.pixelSize: root.topTerminalFontPixelSize
  }

  Timer {
    id: fastfetchMeasureTimer
    interval: 200
    onTriggered: root.measureFastfetchOutput()
  }

  Connections {
    target: topTerminal
    function onScreenChanged() {
      if (root.fastfetchOutputWidth <= 0)
        fastfetchMeasureTimer.restart()
    }
  }

  Column {
    anchors.fill: parent
    spacing: 0

    Rectangle {
      id: topPaneFrame
      width: parent.width
      height: (parent.height - splitHandle.height) * root.splitRatio
      radius: Theme.cornerRadius
      color: "transparent"
      border.width: 1
      border.color: root.activePane === 0
        ? Theme.primary : Theme.withAlpha(Theme.outlineVariant, 0.45)

      GhosttyTerminal {
        id: topTerminal
        anchors.fill: parent
        anchors.margins: 1
        fontFamily: Theme.monoFontFamily
        fontPixelSize: root.topTerminalFontPixelSize
        cursorVisible: false
        backgroundColor: root.backgroundColor
        foregroundColor: root.foregroundColor
        colorPalette: root.colorPalette
        backgroundOpacity: root.backgroundOpacity
        navigationBindings: root.navigationBindings
        onNavigationRequested: direction => root.focusPane(direction)
        onWidthChanged: Qt.callLater(root.syncTerminalSizes)
        onHeightChanged: Qt.callLater(root.syncTerminalSizes)
        onFocusRequested: {
          root.activePane = 1
          bottomTerminal.forceActiveFocus(Qt.MouseFocusReason)
        }
      }
    }

    Rectangle {
      id: splitHandle
      width: parent.width
      height: Theme.spaceS
      radius: Theme.hoverRadius
      color: splitMouseArea.pressed
        ? Theme.withAlpha(Theme.primary, 0.2)
        : splitMouseArea.containsMouse
          ? Theme.withAlpha(Theme.primary, 0.12)
          : Theme.withAlpha(Theme.primary, 0)

      Rectangle {
        anchors.centerIn: parent
        width: Theme.spaceXL
        height: Theme.spaceXXS
        radius: Theme.pillRadius
        color: splitMouseArea.containsMouse || splitMouseArea.pressed
          ? Theme.primary : Theme.outlineVariant
      }

      MouseArea {
        id: splitMouseArea
        anchors.fill: parent
        enabled: !!root.workspace && !root.splitRatioUpdatePending
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.SizeVerCursor
        onPressed: mouse => root.updateSplitRatioFromHandle(mouse.y)
        onPositionChanged: mouse => {
          if (pressed)
            root.updateSplitRatioFromHandle(mouse.y)
        }
        onReleased: root.commitSplitRatio()
      }
    }

    Rectangle {
      id: bottomPaneFrame
      width: parent.width
      height: Math.max(0,
        parent.height - splitHandle.height - topPaneFrame.height)
      radius: Theme.cornerRadius
      color: "transparent"
      border.width: 1
      border.color: root.activePane === 1
        ? Theme.primary : Theme.withAlpha(Theme.outlineVariant, 0.45)

      GhosttyTerminal {
        id: bottomTerminal
        anchors.fill: parent
        anchors.margins: 1
        fontFamily: Theme.monoFontFamily
        fontPixelSize: Theme.fontSizeSmall
        backgroundColor: root.backgroundColor
        foregroundColor: root.foregroundColor
        colorPalette: root.colorPalette
        backgroundOpacity: root.backgroundOpacity
        navigationBindings: root.navigationBindings
        onNavigationRequested: direction => root.focusPane(direction)
        onWidthChanged: Qt.callLater(root.syncTerminalSizes)
        onHeightChanged: Qt.callLater(root.syncTerminalSizes)
        onFocusRequested: {
          root.activePane = 1
        }
      }
    }
  }
}
