pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.Common

Singleton {
  id: root

  property var unreadNotificationIds: ({})
  property var pendingHistoryEntries: []
  property var latestNotification: null
  property bool centerOpen: false
  property double historySessionStartedAt: 0
  property string historySessionId: ""
  signal notificationReceived(var notification)

  property var notificationServer: null
  property string notificationBackend: "starting"
  readonly property var notifications: notificationServer
    ? notificationServer.trackedNotifications : null
  readonly property var persistentNotifications: {
    const result = []
    const tracked = notificationServer
      ? notificationServer.trackedNotifications : null
    if (!tracked)
      return result
    for (let index = 0; index < tracked.count; index++) {
      const notification = tracked.get(index)
      if (notification && !notification.transient)
        result.push(notification)
    }
    return result
  }
  readonly property var historyEntries: {
    const entries = SettingsData.notificationHistory
    return Array.isArray(entries)
      ? entries.filter(entry => entry && typeof entry.id === "string"
        && Number.isFinite(Number(entry.timestamp))
        && Number.isFinite(Number(entry.sessionStartedAt)))
      : []
  }
  readonly property int historyCount: historyEntries.length
  readonly property var historyGroups: {
    const groups = []
    for (const entry of root.historyEntries) {
      const date = new Date(Number(entry.timestamp))
      const dateKey = [
        date.getFullYear(),
        String(date.getMonth() + 1).padStart(2, "0"),
        String(date.getDate()).padStart(2, "0")
      ].join("-")
      const groupId = String(entry.sessionId) + "|" + dateKey
      let group = groups.find(item => item.id === groupId)
      if (!group) {
        group = {
          id: groupId,
          title: Qt.formatDateTime(date, "dddd, MMM d, yyyy")
            + qsTr(" - Session started %1").arg(
              Qt.formatDateTime(new Date(Number(entry.sessionStartedAt)), "h:mm AP")
            ),
          entries: []
        }
        groups.push(group)
      }
      group.entries.push(entry)
    }
    return groups
  }
  readonly property int count: persistentNotifications.length
  readonly property bool inlineReplySupported: notificationServer
    ? notificationServer.inlineReplySupported : false
  readonly property int unreadCount: {
    let unread = 0
    for (let index = 0; index < root.persistentNotifications.length; index++) {
      const notification = root.persistentNotifications[index]
      if (notification && root.unreadNotificationIds[notification.id])
        unread++
    }
    return unread
  }

  function markAllRead() {
    unreadNotificationIds = ({})
  }

  function isUnread(notificationId) {
    return Boolean(unreadNotificationIds[notificationId])
  }

  function openNotificationLink(link) {
    const url = String(link).trim()
    const schemeMatch = /^([a-z][a-z0-9+.-]*):/i.exec(url)
    if (!schemeMatch)
      return
    const scheme = schemeMatch[1].toLowerCase()
    if (scheme === "javascript" || scheme === "data" || scheme === "qrc")
      return
    Qt.openUrlExternally(url)
  }

  function dismissAll() {
    const notifications = root.persistentNotifications
    for (let index = notifications.length - 1; index >= 0; index--) {
      const notification = notifications[index]
      if (notification)
        notification.dismiss()
    }
    unreadNotificationIds = ({})
  }

  function markUnread(notification) {
    const unread = Object.assign({}, root.unreadNotificationIds)
    unread[notification.id] = true
    root.unreadNotificationIds = unread
  }

  function appendHistoryEntries(entries) {
    if (!entries || entries.length === 0)
      return
    if (SettingsData._parseError) {
      console.error("NotificationService: settings parse failed; history was not saved")
      return
    }
    const history = entries.concat(root.historyEntries).slice(0, 100)
    SettingsData.set("notificationHistory", history)
  }

  function archiveNotification(notification) {
    if (!notification || notification.transient)
      return

    const timestamp = Date.now()
    const entry = {
      id: root.historySessionId + "-" + notification.id + "-" + timestamp,
      sessionId: root.historySessionId,
      sessionStartedAt: root.historySessionStartedAt,
      timestamp: timestamp,
      appName: String(notification.appName || ""),
      appIcon: String(notification.appIcon || ""),
      desktopEntry: String(notification.desktopEntry || ""),
      summary: String(notification.summary || ""),
      body: String(notification.body || ""),
      category: String((notification.hints || {}).category || ""),
      urgency: Number(notification.urgency)
    }

    if (!SettingsData._hasLoaded) {
      root.pendingHistoryEntries = [entry].concat(root.pendingHistoryEntries)
      return
    }
    root.appendHistoryEntries([entry])
  }

  function removeHistoryEntry(entryId) {
    SettingsData.set(
      "notificationHistory",
      root.historyEntries.filter(entry => entry.id !== entryId)
    )
  }

  function clearHistory() {
    root.pendingHistoryEntries = []
    SettingsData.set("notificationHistory", [])
  }

  function handleNotification(notification) {
    if (!notification)
      return

    if (notification.lastGeneration) {
      if (notification.transient)
        notification.dismiss()
      else if (!root.centerOpen)
        root.markUnread(notification)
      return
    }

    NotificationAudioService.playNotification(notification)
    notification.tracked = true
    root.latestNotification = notification
    if (!notification.transient && !root.centerOpen)
      root.markUnread(notification)

    root.archiveNotification(notification)
    root.notificationReceived(notification)
  }

  function handleExistingPluginNotifications() {
    if (!root.notificationServer
        || typeof root.notificationServer.markExistingNotificationsAsPreviousGeneration
          !== "function")
      return
    root.notificationServer.markExistingNotificationsAsPreviousGeneration()
    const tracked = root.notificationServer.trackedNotifications
    for (let index = 0; tracked && index < tracked.count; index++)
      root.handleNotification(tracked.get(index))
  }

  function useNativeNotificationServer() {
    root.notificationServer = nativeNotificationServer.createObject(root)
    root.notificationBackend = "quickshell"
    if (!root.notificationServer)
      console.error("NotificationService: could not create native notification server")
  }

  function initializeNotificationServer() {
    let pluginProbe = null
    try {
      pluginProbe = Qt.createQmlObject(
        "import \"../NotificationPid\"\nNotificationPidAccess {}",
        root, "NotificationPidBackendProbe"
      )
    } catch (error) {
      console.info("NotificationService: sender-PID plugin unavailable; using Quickshell", error)
    }

    const pluginServer = pluginProbe ? pluginProbe.server : null
    if (pluginProbe)
      pluginProbe.destroy()

    if (pluginServer && pluginServer.available) {
      root.notificationServer = pluginServer
      root.notificationBackend = "sender-pid-plugin"
      root.handleExistingPluginNotifications()
      return
    }

    if (pluginServer
        && typeof pluginServer.disable !== "function") {
      console.warn("NotificationService: sender-PID plugin cannot disable itself for fallback")
    } else if (pluginServer) {
      pluginServer.disable()
    }
    root.useNativeNotificationServer()
  }

  Component {
    id: nativeNotificationServer

    NotificationServer {
      actionsSupported: true
      actionIconsSupported: true
      imageSupported: true
      bodyImagesSupported: true
      bodyHyperlinksSupported: true
      bodyMarkupSupported: true
      bodySupported: true
      inlineReplySupported: true
      persistenceSupported: true
      keepOnReload: true
      extraHints: ["sound"]
    }
  }

  Connections {
    target: root.notificationServer

    function onNotification(notification) {
      root.handleNotification(notification)
    }
  }

  Connections {
    target: SettingsData
    function onSettingsApplied() {
      if (root.pendingHistoryEntries.length === 0)
        return
      const pending = root.pendingHistoryEntries
      root.pendingHistoryEntries = []
      root.appendHistoryEntries(pending)
    }
  }

  Component.onCompleted: {
    root.historySessionStartedAt = Date.now()
    root.historySessionId = String(root.historySessionStartedAt)
    root.initializeNotificationServer()
  }
}
