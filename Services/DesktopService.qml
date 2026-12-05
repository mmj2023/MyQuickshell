pragma Singleton

import QtCore
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common

Singleton {
  id: root

  readonly property string desktopDirectory: {
    const desktopPath = root.localPath(StandardPaths.writableLocation(
      StandardPaths.DesktopLocation
    ))
    if (desktopPath)
      return desktopPath
    return root.localPath(StandardPaths.writableLocation(
      StandardPaths.HomeLocation
    )) + "/Desktop"
  }
  property var entries: []
  property var selectedPaths: []
  property string error: ""
  property string scanError: ""
  property var scanCommand: []
  property var desktopEntryIcons: ({})
  property var desktopEntryDetails: ({})
  property var iconThemeRootPaths: []
  property var iconThemePaths: ({})
  property var iconThemeSearchPaths: []
  property var iconPathMap: ({})
  property var iconThemes: [
    { name: "system", label: qsTr("System Default") }
  ]
  readonly property int minimumIconSize: 1
  readonly property int maximumIconSize: 512
  readonly property var iconSizeOptions: [
    { size: 32, label: qsTr("Small") },
    { size: 48, label: qsTr("Medium") },
    { size: 64, label: qsTr("Large") },
    { size: 96, label: qsTr("Extra Large") },
    { custom: true, label: qsTr("Set Custom Size...") }
  ]
  readonly property int effectiveIconSize: {
    const size = Number(SettingsData.desktopIconSize)
    return Number.isInteger(size) && size >= root.minimumIconSize
      && size <= root.maximumIconSize ? size : 64
  }
  property var iconThemeScanCommand: []
  property var iconLookupCommand: []
  property bool iconLookupPending: false
  property string iconLookupThemeName: ""
  property var dragOrigins: ({})
  property var dragPositions: ({})
  property var fileOperationQueue: []
  property var fileOperationCommand: []
  property var clipboardCommand: []
  property var clipboardReadCommand: []
  property var archiveCommand: []
  property string clipboardReadMime: ""
  property string clipboardDestination: ""
  property string itemDialogMode: ""
  property bool itemDialogOpen: false
  property var itemDialogScreen: null
  property string itemDialogPath: ""
  property string itemDialogValue: ""
  property string itemDialogInfo: ""
  property string itemDialogError: ""
  property string renamePath: ""
  property string pendingRenamePath: ""
  property var pendingDeletePaths: []
  property string pendingFileManagerLocation: ""
  property string createFolderPath: ""
  property string selectionAnchorPath: ""
  property bool contextMenuOpen: false
  property string contextSubmenu: ""
  property var contextMenuScreen: null
  property real contextMenuX: 0
  property real contextMenuY: 0
  property string selectedPath: ""
  readonly property bool pointerRoutesToWallpaper:
    SettingsData.desktopPointerTarget === "wallpaper"

  function localPath(url) {
    return String(url).replace(/^file:\/\//, "")
  }

  Component.onCompleted: {
    Qt.callLater(root.ensureDesktopDirectory)
    Qt.callLater(root.scanIconThemes)
  }

  Connections {
    target: SettingsData
    function onSettingsApplied() {
      root.ensureDesktopDirectory()
      root.loadSelectedIconTheme()
    }
  }

  function scanIconThemes() {
    const roots = StandardPaths.standardLocations(
      StandardPaths.GenericDataLocation
    ).map(path => root.localPath(path) + "/icons")
    roots.push(root.localPath(StandardPaths.writableLocation(
      StandardPaths.HomeLocation
    )) + "/.icons")
    const uniqueRoots = roots.filter((path, index) =>
      roots.indexOf(path) === index
    )
    root.iconThemeRootPaths = uniqueRoots
    root.iconThemeScanCommand = [
      "sh", "-c",
      "for root do [ -d \"$root\" ] || continue; " +
        "find \"$root\" -mindepth 2 -maxdepth 2 -name index.theme " +
        "-printf '%h\\0'; done",
      "desktop-icon-theme-scan"
    ].concat(root.iconThemeRootPaths)
    if (!iconThemeScanProcess.running)
      iconThemeScanProcess.running = true
  }

  function loadSelectedIconTheme() {
    const theme = root.iconThemePaths[SettingsData.desktopIconTheme]
    root.iconThemeSearchPaths = theme ? [theme.path] : []
    root.iconPathMap = ({})
    root.refreshThemeIcons()
  }

  function updateThemeInheritance(text) {
    const selectedTheme = root.iconThemePaths[SettingsData.desktopIconTheme]
    if (!selectedTheme || !selectedTheme.indexPath)
      return

    let inIconThemeSection = false
    let inheritedThemes = []
    const lines = String(text || "").split("\n")
    for (const line of lines) {
      const value = line.trim()
      if (value.startsWith("["))
        inIconThemeSection = value === "[Icon Theme]"
      else if (inIconThemeSection && value.startsWith("Inherits=")) {
        inheritedThemes = value.slice("Inherits=".length).split(",")
          .map(name => name.trim()).filter(name => name !== "")
        break
      }
    }

    const paths = [selectedTheme.path]
    for (const themeName of inheritedThemes) {
      const theme = root.iconThemePaths[themeName]
      if (theme && paths.indexOf(theme.path) < 0)
        paths.push(theme.path)
    }
    root.iconThemeSearchPaths = paths
    root.refreshThemeIcons()
  }

  function setIconTheme(themeName) {
    if (!root.iconThemes.some(theme => theme.name === themeName)
        || SettingsData.desktopIconTheme === themeName)
      return
    SettingsData.set("desktopIconTheme", themeName)
    root.loadSelectedIconTheme()
    root.closeContextMenu()
  }

  function setIconSize(size) {
    const value = Number(size)
    if (!Number.isInteger(value) || value < root.minimumIconSize
        || value > root.maximumIconSize
        || SettingsData.desktopIconSize === value)
      return
    SettingsData.set("desktopIconSize", value)
    root.closeContextMenu()
  }

  function beginIconSizeDialog(screen) {
    root.itemDialogMode = "icon-size"
    root.itemDialogScreen = screen
    root.itemDialogValue = String(root.effectiveIconSize)
    root.itemDialogError = ""
    root.itemDialogOpen = true
    root.closeContextMenu()
  }

  function submitIconSize(value) {
    const size = Number(String(value).trim())
    if (!Number.isInteger(size) || size < root.minimumIconSize
        || size > root.maximumIconSize) {
      root.itemDialogError = qsTr("Enter a whole number from %1 to %2.")
        .arg(root.minimumIconSize).arg(root.maximumIconSize)
      return
    }
    SettingsData.set("desktopIconSize", size)
    root.closeItemDialog()
  }

  function parseDesktopEntry(text) {
    let inDesktopEntry = false
    const values = {}
    const lines = String(text || "").split("\n")
    for (const line of lines) {
      const value = line.trim()
      if (value.startsWith("[")) {
        inDesktopEntry = value === "[Desktop Entry]"
        continue
      }
      if (!inDesktopEntry)
        continue
      const separator = value.indexOf("=")
      if (separator <= 0)
        continue
      const key = value.slice(0, separator)
      if (["Icon", "Type", "Exec", "URL"].indexOf(key) >= 0)
        values[key] = value.slice(separator + 1).trim()
    }

    const exec = values.Exec || ""
    const executableMatch = exec.match(
      /^\s*(?:"([^"]+)"|'([^']+)'|([^\s]+))/
    )
    const executable = executableMatch
      ? (executableMatch[1] || executableMatch[2] || executableMatch[3])
        .split("/").pop().toLowerCase()
      : ""
    const fileManagerCommands = [
      "pcmanfm", "pcmanfm-qt", "thunar", "dolphin", "nautilus",
      "nemo", "caja", "spacefm", "xfe", "krusader"
    ]
    const isFileManager = fileManagerCommands.indexOf(executable) >= 0
    let target = values.Type === "Link" ? values.URL || "" : ""
    if (!target && isFileManager && executableMatch) {
      const argumentsText = exec.slice(executableMatch[0].length)
      const uriMatch = argumentsText.match(
        /(?:^|\s)([A-Za-z][A-Za-z0-9+.-]*:\/\/[^\s"']+)/
      )
      const pathMatch = argumentsText.match(
        /(?:^|\s)(?:"([^"]+)"|'([^']+)'|(\/[^\s"']+))/
      )
      target = uriMatch
        ? uriMatch[1]
        : pathMatch ? pathMatch[1] || pathMatch[2] || pathMatch[3] : ""
    }
    return {
      icon: values.Icon || "",
      type: values.Type || "",
      exec: exec,
      url: values.URL || "",
      isFileManager: isFileManager,
      target: target
    }
  }

  function registerDesktopEntry(path, text) {
    const details = root.parseDesktopEntry(text)
    const entries = Object.assign({}, root.desktopEntryDetails)
    entries[path] = details
    root.desktopEntryDetails = entries
    const icons = Object.assign({}, root.desktopEntryIcons)
    if (details.icon)
      icons[path] = details.icon
    else
      delete icons[path]
    root.desktopEntryIcons = icons
    root.refreshThemeIcons()
  }

  function iconNameFor(entry) {
    if (entry.isDirectory)
      return "folder"
    if (entry.isDesktopEntry)
      return root.desktopEntryIcons[entry.path] || "application-x-executable"
    const extension = entry.name.toLowerCase().split(".").pop()
    if (["png", "jpg", "jpeg", "webp", "gif", "avif"].indexOf(extension) >= 0)
      return "image-x-generic"
    if (["mp4", "mkv", "webm", "mov", "avi"].indexOf(extension) >= 0)
      return "video-x-generic"
    if (["mp3", "ogg", "flac", "wav", "opus"].indexOf(extension) >= 0)
      return "audio-x-generic"
    if (["zip", "7z", "rar", "tar", "gz"].indexOf(extension) >= 0)
      return "package-x-generic"
    return "text-plain"
  }

  function iconSource(iconName) {
    const name = String(iconName || "").trim()
    if (name.startsWith("file://"))
      return name
    if (name.startsWith("/"))
      return "file://" + encodeURI(name).replace(/#/g, "%23")
    const customPath = root.iconPathMap[name]
    if (customPath)
      return "file://" + encodeURI(customPath).replace(/#/g, "%23")
    return Theme.themedIconPath(name)
      || Theme.themedIconPath("application-x-executable")
  }

  function refreshThemeIcons() {
    if (SettingsData.desktopIconTheme === "system"
        || root.iconThemeSearchPaths.length === 0) {
      root.iconPathMap = ({})
      return
    }
    if (iconLookupProcess.running) {
      root.iconLookupPending = true
      return
    }

    const names = [
      "folder", "application-x-executable", "image-x-generic",
      "video-x-generic", "audio-x-generic", "package-x-generic",
      "text-plain"
    ]
    for (const path in root.desktopEntryIcons)
      names.push(root.desktopEntryIcons[path])
    const uniqueNames = names.filter((name, index) =>
      names.indexOf(name) === index && /^[A-Za-z0-9._+-]+$/.test(name)
    )
    if (uniqueNames.length === 0)
      return

    const command = ["find"].concat(root.iconThemeSearchPaths, [
      "(", "-type", "f", "-o", "-type", "l", ")", "-a", "("
    ])
    let conditionCount = 0
    const extensions = [".svg", ".svgz", ".png", ".xpm", ".webp"]
    for (const name of uniqueNames) {
      const candidates = name.match(/\.(svgz?|png|xpm|webp)$/i)
        ? [name] : extensions.map(extension => name + extension)
      for (const candidate of candidates) {
        if (conditionCount > 0)
          command.push("-o")
        command.push("-name", candidate)
        conditionCount++
      }
    }
    command.push(")", "-print0")
    root.iconLookupCommand = command
    root.iconLookupThemeName = SettingsData.desktopIconTheme
    root.iconLookupPending = false
    iconLookupProcess.running = true
  }

  function iconPathScore(path) {
    let score = 0
    for (let index = 0; index < root.iconThemeSearchPaths.length; index++) {
      if (path.startsWith(root.iconThemeSearchPaths[index] + "/")) {
        score += (root.iconThemeSearchPaths.length - index) * 10000
        break
      }
    }
    if (path.indexOf("/scalable/") >= 0)
      score += 1000
    if (/\.svgz?$/i.test(path))
      score += 500
    else if (/\.png$/i.test(path))
      score += 300
    else if (/\.webp$/i.test(path))
      score += 200
    const size = path.match(/\/([0-9]+)x[0-9]+\//)
    if (size)
      score -= Math.abs(Number(size[1]) - 64)
    return score
  }

  function updateIconPathMap(output) {
    const names = [
      "folder", "application-x-executable", "image-x-generic",
      "video-x-generic", "audio-x-generic", "package-x-generic",
      "text-plain"
    ]
    for (const path in root.desktopEntryIcons)
      names.push(root.desktopEntryIcons[path])

    const paths = String(output || "").split("\u0000")
    const iconPaths = {}
    for (const path of paths) {
      if (!path)
        continue
      const fileName = path.slice(path.lastIndexOf("/") + 1)
      const iconName = fileName.replace(/\.(svgz?|png|xpm|webp)$/i, "")
      if (names.indexOf(iconName) < 0)
        continue
      if (!iconPaths[iconName]
          || root.iconPathScore(path) > root.iconPathScore(iconPaths[iconName]))
        iconPaths[iconName] = path
    }
    root.iconPathMap = iconPaths
  }

  function ensureDesktopDirectory() {
    if (!ensureDirectoryProcess.running)
      ensureDirectoryProcess.running = true
  }

  function refresh() {
    if (scanProcess.running)
      return
    root.scanError = ""
    root.scanCommand = [
      "find", root.desktopDirectory,
      "-mindepth", "1", "-maxdepth", "1", "!", "-name", ".*",
      "-printf", "%f\\0%y\\0"
    ]
    scanProcess.running = true
  }

  function parsedEntries(output) {
    const values = String(output).split("\u0000")
    const result = []
    for (let index = 0; index + 1 < values.length; index += 2) {
      const name = values[index]
      const type = values[index + 1]
      if (!name || name === "." || name === "..")
        continue
      result.push({
        name: name,
        path: root.desktopDirectory + "/" + name,
        isDirectory: type === "d",
        isDesktopEntry: name.toLowerCase().endsWith(".desktop")
      })
    }
    return result.sort(function(left, right) {
      if (left.isDirectory !== right.isDirectory)
        return left.isDirectory ? -1 : 1
      return left.name.localeCompare(right.name)
    })
  }

  function openEntry(entry) {
    if (!entry || openProcess.running || defaultFileManagerProcess.running)
      return
    root.error = ""
    const details = root.desktopEntryDetails[entry.path]
    const location = entry.isDesktopEntry && details
      ? details.target : ""
    if (location && details && details.isFileManager) {
      root.pendingFileManagerLocation = location
      defaultFileManagerProcess.running = true
      return
    }
    openProcess.command = location
      ? ["xdg-open", location]
      : entry.isDesktopEntry
        ? ["gio", "launch", entry.path]
        : ["xdg-open", entry.path]
    openProcess.running = true
  }

  function openInDefaultFileBrowser(entry) {
    if (!entry || defaultFileManagerProcess.running || openProcess.running)
      return
    const details = root.desktopEntryDetails[entry.path]
    const location = entry.isDesktopEntry && details
        && details.isFileManager && details.target
      ? details.target
      : entry.isDirectory ? entry.path : root.desktopDirectory
    root.pendingFileManagerLocation = location
    defaultFileManagerProcess.running = true
  }

  function launchDefaultFileManager(desktopId) {
    const id = String(desktopId || "").trim()
    const segments = id.split("/")
    if (!id.endsWith(".desktop") || id.startsWith("/")
        || segments.some(segment => segment === "" || segment === "..")) {
      root.error = qsTr("Could not identify the default file browser.")
      console.warn(root.error)
      return
    }

    const desktopFile = root.localPath(StandardPaths.locate(
      StandardPaths.GenericDataLocation, "applications/" + id
    ))
    if (!desktopFile) {
      root.error = qsTr("Could not find the default file browser launcher.")
      console.warn(root.error + " " + id)
      return
    }

    openProcess.command = [
      "gio", "launch", desktopFile, root.pendingFileManagerLocation
    ]
    root.pendingFileManagerLocation = ""
    openProcess.running = true
  }

  function isArchive(entry) {
    return !!entry && !entry.isDirectory
      && /\.(7z|arj|bz2|cab|cpio|deb|gz|iso|lz|lz4|lzma|rar|tar|tbz2?|tgz|txz|xz|zip|zst)$/i
        .test(entry.name)
  }

  function contextSelectionPaths() {
    const selected = root.selectedPaths.length > 0
      ? root.selectedPaths.slice()
      : root.selectedPath ? [root.selectedPath] : []
    return selected.filter((path, index) =>
      selected.indexOf(path) === index
        && root.entries.some(entry => entry.path === path)
    )
  }

  function copySelection(cut) {
    if (clipboardWriteProcess.running)
      return
    const paths = root.contextSelectionPaths()
    if (paths.length === 0)
      return
    const operation = cut ? "cut" : "copy"
    const payload = operation + "\n"
      + paths.map(path => root.fileUri(path)).join("\n") + "\n"
    root.clipboardCommand = [
      "sh", "-c", "printf '%s' \"$1\" | wl-copy --type \"$2\"",
      "desktop-file-clipboard", payload, "x-special/gnome-copied-files"
    ]
    clipboardWriteProcess.running = true
    root.closeContextMenu()
  }

  function pasteInto(location) {
    if (clipboardReadProcess.running || !location)
      return
    root.clipboardDestination = location
    root.clipboardReadMime = "x-special/gnome-copied-files"
    root.clipboardReadCommand = [
      "wl-paste", "--type", root.clipboardReadMime
    ]
    clipboardReadProcess.running = true
    root.closeContextMenu()
  }

  function finishClipboardPaste(output) {
    const lines = String(output || "").split(/[\r\n]+/)
      .map(line => line.trim()).filter(line => line !== "")
    let action = "copy"
    if (root.clipboardReadMime === "x-special/gnome-copied-files")
      action = lines.shift() || ""
    const uris = lines.filter(uri => !uri.startsWith("#"))
    if ((action !== "copy" && action !== "cut") || uris.length === 0) {
      root.error = qsTr("The clipboard does not contain copied files.")
      console.warn(root.error)
      return
    }

    root.enqueueFileOperation([
      "gio", action === "cut" ? "move" : "copy"
    ].concat(uris, [root.clipboardDestination]))
    root.clipboardDestination = ""
  }

  function openItemProperties(path, screen) {
    if (!path || propertiesProcess.running)
      return
    root.itemDialogMode = "properties"
    root.itemDialogOpen = false
    root.itemDialogScreen = screen
    root.itemDialogPath = path
    root.itemDialogInfo = ""
    root.itemDialogError = ""
    propertiesProcess.command = ["gio", "info", path]
    propertiesProcess.running = true
    root.closeContextMenu()
  }

  function beginRename(path, screen) {
    if (!path || renameProcess.running)
      return
    root.renamePath = path
    root.itemDialogMode = "rename"
    root.itemDialogScreen = screen
    root.itemDialogPath = path
    root.itemDialogValue = path.slice(path.lastIndexOf("/") + 1)
    root.itemDialogError = ""
    root.itemDialogOpen = true
    root.closeContextMenu()
  }

  function submitRename(value) {
    if (renameProcess.running || root.itemDialogMode !== "rename")
      return
    const name = String(value)
    if (name.trim() === "" || name === "." || name === ".."
        || name.indexOf("/") >= 0 || name.indexOf("\u0000") >= 0) {
      root.itemDialogError = qsTr("Enter a valid file name.")
      return
    }

    const oldName = root.renamePath.slice(root.renamePath.lastIndexOf("/") + 1)
    if (name === oldName) {
      root.closeItemDialog()
      return
    }
    if (root.entries.some(entry => entry.path !== root.renamePath
        && entry.name === name)) {
      root.itemDialogError = qsTr("An item with that name already exists.")
      return
    }

    root.itemDialogError = ""
    root.pendingRenamePath = root.renamePath.slice(
      0, root.renamePath.lastIndexOf("/") + 1
    ) + name
    renameProcess.command = ["gio", "rename", root.renamePath, name]
    renameProcess.running = true
  }

  function moveSelectionToTrash() {
    const paths = root.contextSelectionPaths()
    if (paths.length === 0)
      return
    root.enqueueFileOperation(["gio", "trash"].concat(paths))
    root.closeContextMenu()
  }

  function confirmPermanentDelete(screen) {
    const paths = root.contextSelectionPaths()
    if (paths.length === 0)
      return
    root.pendingDeletePaths = paths
    root.itemDialogMode = "delete"
    root.itemDialogScreen = screen
    root.itemDialogPath = paths.length === 1
      ? paths[0] : qsTr("%1 selected items").arg(paths.length)
    root.itemDialogError = ""
    root.itemDialogOpen = true
    root.closeContextMenu()
  }

  function deleteSelectionPermanently() {
    if (root.pendingDeletePaths.length === 0)
      return
    root.enqueueFileOperation(
      ["rm", "-r", "--"].concat(root.pendingDeletePaths)
    )
    root.closeItemDialog()
  }

  function closeItemDialog() {
    root.itemDialogOpen = false
    root.itemDialogMode = ""
    root.itemDialogError = ""
    root.pendingDeletePaths = []
  }

  function extractArchive(path, mode) {
    if (!path || archiveProcess.running)
      return
    root.archiveCommand = mode === "here"
      ? ["file-roller", "--extract-here", path]
      : ["file-roller", "--extract", path]
    archiveProcess.running = true
    root.closeContextMenu()
  }

  function openArchive(path) {
    if (!path || openProcess.running)
      return
    openProcess.command = ["xdg-open", path]
    openProcess.running = true
    root.closeContextMenu()
  }

  function fileUri(path) {
    return "file://" + String(path).split("/")
      .map(segment => encodeURIComponent(segment)).join("/")
  }

  function dragUriList() {
    const paths = root.selectedPaths.length > 0
      ? root.selectedPaths : root.selectedPath ? [root.selectedPath] : []
    return paths.map(path => root.fileUri(path)).join("\r\n") + "\r\n"
  }

  function isDesktopDragSource(source) {
    return source && typeof source.desktopPath === "string"
      && root.dragOrigins[source.desktopPath] !== undefined
  }

  function urisFromDrop(drop) {
    const uris = []
    const urls = drop.urls || []
    for (const url of urls) {
      const value = typeof url === "string" ? url : url.toString()
      if (value && uris.indexOf(value) < 0)
        uris.push(value)
    }
    if (uris.length > 0)
      return uris

    const data = drop.getDataAsString("text/uri-list")
    for (const line of String(data || "").split(/[\r\n]+/)) {
      const value = line.trim()
      if (!value || value.startsWith("#"))
        continue
      if (uris.indexOf(value) < 0)
        uris.push(value)
    }
    return uris
  }

  function dropTargetForEntry(entry) {
    if (!entry)
      return null
    if (entry.isDirectory)
      return { kind: "folder", location: entry.path }

    const details = root.desktopEntryDetails[entry.path]
    if (!details)
      return null
    const target = String(details.target || "")
    if (/^trash:/i.test(target))
      return { kind: "trash", location: target }
    if (/^file:\/\//i.test(target) || target.startsWith("/"))
      return { kind: "folder", location: target }
    if (details.isFileManager)
      return null
    if (details.type === "Application")
      return { kind: "application", path: entry.path }
    return null
  }

  function acceptedDropAction(drop, preferCopyOnly) {
    const supported = drop.supportedActions
    if (preferCopyOnly)
      return (supported & Qt.CopyAction) !== 0
        ? Qt.CopyAction : Qt.IgnoreAction
    if (drop.proposedAction === Qt.MoveAction
        && (supported & Qt.MoveAction) !== 0)
      return Qt.MoveAction
    if (drop.proposedAction === Qt.CopyAction
        && (supported & Qt.CopyAction) !== 0)
      return Qt.CopyAction
    if ((supported & Qt.CopyAction) !== 0)
      return Qt.CopyAction
    if ((supported & Qt.MoveAction) !== 0)
      return Qt.MoveAction
    return Qt.IgnoreAction
  }

  function enqueueFileOperation(command) {
    root.error = ""
    root.fileOperationQueue = root.fileOperationQueue.concat([command])
    root.runNextFileOperation()
  }

  function runNextFileOperation() {
    if (fileOperationProcess.running || root.fileOperationQueue.length === 0)
      return
    const queue = root.fileOperationQueue.slice()
    root.fileOperationCommand = queue.shift()
    root.fileOperationQueue = queue
    fileOperationProcess.running = true
  }

  function performDrop(uris, targetEntry, drop) {
    if (!uris || uris.length === 0)
      return Qt.IgnoreAction
    const target = targetEntry
      ? root.dropTargetForEntry(targetEntry)
      : { kind: "folder", location: root.desktopDirectory }
    if (!target)
      return Qt.IgnoreAction

    if (target.kind === "application") {
      const action = root.acceptedDropAction(drop, true)
      if (action === Qt.IgnoreAction)
        return action
      root.enqueueFileOperation(
        ["gio", "launch", target.path].concat(uris)
      )
      return action
    }

    let action
    let command
    if (target.kind === "trash") {
      if ((drop.supportedActions & Qt.MoveAction) === 0)
        return Qt.IgnoreAction
      action = Qt.MoveAction
      command = ["gio", "trash"].concat(uris)
    } else {
      action = root.acceptedDropAction(drop, false)
      if (action === Qt.IgnoreAction)
        return action
      command = ["gio", action === Qt.MoveAction ? "move" : "copy"]
        .concat(uris, [target.location])
    }
    root.enqueueFileOperation(command)
    return action
  }

  function openDesktopFolder() {
    if (openProcess.running)
      return
    root.error = ""
    openProcess.command = ["xdg-open", root.desktopDirectory]
    openProcess.running = true
  }

  function createFolder() {
    if (createFolderProcess.running)
      return
    const names = root.entries.map(entry => entry.name)
    let name = qsTr("New Folder")
    let suffix = 2
    while (names.indexOf(name) >= 0) {
      name = qsTr("New Folder %1").arg(suffix)
      suffix++
    }
    root.createFolderPath = root.desktopDirectory + "/" + name
    createFolderProcess.running = true
  }

  function showContextMenu(screen, x, y, selectedPath) {
    root.contextMenuScreen = screen
    root.contextMenuX = x
    root.contextMenuY = y
    root.contextSubmenu = ""
    const path = String(selectedPath || "")
    if (path) {
      if (root.selectedPaths.indexOf(path) < 0) {
        root.selectedPaths = [path]
        root.selectionAnchorPath = path
      }
      root.selectedPath = path
    } else {
      root.clearSelection()
    }
    root.contextMenuOpen = true
  }

  function closeContextMenu() {
    root.contextMenuOpen = false
    root.contextSubmenu = ""
  }

  function clearSelection() {
    root.selectedPaths = []
    root.selectedPath = ""
    root.selectionAnchorPath = ""
  }

  function selectEntry(path, modifiers) {
    const index = root.entries.findIndex(entry => entry.path === path)
    if (index < 0)
      return
    const additive = (modifiers & Qt.ControlModifier) !== 0
      || (modifiers & Qt.MetaModifier) !== 0
    const range = (modifiers & Qt.ShiftModifier) !== 0
    let selected = root.selectedPaths.slice()

    if (range) {
      const anchorIndex = root.entries.findIndex(
        entry => entry.path === root.selectionAnchorPath
      )
      if (anchorIndex >= 0) {
        if (!additive)
          selected = []
        const first = Math.min(anchorIndex, index)
        const last = Math.max(anchorIndex, index)
        for (let itemIndex = first; itemIndex <= last; itemIndex++) {
          const itemPath = root.entries[itemIndex].path
          if (selected.indexOf(itemPath) < 0)
            selected.push(itemPath)
        }
      } else {
        selected = [path]
        root.selectionAnchorPath = path
      }
    } else if (additive) {
      const selectedIndex = selected.indexOf(path)
      if (selectedIndex >= 0)
        selected.splice(selectedIndex, 1)
      else
        selected.push(path)
      root.selectionAnchorPath = path
    } else if (selected.indexOf(path) < 0) {
      selected = [path]
      root.selectionAnchorPath = path
    }

    root.selectedPaths = selected
    root.selectedPath = selected.indexOf(path) >= 0
      ? path : selected[selected.length - 1] || ""
  }

  function beginIconDrag(positions) {
    root.dragOrigins = Object.assign({}, positions)
    root.dragPositions = Object.assign({}, positions)
  }

  function finishIconDrag(positions, savePositions) {
    if (savePositions && positions && Object.keys(positions).length > 0) {
      const savedPositions = Object.assign(
        {}, SettingsData.desktopIconPositions || {}
      )
      const cellWidth = Math.max(
        Theme.spaceXL * 3, root.effectiveIconSize + Theme.spaceM * 2
      )
      const cellHeight = root.effectiveIconSize
        + Theme.fontSizeSmall * 2 + Theme.spaceXL
      for (const path in positions) {
        savedPositions[path] = {
          column: Math.round(
            (positions[path].x - Theme.spaceM) / (cellWidth + Theme.spaceS)
          ),
          row: Math.round(
            (positions[path].y - Theme.spaceXL * 2)
              / (cellHeight + Theme.spaceS)
          )
        }
      }
      SettingsData.set("desktopIconPositions", savedPositions)
    }
    root.dragOrigins = ({})
    root.dragPositions = ({})
  }

  function setPointerTarget(target) {
    if (target !== "desktop" && target !== "wallpaper")
      return
    if (target === "wallpaper")
      root.clearSelection()
    SettingsData.set("desktopPointerTarget", target)
    root.closeContextMenu()
  }

  function toggleDesktopIcons() {
    SettingsData.set("desktopIconsVisible", !SettingsData.desktopIconsVisible)
    root.closeContextMenu()
  }

  Process {
    id: ensureDirectoryProcess
    command: ["mkdir", "-p", "--", root.desktopDirectory]

    stderr: StdioCollector {
      id: ensureDirectoryError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.error = ensureDirectoryError.text.trim()
          || qsTr("Could not create the Desktop folder.")
        return
      }
      root.error = ""
      root.refresh()
    }
  }

  Process {
    id: iconThemeScanProcess
    command: root.iconThemeScanCommand

    stdout: StdioCollector {
      waitForEnd: true
      id: iconThemeOutput
    }

    stderr: StdioCollector {
      waitForEnd: true
      id: iconThemeError
    }

    onExited: function(exitCode) {
      const themePaths = {}
      const paths = String(iconThemeOutput.text || "").split("\u0000")
      for (const indexPath of paths) {
        if (!indexPath)
          continue
        const separator = indexPath.lastIndexOf("/")
        if (separator <= 0)
          continue
        const path = indexPath.slice(0, separator)
        const name = path.slice(path.lastIndexOf("/") + 1)
        if (!themePaths[name])
          themePaths[name] = { path: path, indexPath: indexPath }
      }
      root.iconThemePaths = themePaths
      const names = Object.keys(themePaths).sort((left, right) =>
        left.localeCompare(right)
      )
      root.iconThemes = [
        { name: "system", label: qsTr("System Default") }
      ].concat(names.map(name => ({ name: name, label: name })))
      if (exitCode === 0 && SettingsData.desktopIconTheme !== "system"
          && !themePaths[SettingsData.desktopIconTheme])
        SettingsData.set("desktopIconTheme", "system")
      if (exitCode !== 0 && iconThemeError.text.trim())
        console.warn("Could not scan all icon themes: " + iconThemeError.text.trim())
      root.loadSelectedIconTheme()
    }
  }

  FileView {
    id: selectedThemeIndexFile
    path: root.iconThemePaths[SettingsData.desktopIconTheme]
      ? root.iconThemePaths[SettingsData.desktopIconTheme].indexPath : ""
    watchChanges: false
    onLoaded: root.updateThemeInheritance(selectedThemeIndexFile.text())
  }

  Process {
    id: iconLookupProcess
    command: root.iconLookupCommand

    stdout: StdioCollector {
      id: iconLookupOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: iconLookupError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (root.iconLookupThemeName === SettingsData.desktopIconTheme) {
        if (exitCode === 0)
          root.updateIconPathMap(iconLookupOutput.text)
        else {
          root.iconPathMap = ({})
          if (iconLookupError.text.trim())
            root.error = iconLookupError.text.trim()
        }
      }
      if (root.iconLookupPending) {
        root.iconLookupPending = false
        Qt.callLater(root.refreshThemeIcons)
      }
    }
  }

  Process {
    id: scanProcess
    command: root.scanCommand

    stdout: StdioCollector {
      id: scanOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: scanErrorOutput
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.error = scanErrorOutput.text.trim()
          || qsTr("Could not read the Desktop folder.")
        return
      }
      root.error = ""
      const entries = root.parsedEntries(scanOutput.text)
      const availablePaths = entries.map(entry => entry.path)
      root.entries = entries
      root.selectedPaths = root.selectedPaths.filter(
        path => availablePaths.indexOf(path) >= 0
      )
      if (availablePaths.indexOf(root.selectedPath) < 0)
        root.selectedPath = root.selectedPaths[
          root.selectedPaths.length - 1
        ] || ""
      if (availablePaths.indexOf(root.selectionAnchorPath) < 0)
        root.selectionAnchorPath = root.selectedPath
    }
  }

  Process {
    id: createFolderProcess
    command: ["mkdir", "--", root.createFolderPath]

    stderr: StdioCollector {
      id: createFolderError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0)
        root.error = createFolderError.text.trim()
          || qsTr("Could not create the folder.")
      else
        root.error = ""
      root.refresh()
    }
  }

  Process {
    id: defaultFileManagerProcess
    command: ["xdg-mime", "query", "default", "inode/directory"]

    stdout: StdioCollector {
      id: defaultFileManagerOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: defaultFileManagerError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.pendingFileManagerLocation = ""
        root.error = defaultFileManagerError.text.trim()
          || qsTr("Could not query the default file browser.")
        console.warn(root.error)
        return
      }
      root.launchDefaultFileManager(defaultFileManagerOutput.text)
    }
  }

  Process {
    id: openProcess
    command: []

    stderr: StdioCollector {
      id: openError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0)
        root.error = openError.text.trim()
          || qsTr("Could not open this desktop item.")
      else
        root.error = ""
    }
  }

  Process {
    id: fileOperationProcess
    command: root.fileOperationCommand

    stderr: StdioCollector {
      id: fileOperationError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.error = fileOperationError.text.trim()
          || qsTr("The file operation failed.")
        console.warn("Desktop file operation failed: " + root.error)
      }
      root.refresh()
      Qt.callLater(root.runNextFileOperation)
    }
  }

  Process {
    id: archiveProcess
    command: root.archiveCommand

    stderr: StdioCollector {
      id: archiveError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.error = archiveError.text.trim()
          || qsTr("Could not extract this archive.")
        console.warn(root.error + " (file-roller is required)")
      } else {
        root.error = ""
      }
      root.refresh()
    }
  }

  Process {
    id: propertiesProcess
    command: []

    stdout: StdioCollector {
      id: propertiesOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: propertiesError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.itemDialogError = propertiesError.text.trim()
          || qsTr("Could not read item properties.")
        root.error = root.itemDialogError
        console.warn(root.itemDialogError)
        return
      }
      root.itemDialogInfo = propertiesOutput.text
      root.itemDialogOpen = true
    }
  }

  Process {
    id: renameProcess
    command: []

    stderr: StdioCollector {
      id: renameError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.itemDialogError = renameError.text.trim()
          || qsTr("Could not rename this item.")
        console.warn(root.itemDialogError)
        return
      }

      const positions = Object.assign(
        {}, SettingsData.desktopIconPositions || {}
      )
      if (positions[root.renamePath]) {
        positions[root.pendingRenamePath] = positions[root.renamePath]
        delete positions[root.renamePath]
        SettingsData.set("desktopIconPositions", positions)
      }
      root.selectedPaths = root.selectedPaths.map(
        path => path === root.renamePath ? root.pendingRenamePath : path
      )
      if (root.selectedPath === root.renamePath)
        root.selectedPath = root.pendingRenamePath
      if (root.selectionAnchorPath === root.renamePath)
        root.selectionAnchorPath = root.pendingRenamePath
      root.closeItemDialog()
      root.error = ""
      root.refresh()
    }
  }

  Process {
    id: clipboardWriteProcess
    command: root.clipboardCommand

    stderr: StdioCollector {
      id: clipboardWriteError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.error = clipboardWriteError.text.trim()
          || qsTr("Could not copy the selected files.")
        console.warn(root.error + " (install wl-clipboard)")
      } else {
        root.error = ""
      }
    }
  }

  Process {
    id: clipboardReadProcess
    command: root.clipboardReadCommand

    stdout: StdioCollector {
      id: clipboardReadOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: clipboardReadError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0
          && root.clipboardReadMime === "x-special/gnome-copied-files") {
        root.clipboardReadMime = "text/uri-list"
        root.clipboardReadCommand = [
          "wl-paste", "--type", root.clipboardReadMime
        ]
        Qt.callLater(function() {
          clipboardReadProcess.running = true
        })
        return
      }
      if (exitCode !== 0) {
        root.error = clipboardReadError.text.trim()
          || qsTr("Could not read file URLs from the clipboard.")
        console.warn(root.error + " (install wl-clipboard)")
        root.clipboardDestination = ""
        return
      }
      root.finishClipboardPaste(clipboardReadOutput.text)
    }
  }

  Timer {
    interval: 3000
    repeat: true
    running: true
    onTriggered: {
      if (Object.keys(root.dragOrigins).length === 0)
        root.refresh()
    }
  }
}
