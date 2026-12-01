pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Common

Singleton {
  id: root

  property bool tmuxFocusLookupPending: false
  property int pendingTmuxClientPid: 0
  property string pendingTmuxClientName: ""
  property var pendingTmuxTarget: null
  property var pendingTmuxPaneContext: null
  property var pendingTmuxHostWindow: null
  property bool pendingTmuxContextWait: false
  property var tmuxPaneContexts: ({})
  property var tmuxPaneContextOrder: []
  property var tmuxContextCaptureQueue: []
  property var tmuxContextCaptureCurrent: null
  property var tmuxContextCaptureResults: ({})

  function normalizedIdentity(value) {
    return String(value || "")
      .replace(/\.desktop$/i, "")
      .toLowerCase()
      .replace(/[^a-z0-9]/g, "")
  }

  function identitiesFor(target) {
    if (!target)
      return []
    const hints = target.hints || ({})
    const desktopEntry = normalizedIdentity(
      target.desktopEntry || hints["desktop-entry"]
    )
    const appName = normalizedIdentity(target.appName)
    const identities = []
    if (desktopEntry)
      identities.push({ value: desktopEntry, allowSuffix: true, rank: 4 })
    if (appName && appName !== desktopEntry)
      identities.push({ value: appName, allowSuffix: false, rank: 2 })
    return identities
  }

  function defaultAction(target) {
    const actions = target && target.actions ? target.actions : []
    for (let index = 0; index < actions.length; index++) {
      const action = actions[index]
      if (action && action.identifier === "default")
        return action
    }
    return null
  }

  function actionsForDisplay(target) {
    const actions = target && target.actions ? target.actions : []
    const result = []
    for (let index = 0; index < actions.length; index++) {
      const action = actions[index]
      if (action && action.identifier !== "default")
        result.push(action)
    }
    return result
  }

  function queueTmuxContextCapture(notification) {
    if (!notification || !SettingsData.notificationFocusTmuxFallback
        || WorkspacesService.backend !== "hyprland")
      return

    const id = String(notification.id)
    if (root.tmuxPaneContexts[id]
        || (root.tmuxContextCaptureCurrent
          && root.tmuxContextCaptureCurrent.id === id)
        || root.tmuxContextCaptureQueue.some(item => item.id === id))
      return

    const queue = root.tmuxContextCaptureQueue.slice()
    queue.push({
      id: id,
      senderPid: Number(notification["senderPid"] || 0)
    })
    root.tmuxContextCaptureQueue = queue
    root.startTmuxContextCapture()
  }

  function startTmuxContextCapture() {
    if (root.tmuxContextCaptureCurrent || root.tmuxContextCaptureQueue.length === 0)
      return

    root.tmuxContextCaptureCurrent = root.tmuxContextCaptureQueue.shift()
    root.tmuxContextCaptureResults = ({
      panes: null,
      clients: null,
      processes: null,
      errors: []
    })
    tmuxContextPanesProcess.running = true
    tmuxContextClientsProcess.running = true
    tmuxContextProcessTreeProcess.running = true
  }

  function handleTmuxContextCapturePart(kind, exitCode, stdout, stderr) {
    if (!root.tmuxContextCaptureCurrent)
      return

    const results = Object.assign({}, root.tmuxContextCaptureResults)
    results[kind] = exitCode === 0 ? String(stdout || "") : ""
    if (exitCode !== 0)
      results.errors = results.errors.concat(kind + ": " + String(stderr || "").trim())
    root.tmuxContextCaptureResults = results

    if (results.panes === null || results.clients === null || results.processes === null)
      return

    const panes = []
    const paneById = ({})
    for (const line of results.panes.split("\n")) {
      const fields = line.trim().split("\t")
      const pid = Number(fields[1])
      if (fields.length < 4 || !/^%\d+$/.test(fields[0])
          || !Number.isSafeInteger(pid) || pid <= 1)
        continue
      const pane = {
        id: fields[0],
        pid: pid,
        sessionId: fields[2],
        windowId: fields[3]
      }
      panes.push(pane)
      paneById[pane.id] = pane
    }

    const clients = []
    for (const line of results.clients.split("\n")) {
      const fields = line.trim().split("\t")
      const pid = Number(fields[0])
      if (fields.length < 3 || !Number.isSafeInteger(pid) || pid <= 1)
        continue
      clients.push({
        pid: pid,
        name: fields[1],
        activePaneId: fields[2]
      })
    }

    const parentByPid = ({})
    for (const line of results.processes.split("\n")) {
      const fields = line.trim().split(/\s+/)
      if (fields.length !== 2)
        continue
      const pid = Number(fields[0])
      const parentPid = Number(fields[1])
      if (Number.isSafeInteger(pid) && pid > 1
          && Number.isSafeInteger(parentPid) && parentPid >= 0)
        parentByPid[pid] = parentPid
    }

    const panesByPid = ({})
    for (const pane of panes)
      panesByPid[pane.pid] = pane

    let senderPane = null
    let pid = Number(root.tmuxContextCaptureCurrent.senderPid)
    const visited = ({})
    for (let depth = 0; pid > 1 && depth < 64; depth++) {
      if (panesByPid[pid]) {
        senderPane = panesByPid[pid]
        break
      }
      if (visited[pid] || parentByPid[pid] === undefined)
        break
      visited[pid] = true
      pid = parentByPid[pid]
    }

    const activeClient = clients.length === 1 ? clients[0] : null
    const activePane = activeClient ? paneById[activeClient.activePaneId] : null
    const pane = senderPane || activePane
    if (results.errors.length > 0)
      console.warn("NotificationFocusService: tmux context capture failed:", results.errors.join("; "))

    const id = root.tmuxContextCaptureCurrent.id
    const contexts = Object.assign({}, root.tmuxPaneContexts)
    contexts[id] = pane ? {
      paneId: pane.id,
      sessionId: pane.sessionId,
      windowId: pane.windowId,
      sourceResolved: Boolean(senderPane),
      senderPid: root.tmuxContextCaptureCurrent.senderPid
    } : null

    const order = root.tmuxPaneContextOrder.filter(item => item !== id).concat(id)
    while (order.length > 100)
      delete contexts[order.shift()]
    root.tmuxPaneContexts = contexts
    root.tmuxPaneContextOrder = order

    const waitingForThisContext = root.pendingTmuxContextWait
      && root.pendingTmuxTarget
      && String(root.pendingTmuxTarget.id) === id
    root.tmuxContextCaptureCurrent = null
    root.startTmuxContextCapture()

    if (waitingForThisContext) {
      const context = root.tmuxPaneContexts[id]
      if (!context) {
        root.finishTmuxFocusLookup("could not resolve a tmux pane for the notification sender")
        return
      }
      root.pendingTmuxContextWait = false
      root.beginTmuxFocusLookup(root.pendingTmuxTarget, context)
    }
  }

  function hasPendingTmuxContext(notificationId) {
    const id = String(notificationId)
    if (root.tmuxContextCaptureCurrent && root.tmuxContextCaptureCurrent.id === id)
      return true
    return root.tmuxContextCaptureQueue.some(item => item.id === id)
  }

  function parseProcessParents(raw) {
    const parentByPid = ({})
    for (const line of String(raw || "").split("\n")) {
      const fields = line.trim().split(/\s+/)
      if (fields.length !== 2)
        continue
      const pid = Number(fields[0])
      const parentPid = Number(fields[1])
      if (Number.isSafeInteger(pid) && pid > 1
          && Number.isSafeInteger(parentPid) && parentPid >= 0)
        parentByPid[pid] = parentPid
    }
    return parentByPid
  }

  function isBrowser(target) {
    const browserIds = [
      "brave", "chromium", "chrome", "firefox", "floorp", "librewolf",
      "microsoftedge", "msedge", "opera", "qutebrowser", "torbrowser",
      "vivaldi", "zen"
    ]
    const identities = root.identitiesFor(target)
    return identities.some(identity =>
      browserIds.some(browserId => identity.value.includes(browserId))
    )
  }

  function identityRank(targetIdentity, windowIdentity) {
    if (!targetIdentity.value || !windowIdentity)
      return 0
    if (targetIdentity.value === windowIdentity)
      return targetIdentity.rank
    if (targetIdentity.allowSuffix
        && Math.min(targetIdentity.value.length, windowIdentity.length) >= 6
        && (targetIdentity.value.endsWith(windowIdentity)
          || windowIdentity.endsWith(targetIdentity.value)))
      return targetIdentity.rank - 1
    return 0
  }

  function matchingWindow(target) {
    if (!target || WorkspacesService.backend !== "hyprland")
      return null

    const targetIdentities = root.identitiesFor(target)
    if (targetIdentities.length === 0)
      return null

    let bestWindow = null
    let bestRank = 0
    const windows = Hyprland.toplevels ? Hyprland.toplevels.values : []
    for (let index = 0; index < windows.length; index++) {
      const window = windows[index]
      if (!window || !window.address)
        continue

      const ipc = window.lastIpcObject || ({})
      const windowIdentities = [
        normalizedIdentity(window.wayland ? window.wayland.appId : ""),
        normalizedIdentity(ipc["class"]),
        normalizedIdentity(ipc.initialClass)
      ].filter(identity => identity.length > 0)

      let rank = 0
      for (const targetIdentity of targetIdentities) {
        for (const windowIdentity of windowIdentities)
          rank = Math.max(rank, root.identityRank(targetIdentity, windowIdentity))
      }
      if (rank > 0
          && (rank > bestRank || (rank === bestRank && window.activated))) {
        bestWindow = window
        bestRank = rank
      }
    }
    return bestWindow
  }

  function hasValidAddress(window) {
    const address = String(window && window.address || "")
    return /^(?:0x)?[0-9a-f]+$/i.test(address)
  }

  function canFocus(target) {
    const action = root.defaultAction(target)
    if (root.isBrowser(target) && action)
      return true
    return (SettingsData.notificationFocusTmuxFallback
      && WorkspacesService.backend === "hyprland")
      || root.hasValidAddress(root.matchingWindow(target))
  }

  function focusWindow(window) {
    if (!root.hasValidAddress(window))
      return false
    const address = String(window.address)
    const selector = "address:" + (address.startsWith("0x") ? address : "0x" + address)
    const quotedSelector = JSON.stringify(selector)
    const statement = "local target = hl.get_window(" + quotedSelector + "); "
      + "if target and target.workspace and target.monitor then "
      + "local workspace = target.workspace; local monitor = target.monitor; "
      + "local special = monitor.active_special_workspace; "
      + "if workspace.special then "
      + "if not special or special.addressable_name ~= workspace.addressable_name then "
      + "monitor:set_special_workspace(workspace) end "
      + "elseif special then monitor:set_special_workspace(nil) end end; "
      + "hl.dispatch(hl.dsp.focus({ window = " + quotedSelector + " }))"
    Hyprland.dispatch("function() " + statement + " end")
    return true
  }

  function focus(target) {
    if (!target)
      return false

    const action = root.defaultAction(target)
    if (root.isBrowser(target) && action) {
      // The sender's default action is the only route to its specific browser tab.
      action.invoke()
      return true
    }

    if (root.focusWindow(root.matchingWindow(target)))
      return true

    if (!SettingsData.notificationFocusTmuxFallback
        || WorkspacesService.backend !== "hyprland")
      return false
    if (root.tmuxFocusLookupPending) {
      console.warn("NotificationFocusService: tmux focus lookup is already running")
      return false
    }

    const context = root.tmuxPaneContexts[String(target.id)]
    if (!context) {
      if (!root.hasPendingTmuxContext(target.id)) {
        console.warn("NotificationFocusService: no tmux pane context was captured for notification")
        return false
      }
      root.pendingTmuxTarget = target
      root.pendingTmuxContextWait = true
      root.tmuxFocusLookupPending = true
      return true
    }
    return root.beginTmuxFocusLookup(target, context)
  }

  function beginTmuxFocusLookup(target, context) {
    if (!target || !context || !context.paneId || !context.sessionId || !context.windowId) {
      root.finishTmuxFocusLookup("incomplete tmux pane context")
      return false
    }

    if (!context.sourceResolved)
      console.info("NotificationFocusService: using notification-time active pane for fallback")
    root.pendingTmuxTarget = target
    root.pendingTmuxPaneContext = context
    root.tmuxFocusLookupPending = true
    tmuxClientsProcess.running = true
    return true
  }

  function finishTmuxFocusLookup(errorMessage) {
    if (errorMessage)
      console.warn("NotificationFocusService:", errorMessage)
    root.pendingTmuxTarget = null
    root.pendingTmuxClientPid = 0
    root.pendingTmuxClientName = ""
    root.pendingTmuxPaneContext = null
    root.pendingTmuxHostWindow = null
    root.pendingTmuxContextWait = false
    root.tmuxFocusLookupPending = false
  }

  function handleTmuxClients(raw) {
    if (!root.pendingTmuxTarget || !SettingsData.notificationFocusTmuxFallback) {
      root.finishTmuxFocusLookup("")
      return
    }

    const clients = []
    for (const line of String(raw || "").split("\n")) {
      const fields = line.trim().split("\t")
      const pid = Number(fields[0])
      if (fields.length >= 2 && Number.isSafeInteger(pid) && pid > 1)
        clients.push({ pid: pid, name: fields[1] })
    }

    if (clients.length !== 1) {
      root.finishTmuxFocusLookup(
        clients.length === 0
          ? "no attached tmux client is available for focus fallback"
          : "multiple attached tmux clients; refusing ambiguous focus fallback"
      )
      return
    }

    root.pendingTmuxClientPid = clients[0].pid
    root.pendingTmuxClientName = clients[0].name
    processTreeProcess.running = true
  }

  function handleProcessTree(raw) {
    const target = root.pendingTmuxTarget
    if (!target || !SettingsData.notificationFocusTmuxFallback) {
      root.finishTmuxFocusLookup("")
      return
    }

    const directMatch = root.matchingWindow(target)
    if (root.hasValidAddress(directMatch)) {
      root.focusWindow(directMatch)
      root.finishTmuxFocusLookup("")
      return
    }

    const parentByPid = root.parseProcessParents(raw)

    const windowByPid = ({})
    const windows = Hyprland.toplevels ? Hyprland.toplevels.values : []
    for (let index = 0; index < windows.length; index++) {
      const window = windows[index]
      const pid = Number((window && window.lastIpcObject || {}).pid)
      if (root.hasValidAddress(window) && Number.isSafeInteger(pid) && pid > 1)
        windowByPid[pid] = window
    }

    let pid = root.pendingTmuxClientPid
    const visited = ({})
    for (let depth = 0; pid > 1 && depth < 64; depth++) {
      if (windowByPid[pid]) {
        root.pendingTmuxHostWindow = windowByPid[pid]
        tmuxSwitchClientProcess.command = [
          "tmux", "switch-client", "-c", root.pendingTmuxClientName,
          "-t", root.pendingTmuxPaneContext.paneId
        ]
        tmuxSwitchClientProcess.running = true
        return
      }
      if (visited[pid] || parentByPid[pid] === undefined)
        break
      visited[pid] = true
      pid = parentByPid[pid]
    }

    root.finishTmuxFocusLookup(
      "could not associate the unique tmux client with a Hyprland window"
    )
  }

  Process {
    id: tmuxContextPanesProcess
    running: false
    command: [
      "tmux", "list-panes", "-a", "-F",
      "#{pane_id}\t#{pane_pid}\t#{session_id}\t#{window_id}"
    ]

    stdout: StdioCollector {
      id: tmuxContextPanesOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: tmuxContextPanesError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.handleTmuxContextCapturePart(
        "panes", exitCode, tmuxContextPanesOutput.text, tmuxContextPanesError.text
      )
    }
  }

  Process {
    id: tmuxContextClientsProcess
    running: false
    command: [
      "tmux", "list-clients", "-F",
      "#{client_pid}\t#{client_name}\t#{pane_id}"
    ]

    stdout: StdioCollector {
      id: tmuxContextClientsOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: tmuxContextClientsError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.handleTmuxContextCapturePart(
        "clients", exitCode, tmuxContextClientsOutput.text, tmuxContextClientsError.text
      )
    }
  }

  Process {
    id: tmuxContextProcessTreeProcess
    running: false
    command: ["ps", "-eo", "pid=,ppid="]

    stdout: StdioCollector {
      id: tmuxContextProcessTreeOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: tmuxContextProcessTreeError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      root.handleTmuxContextCapturePart(
        "processes", exitCode,
        tmuxContextProcessTreeOutput.text, tmuxContextProcessTreeError.text
      )
    }
  }

  Process {
    id: tmuxClientsProcess
    running: false
    command: [
      "tmux", "list-clients", "-F", "#{client_pid}\t#{client_name}"
    ]

    stdout: StdioCollector {
      id: tmuxClientsOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: tmuxClientsError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.finishTmuxFocusLookup(
          "tmux client query failed: " + tmuxClientsError.text.trim()
        )
        return
      }
      root.handleTmuxClients(tmuxClientsOutput.text)
    }
  }

  Process {
    id: processTreeProcess
    running: false
    command: ["ps", "-eo", "pid=,ppid="]

    stdout: StdioCollector {
      id: processTreeOutput
      waitForEnd: true
    }

    stderr: StdioCollector {
      id: processTreeError
      waitForEnd: true
    }

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.finishTmuxFocusLookup(
          "process ancestry query failed: " + processTreeError.text.trim()
        )
        return
      }
      root.handleProcessTree(processTreeOutput.text)
    }
  }

  Process {
    id: tmuxSwitchClientProcess
    running: false

    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.finishTmuxFocusLookup(
          "could not switch tmux client: " + tmuxSwitchClientError.text.trim()
        )
        return
      }
      const hostWindow = root.pendingTmuxHostWindow
      if (!root.focusWindow(hostWindow)) {
        root.finishTmuxFocusLookup("could not focus the tmux host window")
        return
      }
      root.finishTmuxFocusLookup("")
    }

    stderr: StdioCollector {
      id: tmuxSwitchClientError
      waitForEnd: true
    }
  }

  Connections {
    target: NotificationService

    function onNotificationReceived(notification) {
      root.queueTmuxContextCapture(notification)
    }
  }

  IpcHandler {
    target: "notification-focus"

    function focusLatest(): string {
      const notification = NotificationService.latestNotification
      if (!notification)
        return "No notification is available to focus"
      if (!root.canFocus(notification))
        return "This notification has no focusable target"
      if (!root.focus(notification))
        return "Could not start notification focus"
      return "Started focus resolution for " + notification.appName
    }
  }
}
