import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.Modules.Bar.Widgets

BasePill {
  id: root

  property var barWindow: null
  property var parentScreen: null
  property bool centerOpen: false
  property string centerTab: "active"
  property int popupX: 0
  property int popupY: 0

  onClicked: root.toggleCenter()

  function iconSource(icon) {
    const value = String(icon || "").trim()
    if (!value)
      return ""
    return value.startsWith("/") || value.startsWith("file:")
      ? value : Theme.themedIconPath(value)
  }

  function notificationCategory(notification) {
    const hints = notification ? notification.hints : null
    return hints && hints.category ? String(hints.category) : ""
  }

  function urgencyColor(notification) {
    if (notification.urgency === NotificationUrgency.Critical)
      return Theme.error
    if (notification.urgency === NotificationUrgency.Low)
      return Theme.widgetInactiveIconColor
    return Theme.primary
  }

  function positionPopup() {
    if (!root.barWindow)
      return

    const screenWidth = root.parentScreen ? root.parentScreen.width : root.barWindow.width
    const screenHeight = root.parentScreen ? root.parentScreen.height : root.barWindow.height
    const popupWidth = notificationPopup.implicitWidth
    const popupHeight = notificationPopup.implicitHeight
    const point = root.mapToItem(root.barWindow.contentItem, root.width / 2, 0)
    root.popupX = Math.round(Math.max(
      Theme.spaceS,
      Math.min(screenWidth - popupWidth - Theme.spaceS, point.x - popupWidth / 2)
    ))
    const below = point.y + root.height + Theme.spaceXS
    root.popupY = Math.round(below + popupHeight <= screenHeight
      ? below : Math.max(Theme.spaceXS, point.y - popupHeight - Theme.spaceXS))
  }

  function toggleCenter() {
    if (root.centerOpen) {
      root.centerOpen = false
      NotificationService.centerOpen = false
      return
    }
    if (!root.barWindow)
      return

    root.centerOpen = true
    root.centerTab = "active"
    NotificationService.centerOpen = true
    NotificationService.markAllRead()
    Qt.callLater(function() { root.positionPopup() })
  }

  PopupWindow {
    id: notificationPopup
    anchor.window: root.barWindow
    anchor.rect.x: root.popupX
    anchor.rect.y: root.popupY
    visible: root.centerOpen
    grabFocus: true
    color: "transparent"
    implicitWidth: Math.max(220, Math.min(
      400, (root.parentScreen ? root.parentScreen.width : 400) - Theme.spaceM * 2
    ))
    implicitHeight: panelColumn.implicitHeight + Theme.spaceM * 2

    onImplicitHeightChanged: {
      if (visible)
        Qt.callLater(function() { root.positionPopup() })
    }

    onVisibleChanged: {
      if (!visible) {
        root.centerOpen = false
        NotificationService.centerOpen = false
      }
    }

    Rectangle {
      anchors.fill: parent
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.surfaceContainer,
        typeof SettingsData !== "undefined" ? SettingsData.popupTransparency : 0.6
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outline, 0.35)

      ColumnLayout {
        id: panelColumn
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS

        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.spaceS

          Text {
            Layout.fillWidth: true
            text: qsTr("Notifications")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.DemiBold
          }

          DmsIcon {
            Layout.preferredWidth: Theme.iconSize
            Layout.preferredHeight: Theme.iconSize
            name: SettingsData.notificationSoundsEnabled ? "volume_up" : "volume_off"
            color: SettingsData.notificationSoundsEnabled
              ? Theme.widgetIconColor : Theme.widgetInactiveIconColor

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: SettingsData.set(
                "notificationSoundsEnabled", !SettingsData.notificationSoundsEnabled
              )
            }
          }

          Rectangle {
            implicitWidth: tmuxFallbackLabel.implicitWidth + Theme.spaceM * 2
            implicitHeight: tmuxFallbackLabel.implicitHeight + Theme.spaceS
            radius: Theme.hoverRadius
            color: SettingsData.notificationFocusTmuxFallback
              ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"
            border.width: 1
            border.color: Theme.withAlpha(Theme.outline, 0.35)

            Text {
              id: tmuxFallbackLabel
              anchors.centerIn: parent
              text: SettingsData.notificationFocusTmuxFallback
                ? qsTr("Tmux on") : qsTr("Tmux off")
              color: SettingsData.notificationFocusTmuxFallback
                ? Theme.primary : Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: SettingsData.set(
                "notificationFocusTmuxFallback",
                !SettingsData.notificationFocusTmuxFallback
              )
            }
          }

          Text {
            text: NotificationService.count
            visible: NotificationService.count > 0
            color: Theme.withAlpha(Theme.surfaceText, 0.6)
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Text {
            text: qsTr("Dismiss all")
            visible: root.centerTab === "active" && NotificationService.count > 0
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: NotificationService.dismissAll()
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.spaceS

          Text {
            Layout.fillWidth: true
            text: qsTr("Auto-hide persistent toasts")
            color: Theme.withAlpha(Theme.surfaceText, 0.8)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Rectangle {
            implicitWidth: persistentToastAutoHideLabel.implicitWidth
              + Theme.spaceM * 2
            implicitHeight: persistentToastAutoHideLabel.implicitHeight
              + Theme.spaceS
            radius: Theme.hoverRadius
            color: SettingsData.notificationPersistentToastAutoHide
              ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"
            border.width: 1
            border.color: Theme.withAlpha(Theme.outline, 0.35)

            Text {
              id: persistentToastAutoHideLabel
              anchors.centerIn: parent
              text: SettingsData.notificationPersistentToastAutoHide
                ? qsTr("On - 10 sec") : qsTr("Off")
              color: SettingsData.notificationPersistentToastAutoHide
                ? Theme.primary : Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: SettingsData.set(
                "notificationPersistentToastAutoHide",
                !SettingsData.notificationPersistentToastAutoHide
              )
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.spaceS

          Text {
            Layout.fillWidth: true
            text: qsTr("Brief toasts over fullscreen")
            color: Theme.withAlpha(Theme.surfaceText, 0.8)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Rectangle {
            implicitWidth: fullscreenToastLabel.implicitWidth + Theme.spaceM * 2
            implicitHeight: fullscreenToastLabel.implicitHeight + Theme.spaceS
            radius: Theme.hoverRadius
            color: SettingsData.notificationToastsOverFullscreen
              ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"
            border.width: 1
            border.color: Theme.withAlpha(Theme.outline, 0.35)

            Text {
              id: fullscreenToastLabel
              anchors.centerIn: parent
              text: SettingsData.notificationToastsOverFullscreen
                ? qsTr("On - 3 sec") : qsTr("Off")
              color: SettingsData.notificationToastsOverFullscreen
                ? Theme.primary : Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: SettingsData.set(
                "notificationToastsOverFullscreen",
                !SettingsData.notificationToastsOverFullscreen
              )
            }
          }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: Theme.spaceXS

          Rectangle {
            implicitWidth: activeTabLabel.implicitWidth + Theme.spaceM * 2
            implicitHeight: activeTabLabel.implicitHeight + Theme.spaceS
            radius: Theme.hoverRadius
            color: root.centerTab === "active"
              ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"

            Text {
              id: activeTabLabel
              anchors.centerIn: parent
              text: qsTr("Active (%1)").arg(NotificationService.count)
              color: root.centerTab === "active" ? Theme.primary : Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.centerTab = "active"
                NotificationService.markAllRead()
                Qt.callLater(function() { root.positionPopup() })
              }
            }
          }

          Rectangle {
            implicitWidth: historyTabLabel.implicitWidth + Theme.spaceM * 2
            implicitHeight: historyTabLabel.implicitHeight + Theme.spaceS
            radius: Theme.hoverRadius
            color: root.centerTab === "history"
              ? Theme.withAlpha(Theme.primary, 0.18) : "transparent"

            Text {
              id: historyTabLabel
              anchors.centerIn: parent
              text: qsTr("History (%1)").arg(NotificationService.historyCount)
              color: root.centerTab === "history" ? Theme.primary : Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.centerTab = "history"
                Qt.callLater(function() { root.positionPopup() })
              }
            }
          }

          Item { Layout.fillWidth: true }

          Text {
            text: qsTr("Clear history")
            visible: root.centerTab === "history"
              && NotificationService.historyCount > 0
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: NotificationService.clearHistory()
            }
          }
        }

        ListView {
          id: notificationList
          Layout.fillWidth: true
          Layout.preferredHeight: root.centerTab === "active"
            ? Math.min(contentHeight, 440) : 0
          visible: root.centerTab === "active" && NotificationService.count > 0
          clip: true
          spacing: Theme.spaceS
          model: NotificationService.persistentNotifications

          delegate: Rectangle {
            id: notificationCard
            required property var modelData
            readonly property var notification: modelData

            width: notificationList.width
            height: cardColumn.implicitHeight + Theme.spaceM * 2
            radius: Theme.cornerRadius
            color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.72)
            border.width: NotificationService.isUnread(notification.id) ? 1 : 0
            border.color: Theme.withAlpha(root.urgencyColor(notification), 0.5)

            Rectangle {
              width: 3
              anchors.left: parent.left
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              radius: Theme.cornerRadius
              color: root.urgencyColor(notificationCard.notification)
              opacity: notificationCard.notification.urgency === NotificationUrgency.Low
                ? 0.45 : 0.9
            }

            ColumnLayout {
              id: cardColumn
              anchors.fill: parent
              anchors.margins: Theme.spaceM
              spacing: Theme.spaceXS

              RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceS

                Item {
                  Layout.preferredWidth: Theme.iconSizeLarge
                  Layout.preferredHeight: Theme.iconSizeLarge

                  IconImage {
                    id: appIconImage
                    anchors.fill: parent
                    source: root.iconSource(notificationCard.notification.appIcon)
                    asynchronous: true
                    visible: status === Image.Ready
                  }

                  DmsIcon {
                    anchors.centerIn: parent
                    name: "notifications"
                    size: Theme.iconSize
                    color: NotificationService.isUnread(notificationCard.notification.id)
                      ? Theme.primary : Theme.widgetInactiveIconColor
                    visible: !appIconImage.visible
                  }
                }

                Text {
                  Layout.fillWidth: true
                  text: notificationCard.notification.appName || qsTr("Notification")
                  color: Theme.withAlpha(Theme.surfaceText, 0.72)
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  elide: Text.ElideRight
                }

                NotificationFocusButton {
                  target: notificationCard.notification
                }

                Rectangle {
                  visible: root.notificationCategory(notificationCard.notification).length > 0
                  implicitWidth: categoryLabel.implicitWidth + Theme.spaceS * 2
                  implicitHeight: categoryLabel.implicitHeight + Theme.spaceXS
                  radius: Theme.pillRadius
                  color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.8)

                  Text {
                    id: categoryLabel
                    anchors.centerIn: parent
                    text: root.notificationCategory(notificationCard.notification)
                    color: Theme.surfaceVariantText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                  }
                }

                DmsIcon {
                  name: "close"
                  size: Theme.iconSize
                  color: Theme.widgetInactiveIconColor

                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: notificationCard.notification.dismiss()
                  }
                }
              }

              Text {
                Layout.fillWidth: true
                text: notificationCard.notification.summary
                visible: text.length > 0
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
              }

              Text {
                Layout.fillWidth: true
                text: notificationCard.notification.body
                visible: text.length > 0
                color: Theme.withAlpha(Theme.surfaceText, 0.8)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
                textFormat: Text.RichText
                linkColor: Theme.primary
                onLinkActivated: function(link) {
                  NotificationService.openNotificationLink(link)
                }
              }

              Item {
                Layout.preferredWidth: Math.min(200, notificationList.width - Theme.spaceM * 2)
                Layout.preferredHeight: 100
                Layout.alignment: Qt.AlignLeft
                visible: notificationCard.notification.image.length > 0

                Image {
                  anchors.fill: parent
                  source: notificationCard.notification.image
                  fillMode: Image.PreserveAspectFit
                  visible: animatedNotificationImage.status === Image.Error
                  asynchronous: true
                }

                AnimatedImage {
                  id: animatedNotificationImage
                  anchors.fill: parent
                  source: notificationCard.notification.image
                  fillMode: Image.PreserveAspectFit
                  playing: notificationPopup.visible && visible
                  asynchronous: true
                }
              }

              RowLayout {
                Layout.fillWidth: true
                visible: notificationCard.notification.hasInlineReply
                  && NotificationService.inlineReplySupported
                spacing: Theme.spaceXS

                Rectangle {
                  Layout.fillWidth: true
                  Layout.preferredHeight: Theme.iconSizeLarge + Theme.spaceS
                  radius: Theme.hoverRadius
                  color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.75)
                  border.width: 1
                  border.color: Theme.withAlpha(Theme.outline, 0.3)

                  TextInput {
                    id: replyInput
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Theme.spaceS
                    anchors.rightMargin: Theme.spaceS
                    color: Theme.surfaceText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    selectByMouse: true
                    clip: true
                    onAccepted: notificationCard.sendReply()
                  }

                  Text {
                    anchors.left: replyInput.left
                    anchors.verticalCenter: replyInput.verticalCenter
                    text: notificationCard.notification.inlineReplyPlaceholder || qsTr("Reply")
                    color: Theme.widgetInactiveIconColor
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    visible: replyInput.text.length === 0 && !replyInput.activeFocus
                  }
                }

                Rectangle {
                  Layout.preferredWidth: Theme.iconSizeLarge + Theme.spaceS
                  Layout.preferredHeight: Theme.iconSizeLarge + Theme.spaceS
                  radius: Theme.hoverRadius
                  color: Theme.withAlpha(Theme.primary, replyMouse.containsMouse ? 0.2 : 0.12)

                  DmsIcon {
                    anchors.centerIn: parent
                    name: "send"
                    size: Theme.iconSizeSmall
                    color: Theme.primary
                  }

                  MouseArea {
                    id: replyMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: notificationCard.sendReply()
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceXS
                visible: NotificationFocusService.actionsForDisplay(
                  notificationCard.notification
                ).length > 0
                  || NotificationFocusService.defaultAction(
                    notificationCard.notification
                  ) !== null

                Repeater {
                  model: NotificationFocusService.actionsForDisplay(
                    notificationCard.notification
                  )

                  delegate: Rectangle {
                    required property var modelData
                    implicitWidth: actionRow.implicitWidth + Theme.spaceM * 2
                    implicitHeight: actionLabel.implicitHeight + Theme.spaceS
                    radius: Theme.hoverRadius
                    color: Theme.withAlpha(Theme.primary, actionMouse.containsMouse ? 0.2 : 0.1)

                    Row {
                      id: actionRow
                      anchors.centerIn: parent
                      spacing: Theme.spaceXS

                      IconImage {
                        visible: notificationCard.notification.hasActionIcons
                        width: visible ? Theme.iconSizeSmall : 0
                        height: visible ? Theme.iconSizeSmall : 0
                        anchors.verticalCenter: parent.verticalCenter
                        source: root.iconSource(modelData.identifier)
                        asynchronous: true
                      }

                      Text {
                        id: actionLabel
                        text: modelData.text
                        width: Math.min(180, implicitWidth)
                        color: Theme.surfaceText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                      }
                    }

                    MouseArea {
                      id: actionMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: modelData.invoke()
                    }
                  }

                  NotificationOpenButton {
                    target: notificationCard.notification
                    onInvoked: function(action) { action.invoke() }
                  }
                }
              }

              RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spaceXS
                visible: notificationCard.notification.urgency !== NotificationUrgency.Normal
                  || notificationCard.notification.resident
                  || notificationCard.notification.transient
                  || notificationCard.notification.lastGeneration

                Text {
                  text: NotificationUrgency.toString(notificationCard.notification.urgency)
                    .toUpperCase()
                  visible: notificationCard.notification.urgency !== NotificationUrgency.Normal
                  color: root.urgencyColor(notificationCard.notification)
                  font.family: Theme.monoFontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  font.weight: Font.DemiBold
                }

                Text {
                  text: qsTr("Stays until dismissed")
                  visible: notificationCard.notification.resident
                  color: Theme.withAlpha(Theme.surfaceText, 0.55)
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                  text: qsTr("Temporary")
                  visible: notificationCard.notification.transient
                  color: Theme.withAlpha(Theme.surfaceText, 0.55)
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                  text: qsTr("Restored")
                  visible: notificationCard.notification.lastGeneration
                  color: Theme.withAlpha(Theme.surfaceText, 0.55)
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                }
              }
            }

            function sendReply() {
              const reply = replyInput.text.trim()
              if (!reply || !notificationCard.notification.hasInlineReply)
                return
              notificationCard.notification.sendInlineReply(reply)
              replyInput.clear()
            }
          }
        }

        Text {
          Layout.fillWidth: true
          Layout.preferredHeight: 72
          visible: root.centerTab === "active" && NotificationService.count === 0
          text: qsTr("You're all caught up")
          color: Theme.withAlpha(Theme.surfaceText, 0.6)
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeMedium
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }

        ListView {
          id: historyList
          Layout.fillWidth: true
          Layout.preferredHeight: root.centerTab === "history"
            ? Math.min(contentHeight, 440) : 0
          visible: root.centerTab === "history"
            && NotificationService.historyCount > 0
          clip: true
          spacing: Theme.spaceS
          model: NotificationService.historyGroups

          delegate: Column {
            id: historyGroup
            required property var modelData
            width: historyList.width
            spacing: Theme.spaceXS
            height: implicitHeight

            Text {
              width: parent.width
              text: historyGroup.modelData.title
              color: Theme.surfaceVariantText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              font.weight: Font.DemiBold
            }

            Repeater {
              model: historyGroup.modelData.entries

              delegate: Rectangle {
                id: historyCard
                required property var modelData
                readonly property var entry: modelData

                width: historyList.width
                height: historyCardColumn.implicitHeight + Theme.spaceM * 2
                radius: Theme.cornerRadius
                color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.72)

                ColumnLayout {
                  id: historyCardColumn
                  anchors.fill: parent
                  anchors.margins: Theme.spaceM
                  spacing: Theme.spaceXS

                  RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spaceS

                    Item {
                      Layout.preferredWidth: Theme.iconSize
                      Layout.preferredHeight: Theme.iconSize

                      IconImage {
                        id: historyAppIcon
                        anchors.fill: parent
                        source: root.iconSource(historyCard.entry.appIcon)
                        asynchronous: true
                        visible: status === Image.Ready
                      }

                      DmsIcon {
                        anchors.centerIn: parent
                        name: "notifications"
                        size: Theme.iconSizeSmall
                        color: Theme.widgetInactiveIconColor
                        visible: !historyAppIcon.visible
                      }
                    }

                    Text {
                      Layout.fillWidth: true
                      text: historyCard.entry.appName || qsTr("Notification")
                      color: Theme.withAlpha(Theme.surfaceText, 0.72)
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeSmall
                      elide: Text.ElideRight
                    }

                    Text {
                      text: Qt.formatDateTime(
                        new Date(Number(historyCard.entry.timestamp)), "h:mm AP"
                      )
                      color: Theme.withAlpha(Theme.surfaceText, 0.55)
                      font.family: Theme.monoFontFamily
                      font.pixelSize: Theme.fontSizeSmall
                    }

                    NotificationFocusButton {
                      target: historyCard.entry
                    }

                    DmsIcon {
                      name: "close"
                      size: Theme.iconSizeSmall
                      color: Theme.widgetInactiveIconColor

                      MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: NotificationService.removeHistoryEntry(
                          historyCard.entry.id
                        )
                      }
                    }
                  }

                  Text {
                    Layout.fillWidth: true
                    text: historyCard.entry.summary
                    visible: text.length > 0
                    color: Theme.surfaceText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                  }

                  Text {
                    Layout.fillWidth: true
                    text: historyCard.entry.body
                    visible: text.length > 0
                    color: Theme.withAlpha(Theme.surfaceText, 0.8)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                    textFormat: Text.RichText
                    maximumLineCount: 4
                    elide: Text.ElideRight
                    linkColor: Theme.primary
                    onLinkActivated: function(link) {
                      NotificationService.openNotificationLink(link)
                    }
                  }

                  Text {
                    Layout.fillWidth: true
                    text: NotificationUrgency.toString(historyCard.entry.urgency)
                      .toUpperCase()
                    color: historyCard.entry.urgency === NotificationUrgency.Critical
                      ? Theme.error : Theme.withAlpha(Theme.surfaceText, 0.55)
                    font.family: Theme.monoFontFamily
                    font.pixelSize: Theme.fontSizeSmall
                  }
                }
              }
            }
          }
        }

        Text {
          Layout.fillWidth: true
          Layout.preferredHeight: 72
          visible: root.centerTab === "history"
            && NotificationService.historyCount === 0
          text: qsTr("No notification history")
          color: Theme.withAlpha(Theme.surfaceText, 0.6)
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeMedium
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }
      }
    }
  }

  content: Component {
    Item {
      implicitWidth: Math.max(icon.implicitWidth, badge.width)
      implicitHeight: icon.implicitHeight

      DmsIcon {
        id: icon
        anchors.centerIn: parent
        name: NotificationService.unreadCount > 0 ? "notifications_active" : "notifications"
        size: root.iconSize()
        color: NotificationService.unreadCount > 0
          ? Theme.primary : Theme.widgetIconColor
      }

      Rectangle {
        id: badge
        visible: NotificationService.unreadCount > 0
        width: Math.max(Theme.spaceM, badgeText.implicitWidth + Theme.spaceXS)
        height: Theme.spaceM
        anchors.top: parent.top
        anchors.right: parent.right
        radius: Theme.pillRadius
        color: Theme.primary

        Text {
          id: badgeText
          anchors.centerIn: parent
          text: NotificationService.unreadCount > 99 ? "99+" : NotificationService.unreadCount
          color: Theme.primaryText
          font.family: Theme.monoFontFamily
          font.pixelSize: Math.max(8, root.textSize() * 0.7)
          font.weight: Font.Bold
        }
      }
    }
  }
}
