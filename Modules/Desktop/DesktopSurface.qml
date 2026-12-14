import QtQuick
import Quickshell.Io
import Quickshell.Widgets
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

Item {
  id: root

  required property var targetScreen
  readonly property real desktopIconSize: DesktopService.effectiveIconSize
  readonly property real iconCellWidth: Math.max(
    Theme.spaceXL * 3, root.desktopIconSize + Theme.spaceM * 2
  )
  readonly property real iconCellHeight: root.desktopIconSize
    + Theme.fontSizeSmall * 2 + Theme.spaceXL
  property rect marqueeRect: Qt.rect(0, 0, 0, 0)
  property bool marqueeVisible: false
  property bool marqueeAdditive: false
  property var marqueeBaseSelection: []
  property string dropTargetPath: ""
  property var dragPreviewIcons: []
  property string dragPreviewImage: ""
  readonly property real dragPreviewOffset: dragPreviewIcons.length > 1
    ? Math.min(
      Theme.spaceS,
      root.desktopIconSize / (dragPreviewIcons.length - 1)
    ) : 0
  readonly property real dragPreviewStackExtent: root.desktopIconSize
    + Math.max(0, dragPreviewIcons.length - 1) * root.dragPreviewOffset
  readonly property real dragPreviewBadgeWidth: Math.max(
    Theme.iconSizeSmall,
    String(dragPreviewIcons.length).length * Theme.fontSizeSmall
      + Theme.spaceS * 2
  )
  readonly property size dragPreviewSize: dragPreviewIcons.length > 1
    ? Qt.size(
      root.dragPreviewStackExtent + root.dragPreviewBadgeWidth / 2,
      root.dragPreviewStackExtent + root.dragPreviewBadgeWidth / 2
    ) : Qt.size(root.desktopIconSize, root.desktopIconSize)
  readonly property point dragPreviewHotSpot: Qt.point(
    Math.max(0, dragPreviewIcons.length - 1) * root.dragPreviewOffset
      + root.desktopIconSize / 2,
    Math.max(0, dragPreviewIcons.length - 1) * root.dragPreviewOffset
      + root.desktopIconSize / 2
  )
  readonly property var submenuEntries:
    DesktopService.contextSubmenu === "theme"
      ? DesktopService.iconThemes : DesktopService.iconSizeOptions
  readonly property var contextEntry: DesktopService.entries.find(
    entry => entry.path === DesktopService.selectedPath
  ) || null
  readonly property int contextSelectionCount:
    DesktopService.selectedPaths.length > 0
      ? DesktopService.selectedPaths.length
      : DesktopService.selectedPath !== "" ? 1 : 0
  readonly property var backgroundMenuEntries: [
    { label: qsTr("Paste"), action: "paste", enabled: true },
    { label: qsTr("New Folder"), action: "new-folder", enabled: true },
    { label: qsTr("Open Desktop Folder"), action: "open-folder", enabled: true },
    { label: qsTr("Refresh"), action: "refresh", enabled: true },
    { label: SettingsData.desktopIconsVisible
        ? qsTr("Hide Desktop Icons") : qsTr("Show Desktop Icons"),
      action: "toggle-icons", enabled: true },
    { label: qsTr("Icon Theme"), action: "icon-theme", enabled: true },
    { label: qsTr("Icon Size"), action: "icon-size", enabled: true },
    { separator: true },
    { label: qsTr("Route Pointer to Desktop"),
      action: "route-desktop", enabled: true,
      checked: SettingsData.desktopPointerTarget === "desktop" },
    { label: qsTr("Route Pointer to Wallpaper"),
      action: "route-wallpaper", enabled: true,
      checked: SettingsData.desktopPointerTarget === "wallpaper" },
    { separator: true },
    { label: qsTr("Change Wallpaper"), action: "wallpaper", enabled: true },
    { label: qsTr("Wallpaper Switcher"), action: "wallpaper-switcher", enabled: true },
    { label: qsTr("Desktop Widgets"), action: "desktop-widgets", enabled: true },
    { label: qsTr("Take Screenshot"), action: "screenshot", enabled: true }
  ]
  readonly property var itemMenuEntries: {
    const entries = [
      { label: qsTr("Open"), action: "open",
        enabled: root.contextSelectionCount === 1 },
      { label: qsTr("Open in Default File Browser"),
        action: "open-in-file-browser",
        enabled: root.contextSelectionCount === 1 },
      { separator: true },
      { label: qsTr("Cut"), action: "cut", enabled: true },
      { label: qsTr("Copy"), action: "copy", enabled: true }
    ]
    if (root.contextEntry && root.contextEntry.isDirectory)
      entries.push({
        label: qsTr("Paste Into"), action: "paste-into", enabled: true
      })
    entries.push(
      { separator: true },
      { label: qsTr("Rename"), action: "rename",
        enabled: root.contextSelectionCount === 1 },
      { label: qsTr("Move to Trash"), action: "move-to-trash", enabled: true },
      { label: qsTr("Delete Permanently"),
        action: "delete-permanently", enabled: true },
      { label: qsTr("Properties"), action: "properties",
        enabled: root.contextSelectionCount === 1 }
    )
    if (DesktopService.isArchive(root.contextEntry)) {
      entries.push(
        { separator: true },
        { label: qsTr("Extract Here"),
          action: "extract-here", enabled: true },
        { label: qsTr("Extract To..."),
          action: "extract-to", enabled: true },
        { label: qsTr("Open Archive Manager"),
          action: "open-archive", enabled: true }
      )
    }
    return entries
  }
  readonly property var menuEntries: DesktopService.selectedPath !== ""
    ? root.itemMenuEntries : root.backgroundMenuEntries

  z: 100

  Component.onCompleted: Qt.callLater(root.ensureMissingIconPositions)
  onWidthChanged: Qt.callLater(root.ensureMissingIconPositions)
  onHeightChanged: Qt.callLater(root.ensureMissingIconPositions)

  Connections {
    target: DesktopService
    function onEntriesChanged() {
      Qt.callLater(root.ensureMissingIconPositions)
    }
  }

  function displayName(entry) {
    return entry.isDesktopEntry
      ? entry.name.replace(/\.desktop$/i, "") : entry.name
  }

  function positionFor(path, index) {
    const draggingPosition = DesktopService.dragPositions[path]
    if (draggingPosition)
      return draggingPosition

    const savedPositions = SettingsData.desktopIconPositions || ({})
    const saved = savedPositions[path]
    const left = Theme.spaceM
    const top = Theme.spaceXL * 2
    const stepX = root.iconCellWidth + Theme.spaceS
    const stepY = root.iconCellHeight + Theme.spaceS
    const columns = Math.max(1, Math.floor(
      (root.width - left - Theme.spaceM + Theme.spaceS) / stepX
    ))
    let x
    let y
    if (saved && isFinite(Number(saved.column))
        && isFinite(Number(saved.row))) {
      x = left + Number(saved.column) * stepX
      y = top + Number(saved.row) * stepY
    } else if (saved && isFinite(Number(saved.x))
        && isFinite(Number(saved.y))) {
      const oldColumn = Math.round(
        (Number(saved.x) - left) / (Theme.spaceXL * 3 + Theme.spaceS)
      )
      const oldRow = Math.round(
        (Number(saved.y) - top) / (Theme.spaceXL * 4 + Theme.spaceS)
      )
      x = left + oldColumn * stepX
      y = top + oldRow * stepY
    } else {
      x = left + (index % columns) * stepX
      y = top + Math.floor(index / columns) * stepY
    }

    return {
      x: Math.max(Theme.spaceM, Math.min(
        root.width - root.iconCellWidth - Theme.spaceM, x
      )),
      y: Math.max(Theme.spaceXL * 2, Math.min(
        root.height - root.iconCellHeight - Theme.spaceM, y
      ))
    }
  }

  function placementOverlaps(candidate, occupied) {
    return occupied.some(function(position) {
      return candidate.x < position.x + root.iconCellWidth
        && candidate.x + root.iconCellWidth > position.x
        && candidate.y < position.y + root.iconCellHeight
        && candidate.y + root.iconCellHeight > position.y
    })
  }

  function ensureMissingIconPositions() {
    if (root.width <= 0 || root.height <= 0)
      return
    const savedPositions = Object.assign(
      {}, SettingsData.desktopIconPositions || {}
    )
    const entries = DesktopService.entries
    const left = Theme.spaceM
    const top = Theme.spaceXL * 2
    const stepX = root.iconCellWidth + Theme.spaceS
    const stepY = root.iconCellHeight + Theme.spaceS
    const columns = Math.max(1, Math.floor(
      (root.width - left - Theme.spaceM + Theme.spaceS) / stepX
    ))
    const rows = Math.max(1, Math.floor(
      (root.height - top - Theme.spaceM + Theme.spaceS) / stepY
    ))
    const occupied = []
    const missing = []

    for (let index = 0; index < entries.length; index++) {
      const entry = entries[index]
      const saved = savedPositions[entry.path]
      if (saved && (isFinite(Number(saved.column))
          && isFinite(Number(saved.row))
          || isFinite(Number(saved.x)) && isFinite(Number(saved.y)))) {
        occupied.push(root.positionFor(entry.path, index))
      } else {
        missing.push({ entry: entry, index: index })
      }
    }
    if (missing.length === 0)
      return

    let updated = false
    for (const item of missing) {
      const preferred = root.positionFor(item.entry.path, item.index)
      const preferredColumn = Math.max(0, Math.min(
        columns - 1, Math.round((preferred.x - left) / stepX)
      ))
      const preferredRow = Math.max(0, Math.min(
        rows - 1, Math.round((preferred.y - top) / stepY)
      ))
      let candidate = null
      const maxRadius = columns + rows
      for (let radius = 0; radius <= maxRadius && !candidate; radius++) {
        for (let offset = -radius; offset <= radius && !candidate; offset++) {
          const rowOffset = radius - Math.abs(offset)
          const column = preferredColumn + offset
          if (column < 0 || column >= columns)
            continue
          const candidateRows = rowOffset === 0
            ? [preferredRow] : [preferredRow - rowOffset, preferredRow + rowOffset]
          for (const row of candidateRows) {
            if (row < 0 || row >= rows)
              continue
            const position = {
              x: left + column * stepX,
              y: top + row * stepY
            }
            if (!root.placementOverlaps(position, occupied)) {
              candidate = position
              break
            }
          }
        }
      }

      if (!candidate) {
        DesktopService.error = qsTr("No free desktop icon position is available.")
        console.warn(
          "Could not place new desktop item without overlap: "
            + item.entry.name
        )
        continue
      }

      savedPositions[item.entry.path] = {
        column: Math.round((candidate.x - left) / stepX),
        row: Math.round((candidate.y - top) / stepY)
      }
      occupied.push(candidate)
      updated = true
    }

    if (updated)
      SettingsData.set("desktopIconPositions", savedPositions)
  }

  function beginIconDrag(path, onReady) {
    const positions = {}
    for (const selectedPath of DesktopService.selectedPaths) {
      const index = DesktopService.entries.findIndex(
        entry => entry.path === selectedPath
      )
      if (index >= 0)
        positions[selectedPath] = root.positionFor(selectedPath, index)
    }
    if (!positions[path])
      return

    DesktopService.beginIconDrag(positions)
    root.dragPreviewIcons = DesktopService.selectedPaths.map(
      selectedPath => DesktopService.entries.find(
        entry => entry.path === selectedPath
      )
    ).filter(entry => entry).map(entry => DesktopService.iconSource(
      DesktopService.iconNameFor(entry)
    ))
    root.dragPreviewImage = ""
    if (root.dragPreviewIcons.length < 2) {
      onReady()
      return
    }

    Qt.callLater(function() {
      const grabbed = dragPreview.grabToImage(function(result) {
        if (result && result.url)
          root.dragPreviewImage = result.url
        else
          console.warn("Could not capture the selected-item drag preview.")
        onReady()
      }, root.dragPreviewSize)
      if (!grabbed) {
        console.warn("Could not capture the selected-item drag preview.")
        root.dragPreviewIcons = []
        onReady()
      }
    })
  }

  function entryAt(x, y) {
    if (!SettingsData.desktopIconsVisible)
      return null
    for (let index = DesktopService.entries.length - 1; index >= 0; index--) {
      const entry = DesktopService.entries[index]
      const position = root.positionFor(entry.path, index)
      if (x >= position.x && x <= position.x + root.iconCellWidth
          && y >= position.y && y <= position.y + root.iconCellHeight)
        return entry
    }
    return null
  }

  function updateDropTarget(x, y) {
    const entry = root.entryAt(x, y)
    root.dropTargetPath = entry ? entry.path : ""
  }

  function updateIconDragAt(x, y, source) {
    if (!DesktopService.isDesktopDragSource(source))
      return

    const origins = DesktopService.dragOrigins
    const paths = Object.keys(origins)
    if (paths.length === 0)
      return
    const primaryPath = origins[DesktopService.selectedPath]
      ? DesktopService.selectedPath : source.desktopPath
    const hotSpot = source.dragHotSpot
      || Qt.point(root.iconCellWidth / 2, root.iconCellHeight / 2)
    let minX = Infinity
    let minY = Infinity
    let maxX = -Infinity
    let maxY = -Infinity
    for (const path of paths) {
      minX = Math.min(minX, origins[path].x)
      minY = Math.min(minY, origins[path].y)
      maxX = Math.max(maxX, origins[path].x + root.iconCellWidth)
      maxY = Math.max(maxY, origins[path].y + root.iconCellHeight)
    }

    let deltaX = x - hotSpot.x - origins[primaryPath].x
    let deltaY = y - hotSpot.y - origins[primaryPath].y
    deltaX = Math.max(Theme.spaceM - minX, Math.min(
      root.width - Theme.spaceM - maxX, deltaX
    ))
    deltaY = Math.max(Theme.spaceXL * 2 - minY, Math.min(
      root.height - Theme.spaceM - maxY, deltaY
    ))

    const positions = {}
    for (const path of paths) {
      positions[path] = {
        x: origins[path].x + deltaX,
        y: origins[path].y + deltaY
      }
    }
    DesktopService.dragPositions = positions
  }

  function handleDrop(drop) {
    const source = drop.source
    const internal = DesktopService.isDesktopDragSource(source)
    const target = root.entryAt(drop.x, drop.y)
    const targetKind = target
      ? DesktopService.dropTargetForEntry(target) : null
    if (internal && (!target
        || DesktopService.selectedPaths.indexOf(target.path) >= 0
        || !targetKind)) {
      root.finishIconDrag(drop)
      drop.accept(Qt.MoveAction)
      root.dropTargetPath = ""
      return
    }

    const uris = DesktopService.urisFromDrop(drop)
    if (uris.length === 0) {
      DesktopService.error = qsTr("The dropped item did not provide file URLs.")
      console.warn(DesktopService.error)
      return
    }

    const action = DesktopService.performDrop(uris, target, drop)
    if (action !== Qt.IgnoreAction) {
      if (internal)
        DesktopService.finishIconDrag({}, false)
      drop.accept(action)
      root.dropTargetPath = ""
      return
    }

    if (internal) {
      root.finishIconDrag(drop)
      drop.accept(Qt.MoveAction)
    }
    root.dropTargetPath = ""
  }

  function positionsOverlap(positions, selectedPaths) {
    for (let index = 0; index < DesktopService.entries.length; index++) {
      const entry = DesktopService.entries[index]
      if (selectedPaths.indexOf(entry.path) >= 0)
        continue
      const other = root.positionFor(entry.path, index)
      for (const path of selectedPaths) {
        const position = positions[path]
        if (position.x < other.x + root.iconCellWidth
            && position.x + root.iconCellWidth > other.x
            && position.y < other.y + root.iconCellHeight
            && position.y + root.iconCellHeight > other.y)
          return true
      }
    }
    return false
  }

  function finishIconDrag(drop) {
    const origins = DesktopService.dragOrigins
    const paths = Object.keys(origins)
    if (paths.length === 0) {
      DesktopService.finishIconDrag({}, false)
      return
    }

    const primaryPath = origins[DesktopService.selectedPath]
      ? DesktopService.selectedPath : paths[0]
    const hotSpot = drop.source && drop.source.dragHotSpot
      ? drop.source.dragHotSpot
      : Qt.point(root.iconCellWidth / 2, root.iconCellHeight / 2)
    const rawDeltaX = drop.x - hotSpot.x - origins[primaryPath].x
    const rawDeltaY = drop.y - hotSpot.y - origins[primaryPath].y
    const stepX = root.iconCellWidth + Theme.spaceS
    const stepY = root.iconCellHeight + Theme.spaceS
    let deltaX = Math.round(rawDeltaX / stepX) * stepX
    let deltaY = Math.round(rawDeltaY / stepY) * stepY

    let minX = Infinity
    let minY = Infinity
    let maxX = -Infinity
    let maxY = -Infinity
    for (const path of paths) {
      const position = origins[path]
      minX = Math.min(minX, position.x)
      minY = Math.min(minY, position.y)
      maxX = Math.max(maxX, position.x + root.iconCellWidth)
      maxY = Math.max(maxY, position.y + root.iconCellHeight)
    }
    deltaX = Math.max(Theme.spaceM - minX, Math.min(
      root.width - Theme.spaceM - maxX, deltaX
    ))
    deltaY = Math.max(Theme.spaceXL * 2 - minY, Math.min(
      root.height - Theme.spaceM - maxY, deltaY
    ))

    const minColumn = Math.ceil((Theme.spaceM - minX) / stepX)
    const maxColumn = Math.floor(
      (root.width - Theme.spaceM - maxX) / stepX
    )
    const minRow = Math.ceil((Theme.spaceXL * 2 - minY) / stepY)
    const maxRow = Math.floor(
      (root.height - Theme.spaceM - maxY) / stepY
    )
    const firstColumn = Math.max(
      minColumn, Math.min(maxColumn, Math.round(deltaX / stepX))
    )
    const firstRow = Math.max(
      minRow, Math.min(maxRow, Math.round(deltaY / stepY))
    )
    let positions = null
    const maxRadius = Math.max(0, maxColumn - minColumn + maxRow - minRow)

    for (let radius = 0; radius <= maxRadius && !positions; radius++) {
      const startColumn = Math.max(minColumn, firstColumn - radius)
      const endColumn = Math.min(maxColumn, firstColumn + radius)
      for (let column = startColumn; column <= endColumn && !positions; column++) {
        const rowDistance = radius - Math.abs(column - firstColumn)
        if (rowDistance < 0)
          continue
        const candidateRows = rowDistance === 0
          ? [firstRow] : [firstRow - rowDistance, firstRow + rowDistance]
        for (const row of candidateRows) {
          if (row < minRow || row > maxRow)
            continue
          const candidateDeltaX = column * stepX
          const candidateDeltaY = row * stepY
          const candidate = {}
          for (const path of paths) {
            candidate[path] = {
              x: origins[path].x + candidateDeltaX,
              y: origins[path].y + candidateDeltaY
            }
          }
          if (!root.positionsOverlap(candidate, paths)) {
            positions = candidate
            break
          }
        }
      }
    }

    if (positions)
      DesktopService.finishIconDrag(positions, true)
    else
      DesktopService.finishIconDrag(origins, false)
  }

  function updateMarquee(x, y) {
    const start = marqueeMouse.pressPoint
    const left = Math.min(start.x, x)
    const top = Math.min(start.y, y)
    const right = Math.max(start.x, x)
    const bottom = Math.max(start.y, y)
    root.marqueeRect = Qt.rect(left, top, right - left, bottom - top)
    root.marqueeVisible = true

    const selected = root.marqueeAdditive
      ? root.marqueeBaseSelection.slice() : []
    for (let index = 0; index < DesktopService.entries.length; index++) {
      const entry = DesktopService.entries[index]
      const position = root.positionFor(entry.path, index)
      const intersects = position.x < right
        && position.x + root.iconCellWidth > left
        && position.y < bottom
        && position.y + root.iconCellHeight > top
      if (intersects && selected.indexOf(entry.path) < 0)
        selected.push(entry.path)
    }
    DesktopService.selectedPaths = selected
    DesktopService.selectedPath = selected[selected.length - 1] || ""
    DesktopService.selectionAnchorPath = DesktopService.selectedPath
  }

  function handleBackgroundClick(mouse) {
    if (DesktopService.contextMenuOpen) {
      DesktopService.closeContextMenu()
      return
    }
    if (mouse.button === Qt.RightButton)
      root.openContextMenu(mouse.x, mouse.y, "")
    else if (mouse.button === Qt.LeftButton)
      DesktopService.clearSelection()
  }

  function openContextMenu(x, y, selectedPath) {
    DesktopService.showContextMenu(
      root.targetScreen, x, y, selectedPath
    )
  }

  function openSelectedEntry() {
    const entry = DesktopService.entries.find(function(candidate) {
      return candidate.path === DesktopService.selectedPath
    })
    if (entry)
      DesktopService.openEntry(entry)
    DesktopService.closeContextMenu()
  }

  function openSelectedEntryInFileBrowser() {
    if (root.contextEntry)
      DesktopService.openInDefaultFileBrowser(root.contextEntry)
    DesktopService.closeContextMenu()
  }

  function activateMenuAction(action) {
    switch (action) {
    case "open":
      root.openSelectedEntry()
      break
    case "open-in-file-browser":
      root.openSelectedEntryInFileBrowser()
      break
    case "cut":
      DesktopService.copySelection(true)
      break
    case "copy":
      DesktopService.copySelection(false)
      break
    case "paste":
      DesktopService.pasteInto(DesktopService.desktopDirectory)
      break
    case "paste-into":
      if (root.contextEntry && root.contextEntry.isDirectory)
        DesktopService.pasteInto(root.contextEntry.path)
      break
    case "rename":
      if (root.contextEntry)
        DesktopService.beginRename(
          root.contextEntry.path, root.targetScreen
        )
      break
    case "move-to-trash":
      DesktopService.moveSelectionToTrash()
      break
    case "delete-permanently":
      DesktopService.confirmPermanentDelete(root.targetScreen)
      break
    case "properties":
      if (root.contextEntry)
        DesktopService.openItemProperties(
          root.contextEntry.path, root.targetScreen
        )
      break
    case "extract-here":
      if (root.contextEntry)
        DesktopService.extractArchive(root.contextEntry.path, "here")
      break
    case "extract-to":
      if (root.contextEntry)
        DesktopService.extractArchive(root.contextEntry.path, "choose")
      break
    case "open-archive":
      if (root.contextEntry)
        DesktopService.openArchive(root.contextEntry.path)
      break
    case "new-folder":
      DesktopService.createFolder()
      DesktopService.closeContextMenu()
      break
    case "open-folder":
      DesktopService.openDesktopFolder()
      DesktopService.closeContextMenu()
      break
    case "refresh":
      DesktopService.refresh()
      DesktopService.closeContextMenu()
      break
    case "toggle-icons":
      DesktopService.toggleDesktopIcons()
      break
    case "icon-theme":
      DesktopService.contextSubmenu =
        DesktopService.contextSubmenu === "theme" ? "" : "theme"
      break
    case "icon-size":
      DesktopService.contextSubmenu =
        DesktopService.contextSubmenu === "size" ? "" : "size"
      break
    case "route-desktop":
      DesktopService.setPointerTarget("desktop")
      break
    case "route-wallpaper":
      DesktopService.setPointerTarget("wallpaper")
      break
    case "wallpaper":
      DesktopService.closeContextMenu()
      WallpaperService.openOverview(root.targetScreen)
      break
    case "wallpaper-switcher":
      DesktopService.closeContextMenu()
      WallpaperService.openSwitcher(root.targetScreen)
      break
    case "desktop-widgets":
      DesktopService.closeContextMenu()
      DesktopWidgetRegistry.editing = true
      break
    case "screenshot":
      DesktopService.closeContextMenu()
      ScreenshotService.start()
      break
    }
  }

  Item {
    id: dragPreview
    x: -width - Theme.spaceXL
    y: -height - Theme.spaceXL
    width: root.dragPreviewSize.width
    height: root.dragPreviewSize.height
    visible: root.dragPreviewIcons.length > 1

    Repeater {
      model: root.dragPreviewIcons

      delegate: IconImage {
        required property var modelData
        required property int index
        x: index * root.dragPreviewOffset
        y: index * root.dragPreviewOffset
        z: index
        width: root.desktopIconSize
        height: root.desktopIconSize
        source: modelData
        asynchronous: false
        mipmap: true
      }
    }

    Rectangle {
      visible: root.dragPreviewIcons.length > 1
      x: parent.width - width
      y: parent.height - height
      width: root.dragPreviewBadgeWidth
      height: Math.max(Theme.iconSizeSmall, Theme.fontSizeSmall + Theme.spaceXS)
      radius: Theme.pillRadius
      color: Theme.primary
      border.width: 1
      border.color: Theme.surface

      Text {
        anchors.fill: parent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: String(root.dragPreviewIcons.length)
        color: Theme.primaryText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
      }
    }
  }

  MouseArea {
    id: marqueeMouse
    anchors.fill: parent
    enabled: !DesktopService.pointerRoutesToWallpaper
      || DesktopService.contextMenuOpen
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    z: DesktopService.contextMenuOpen ? 5 : 0
    property point pressPoint: Qt.point(0, 0)
    property bool movedForSelection: false

    onPressed: function(mouse) {
      root.dropTargetPath = ""
      if (mouse.button !== Qt.LeftButton)
        return
      pressPoint = Qt.point(mouse.x, mouse.y)
      movedForSelection = false
      root.marqueeAdditive = (mouse.modifiers & Qt.ControlModifier) !== 0
        || (mouse.modifiers & Qt.MetaModifier) !== 0
      root.marqueeBaseSelection = root.marqueeAdditive
        ? DesktopService.selectedPaths.slice() : []
      if (!root.marqueeAdditive)
        DesktopService.clearSelection()
    }
    onPositionChanged: function(mouse) {
      if (!pressed || (mouse.buttons & Qt.LeftButton) === 0)
        return
      const distance = Math.sqrt(
        Math.pow(mouse.x - pressPoint.x, 2)
        + Math.pow(mouse.y - pressPoint.y, 2)
      )
      if (distance >= Qt.styleHints.startDragDistance)
        movedForSelection = true
      if (movedForSelection)
        root.updateMarquee(mouse.x, mouse.y)
    }
    onReleased: {
      if (movedForSelection)
        root.marqueeVisible = false
    }
    onClicked: function(mouse) {
      if (mouse.button === Qt.RightButton)
        root.handleBackgroundClick(mouse)
      else if (mouse.button === Qt.LeftButton && !movedForSelection)
        root.handleBackgroundClick(mouse)
    }
  }

  MouseArea {
    anchors.fill: parent
    enabled: DesktopService.pointerRoutesToWallpaper
      && !DesktopService.contextMenuOpen
    acceptedButtons: Qt.RightButton
    onClicked: function(mouse) {
      root.handleBackgroundClick(mouse)
    }
  }

  DropArea {
    anchors.fill: parent
    enabled: !DesktopService.pointerRoutesToWallpaper
    keys: ["text/uri-list"]

    onEntered: function(drag) {
      root.updateDropTarget(drag.x, drag.y)
      root.updateIconDragAt(drag.x, drag.y, drag.source)
      drag.accepted = true
    }
    onPositionChanged: function(drag) {
      root.updateDropTarget(drag.x, drag.y)
      root.updateIconDragAt(drag.x, drag.y, drag.source)
    }
    onExited: root.dropTargetPath = ""
    onDropped: function(drop) {
      root.handleDrop(drop)
      root.dropTargetPath = ""
    }
  }

  Rectangle {
    visible: root.marqueeVisible
    x: root.marqueeRect.x
    y: root.marqueeRect.y
    width: root.marqueeRect.width
    height: root.marqueeRect.height
    color: Theme.withAlpha(Theme.primary, 0.14)
    border.width: 1
    border.color: Theme.withAlpha(Theme.primary, 0.7)
    z: 1
  }

  Repeater {
    model: SettingsData.desktopIconsVisible ? DesktopService.entries : []

    delegate: Item {
      id: desktopIcon
      required property var modelData
      required property int index
      readonly property string desktopPath: modelData.path
      width: root.iconCellWidth
      height: root.iconCellHeight
      z: DesktopService.dragOrigins[modelData.path] !== undefined ? 2 : 0
      x: root.positionFor(modelData.path, index).x
      y: root.positionFor(modelData.path, index).y

      Rectangle {
        anchors.fill: parent
        radius: Theme.hoverRadius
        color: root.dropTargetPath === desktopIcon.modelData.path
          ? Theme.withAlpha(Theme.primary, 0.3)
          : DesktopService.selectedPaths.indexOf(
          desktopIcon.modelData.path
        ) >= 0
          ? Theme.withAlpha(Theme.primary, 0.24)
          : iconMouse.containsMouse
            ? Theme.withAlpha(Theme.surfaceText, 0.1) : "transparent"
        border.width: DesktopService.selectedPaths.indexOf(
          desktopIcon.modelData.path
        ) >= 0 ? 1 : 0
        border.color: Theme.withAlpha(Theme.primary, 0.5)
      }

      IconImage {
        anchors.top: parent.top
        anchors.topMargin: Theme.spaceS
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.desktopIconSize
        height: root.desktopIconSize
        source: DesktopService.iconSource(
          DesktopService.iconNameFor(desktopIcon.modelData)
        )
        asynchronous: true
        mipmap: true
      }

      Text {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.spaceXS
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        maximumLineCount: 2
        wrapMode: Text.Wrap
        elide: Text.ElideRight
        text: root.displayName(desktopIcon.modelData)
        color: Theme.surfaceText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        style: Text.Outline
        styleColor: Theme.withAlpha(Theme.scrim, 0.8)
      }

      FileView {
        id: launcherFile
        path: desktopIcon.modelData.isDesktopEntry
          ? desktopIcon.modelData.path : ""
        watchChanges: false
        onLoaded: DesktopService.registerDesktopEntry(
          desktopIcon.modelData.path,
          launcherFile.text()
        )
      }

      readonly property point dragHotSpot: root.dragPreviewHotSpot

      Drag.source: desktopIcon
      Drag.active: iconMouse.dragStarted
      Drag.imageSource: root.dragPreviewImage
        || DesktopService.iconSource(
          DesktopService.iconNameFor(desktopIcon.modelData)
        )
      Drag.imageSourceSize: root.dragPreviewSize
      Drag.keys: ["text/uri-list"]
      Drag.mimeData: ({
        "text/uri-list": DesktopService.dragUriList()
      })
      Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
      Drag.dragType: Drag.Automatic
      Drag.hotSpot: desktopIcon.dragHotSpot
      Drag.onDragFinished: function(dropAction) {
        if (Object.keys(DesktopService.dragOrigins).length > 0)
          DesktopService.finishIconDrag({}, false)
        iconMouse.dragStarted = false
        iconMouse.preparingDrag = false
        iconMouse.pointerPressed = false
        root.dropTargetPath = ""
        root.dragPreviewImage = ""
        root.dragPreviewIcons = []
        if (dropAction === Qt.MoveAction)
          DesktopService.refresh()
      }

      MouseArea {
        id: iconMouse
        anchors.fill: parent
        enabled: !DesktopService.pointerRoutesToWallpaper
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point pressHotSpot: Qt.point(0, 0)
        property bool dragStarted: false
        property bool preparingDrag: false
        property bool pointerPressed: false

        onPressed: function(mouse) {
          root.dropTargetPath = ""
          if (mouse.button === Qt.RightButton) {
            const point = desktopIcon.mapToItem(root, mouse.x, mouse.y)
            root.openContextMenu(
              point.x, point.y, desktopIcon.modelData.path
            )
            return
          }
          if (mouse.button !== Qt.LeftButton)
            return

          pointerPressed = true
          const wasSelected = DesktopService.selectedPaths.indexOf(
            desktopIcon.modelData.path
          ) >= 0
          const hasSelectionModifier =
            (mouse.modifiers & Qt.ControlModifier) !== 0
            || (mouse.modifiers & Qt.MetaModifier) !== 0
            || (mouse.modifiers & Qt.ShiftModifier) !== 0
          if (hasSelectionModifier || !wasSelected)
            DesktopService.selectEntry(
              desktopIcon.modelData.path, mouse.modifiers
            )
          else
            DesktopService.selectedPath = desktopIcon.modelData.path
          pressHotSpot = Qt.point(mouse.x, mouse.y)
          dragStarted = false
        }
        onPositionChanged: function(mouse) {
          if (!pressed || (mouse.buttons & Qt.LeftButton) === 0
              || preparingDrag
              || DesktopService.selectedPaths.indexOf(
                desktopIcon.modelData.path
              ) < 0)
            return
          const deltaX = mouse.x - pressHotSpot.x
          const deltaY = mouse.y - pressHotSpot.y
          const distance = Math.sqrt(
            deltaX * deltaX + deltaY * deltaY
          )
          if (!dragStarted && distance >= Qt.styleHints.startDragDistance) {
            preparingDrag = true
            root.beginIconDrag(desktopIcon.modelData.path, function() {
              iconMouse.preparingDrag = false
              if (iconMouse.pointerPressed
                  && Object.keys(DesktopService.dragOrigins).length > 0)
                iconMouse.dragStarted = true
              else {
                DesktopService.finishIconDrag({}, false)
                root.dragPreviewImage = ""
                root.dragPreviewIcons = []
              }
            })
          }
        }
        onReleased: {
          pointerPressed = false
          if (preparingDrag) {
            preparingDrag = false
            DesktopService.finishIconDrag({}, false)
            root.dragPreviewImage = ""
            root.dragPreviewIcons = []
          }
        }
        onCanceled: {
          pointerPressed = false
          if (desktopIcon.Drag.active)
            return
          preparingDrag = false
          if (dragStarted)
            DesktopService.finishIconDrag({}, false)
          dragStarted = false
        }
        onDoubleClicked: function(mouse) {
          if (mouse.button === Qt.LeftButton)
            DesktopService.openEntry(desktopIcon.modelData)
        }
      }
    }
  }

  Rectangle {
    id: menuPanel
    visible: DesktopService.contextMenuOpen
      && DesktopService.contextMenuScreen === root.targetScreen
    x: Math.max(Theme.spaceS, Math.min(
      root.width - menuPanel.width - Theme.spaceS,
      DesktopService.contextMenuX
    ))
    y: Math.max(Theme.spaceS, Math.min(
      root.height - menuPanel.height - Theme.spaceS,
      DesktopService.contextMenuY
    ))
    width: Theme.spaceXL * 9
    height: menuColumn.implicitHeight + Theme.spaceS * 2
    radius: Theme.cornerRadius
    color: Theme.withAlpha(
      Theme.surfaceContainer, SettingsData.popupTransparency
    )
    border.width: 1
    border.color: Theme.withAlpha(Theme.outlineVariant, 0.8)
    z: 10

    Column {
      id: menuColumn
      anchors.fill: parent
      anchors.margins: Theme.spaceXS
      spacing: 0

      Repeater {
        model: root.menuEntries

        delegate: Item {
          id: menuItem
          required property var modelData
          width: menuColumn.width
          height: modelData.separator ? Theme.spaceXS : Theme.spaceXL + Theme.spaceXS

          Rectangle {
            visible: menuItem.modelData.separator === true
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Theme.withAlpha(Theme.outlineVariant, 0.7)
          }

          Rectangle {
            visible: menuItem.modelData.separator !== true
            anchors.fill: parent
            radius: Theme.hoverRadius
            color: menuItem.modelData.enabled
              && menuRowMouse.containsMouse
              ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"

            Text {
              anchors.left: parent.left
              anchors.leftMargin: Theme.spaceS
              anchors.right: parent.right
              anchors.rightMargin: menuItem.modelData.action === "icon-theme"
                || menuItem.modelData.action === "icon-size"
                ? Theme.iconSizeSmall + Theme.spaceM : Theme.spaceS
              anchors.verticalCenter: parent.verticalCenter
              text: menuItem.modelData.label || ""
              color: menuItem.modelData.enabled
                ? Theme.surfaceText : Theme.surfaceText_38
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              elide: Text.ElideRight
            }

            DmsIcon {
              visible: menuItem.modelData.action === "icon-theme"
                || menuItem.modelData.action === "icon-size"
                || menuItem.modelData.checked === true
              anchors.right: parent.right
              anchors.rightMargin: Theme.spaceS
              anchors.verticalCenter: parent.verticalCenter
              name: menuItem.modelData.action === "icon-theme"
                || menuItem.modelData.action === "icon-size"
                ? "chevron_right" : "check"
              size: Theme.iconSizeSmall
              color: Theme.primary
            }

            MouseArea {
              id: menuRowMouse
              anchors.fill: parent
              enabled: menuItem.modelData.enabled === true
                && menuItem.modelData.separator !== true
              hoverEnabled: true
              cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
              onClicked: root.activateMenuAction(menuItem.modelData.action)
            }
          }
        }
      }

      Text {
        visible: DesktopService.error !== ""
        width: menuColumn.width - Theme.spaceS * 2
        leftPadding: Theme.spaceS
        rightPadding: Theme.spaceS
        topPadding: Theme.spaceXS
        bottomPadding: Theme.spaceXS
        text: DesktopService.error
        color: Theme.error
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        wrapMode: Text.Wrap
      }
    }
  }

  Rectangle {
    id: submenuPanel
    visible: menuPanel.visible && DesktopService.contextSubmenu !== ""
    width: menuPanel.width
    height: Math.min(
      Theme.spaceXL * 10,
      root.submenuEntries.length * (Theme.spaceXL + Theme.spaceXS)
        + Theme.spaceS * 2
    )
    x: menuPanel.x + menuPanel.width + width + Theme.spaceXS
      <= root.width - Theme.spaceS
      ? menuPanel.x + menuPanel.width + Theme.spaceXS
      : menuPanel.x - width - Theme.spaceXS
    y: Math.max(Theme.spaceS, Math.min(
      root.height - height - Theme.spaceS, menuPanel.y
    ))
    radius: Theme.cornerRadius
    color: Theme.withAlpha(
      Theme.surfaceContainer, SettingsData.popupTransparency
    )
    border.width: 1
    border.color: Theme.withAlpha(Theme.outlineVariant, 0.8)
    z: 11

    ListView {
      id: submenuList
      anchors.fill: parent
      anchors.margins: Theme.spaceXS
      clip: true
      model: root.submenuEntries
      highlightFollowsCurrentItem: false

      delegate: Item {
        id: submenuItem
        required property var modelData
        readonly property bool themeItem:
          DesktopService.contextSubmenu === "theme"
        width: submenuList.width
        height: Theme.spaceXL + Theme.spaceXS

        Rectangle {
          anchors.fill: parent
          radius: Theme.hoverRadius
          color: submenuItem.themeItem
            ? SettingsData.desktopIconTheme === submenuItem.modelData.name
              ? Theme.withAlpha(Theme.primary, 0.18)
              : themeMouse.containsMouse
                ? Theme.withAlpha(Theme.primary, 0.12) : "transparent"
            : !submenuItem.modelData.custom
                && SettingsData.desktopIconSize === submenuItem.modelData.size
            ? Theme.withAlpha(Theme.primary, 0.18)
            : themeMouse.containsMouse
              ? Theme.withAlpha(Theme.primary, 0.12) : "transparent"

          Text {
            anchors.left: parent.left
            anchors.leftMargin: Theme.spaceS
            anchors.right: parent.right
            anchors.rightMargin: Theme.spaceXL
            anchors.verticalCenter: parent.verticalCenter
            text: submenuItem.modelData.label
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
          }

          DmsIcon {
            visible: submenuItem.themeItem
              ? SettingsData.desktopIconTheme === submenuItem.modelData.name
              : !submenuItem.modelData.custom
                && SettingsData.desktopIconSize === submenuItem.modelData.size
            anchors.right: parent.right
            anchors.rightMargin: Theme.spaceS
            anchors.verticalCenter: parent.verticalCenter
            name: "check"
            size: Theme.iconSizeSmall
            color: Theme.primary
          }

          MouseArea {
            id: themeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (submenuItem.themeItem)
                DesktopService.setIconTheme(submenuItem.modelData.name)
              else if (submenuItem.modelData.custom)
                DesktopService.beginIconSizeDialog(root.targetScreen)
              else
                DesktopService.setIconSize(submenuItem.modelData.size)
            }
          }
        }
      }
    }
  }
}
