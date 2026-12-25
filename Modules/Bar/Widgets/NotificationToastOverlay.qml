import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.Modules.Bar.Widgets

Item {
  id: root

  property var parentScreen: null
  property real barHeight: Theme.barHeight + Theme.space2() * 2
  property var toastWindows: []
  property bool isFullscreen: false

  function iconSource(icon) {
    const value = String(icon || "").trim()
    if (!value)
      return ""
    return value.startsWith("/") || value.startsWith("file:")
      ? value : Theme.themedIconPath(value)
  }

  function reflowToasts() {
    let offset = 0
    for (const toast of root.toastWindows) {
      if (!toast || !toast.stackVisible)
        continue
      toast.stackOffset = offset
      offset += toast.implicitHeight + Theme.spaceXS
    }
  }

  function showToast(notification) {
    if (root.parentScreen !== Quickshell.screens[0] || !notification)
      return
    if (root.toastWindows.some(toast => toast.notification === notification))
      return

    const toast = toastSurfaceComponent.createObject(root, {
      notification: notification
    })
    if (!toast) {
      console.error("NotificationToastOverlay: could not create toast surface")
      return
    }
    root.toastWindows = root.toastWindows.concat([toast])
    root.reflowToasts()
  }

  function closeToast(toast, reason) {
    if (!toast || toast.closing)
      return

    toast.closing = true
    root.toastWindows = root.toastWindows.filter(item => item !== toast)
    root.reflowToasts()

    if (toast.notification) {
      if (reason === "dismiss")
        toast.notification.dismiss()
      else if (reason === "expire")
        toast.notification.expire()
    }
    toast.destroy()
  }

  onIsFullscreenChanged: {
    for (const toast of root.toastWindows) {
      toast.updateFullscreenState()
    }
    root.reflowToasts()
  }

  Connections {
    target: SettingsData

    function onNotificationToastsOverFullscreenChanged() {
      for (const toast of root.toastWindows)
        toast.updateFullscreenState()
      root.reflowToasts()
    }

    function onNotificationPersistentToastAutoHideChanged() {
      for (const toast of root.toastWindows)
        toast.updatePersistentToastAutoHide()
    }
  }

  Connections {
    target: NotificationService

    function onNotificationReceived(notification) {
      root.showToast(notification)
    }
  }

  Component {
    id: toastSurfaceComponent

    PanelWindow {
      id: toastSurface

      property var notification: null
      property int stackOffset: 0
      property int expiryRemainingMs: 0
      property double expiryDeadline: 0
      property int presentationRemainingMs: 0
      property double presentationDeadline: 0
      property bool closing: false
      property bool presentationHidden: false
      property bool autoHideHidden: false
      property bool pointerHovered: false

      readonly property bool criticalToast: notification !== null
        && notification.urgency === NotificationUrgency.Critical
      readonly property bool stackVisible: root.parentScreen === Quickshell.screens[0]
        && notification !== null
        && !presentationHidden
        && !autoHideHidden
        && (!root.isFullscreen || SettingsData.notificationToastsOverFullscreen)

      function startNotificationExpiry() {
        notificationExpiryTimer.stop()
        toastSurface.expiryRemainingMs = 0

        if (!toastSurface.notification)
          return

        let interval
        // NotificationServer forwards the FDO timeout in milliseconds.
        const timeout = Number(toastSurface.notification.expireTimeout)
        if (timeout === 0 && !SettingsData.notificationPersistentToastAutoHide)
          return

        if (timeout === 0) {
          interval = 10000
        } else if (Number.isFinite(timeout) && timeout > 0) {
          interval = Math.min(2147483647, Math.max(1, Math.round(timeout)))
        } else {
          if (Number.isFinite(timeout) && timeout !== -1)
            console.warn("NotificationToastOverlay: invalid notification timeout", timeout)
          interval = toastSurface.criticalToast ? 10000
            : toastSurface.notification.urgency === NotificationUrgency.Low
              ? 5000 : 7000
        }

        toastSurface.expiryRemainingMs = interval
        if (toastSurface.pointerHovered
            || (root.isFullscreen && !SettingsData.notificationToastsOverFullscreen))
          return
        toastSurface.expiryDeadline = Date.now() + interval
        notificationExpiryTimer.interval = interval
        notificationExpiryTimer.restart()
      }

      function updatePersistentToastAutoHide() {
        if (!toastSurface.notification
            || Number(toastSurface.notification.expireTimeout) !== 0)
          return

        toastSurface.autoHideHidden = false
        if (SettingsData.notificationPersistentToastAutoHide) {
          toastSurface.startNotificationExpiry()
          toastSurface.updateFullscreenState()
        } else {
          notificationExpiryTimer.stop()
          toastSurface.expiryRemainingMs = 0
        }
        root.reflowToasts()
      }

      function pauseNotificationExpiry() {
        if (!notificationExpiryTimer.running)
          return
        toastSurface.expiryRemainingMs = Math.max(
          1, toastSurface.expiryDeadline - Date.now()
        )
        notificationExpiryTimer.stop()
      }

      function resumeNotificationExpiry() {
        if (toastSurface.pointerHovered
            || (root.isFullscreen && !SettingsData.notificationToastsOverFullscreen)
            || notificationExpiryTimer.running
            || toastSurface.expiryRemainingMs <= 0
            || !toastSurface.notification)
          return
        notificationExpiryTimer.interval = toastSurface.expiryRemainingMs
        toastSurface.expiryDeadline = Date.now() + toastSurface.expiryRemainingMs
        notificationExpiryTimer.restart()
      }

      function startPresentationBudgetTimer() {
        if (presentationBudgetTimer.running
            || !toastSurface.notification
            || toastSurface.presentationHidden
            || toastSurface.autoHideHidden
            || toastSurface.pointerHovered
            || (root.isFullscreen && !SettingsData.notificationToastsOverFullscreen)
            || toastSurface.presentationRemainingMs <= 0)
          return
        toastSurface.presentationDeadline = Date.now()
          + toastSurface.presentationRemainingMs
        presentationBudgetTimer.interval =
          toastSurface.presentationRemainingMs
        presentationBudgetTimer.restart()
      }

      function pausePresentationBudgetTimer() {
        if (!presentationBudgetTimer.running)
          return
        toastSurface.presentationRemainingMs = Math.max(
          1, toastSurface.presentationDeadline - Date.now()
        )
        presentationBudgetTimer.stop()
      }

      function resumePresentationBudgetTimer() {
        toastSurface.startPresentationBudgetTimer()
      }

      function updateFullscreenState() {
        if (root.isFullscreen && !SettingsData.notificationToastsOverFullscreen) {
          toastSurface.pauseNotificationExpiry()
          toastSurface.pausePresentationBudgetTimer()
        } else if (root.isFullscreen && toastSurface.presentationHidden) {
          toastSurface.pauseNotificationExpiry()
          toastSurface.pausePresentationBudgetTimer()
        } else {
          if (!root.isFullscreen)
            toastSurface.presentationHidden = false
          if (root.isFullscreen && toastSurface.presentationRemainingMs <= 0) {
            toastSurface.presentationHidden = true
            toastSurface.pauseNotificationExpiry()
            root.reflowToasts()
          } else {
            toastSurface.resumeNotificationExpiry()
            toastSurface.startPresentationBudgetTimer()
          }
        }
      }

      function updateNotification() {
        presentationBudgetTimer.stop()
        toastSurface.presentationHidden = false
        toastSurface.autoHideHidden = false
        toastSurface.presentationRemainingMs = 3000
        toastSurface.presentationDeadline = Date.now() + 3000
        toastSurface.startNotificationExpiry()
        toastSurface.updateFullscreenState()
        root.reflowToasts()
      }

      function invokeAction(action) {
        if (!toastSurface.notification)
          return

        action.invoke()
        if (!toastSurface.notification.resident)
          root.closeToast(toastSurface, "")
      }

      onImplicitHeightChanged: Qt.callLater(function() {
        root.reflowToasts()
      })
      onCriticalToastChanged: Qt.callLater(function() {
        root.reflowToasts()
      })

      Component.onCompleted: toastSurface.updateNotification()

      screen: root.parentScreen
      visible: toastSurface.stackVisible
      anchors {
        top: true
        right: true
      }
      margins {
        top: (root.isFullscreen ? Theme.spaceS : root.barHeight + Theme.spaceXS)
          + toastSurface.stackOffset
        right: Theme.spaceS
      }
      implicitWidth: Math.max(1, Math.min(
        380,
        (root.parentScreen ? root.parentScreen.width : 380) - Theme.spaceM * 2
      ))
      implicitHeight: toastCard.implicitHeight
      color: "transparent"
      surfaceFormat.opaque: false
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "myquickshell-notification-toast-"
        + String(toastSurface.notification ? toastSurface.notification.id : "new")
      WlrLayershell.layer: toastSurface.criticalToast
        || (root.isFullscreen && SettingsData.notificationToastsOverFullscreen)
        ? WlrLayer.Overlay : WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Connections {
        target: toastSurface.notification
        ignoreUnknownSignals: true

        function onSummaryChanged() { toastSurface.updateNotification() }
        function onBodyChanged() { toastSurface.updateNotification() }
        function onActionsChanged() { toastSurface.updateNotification() }
        function onUrgencyChanged() { toastSurface.updateNotification() }
        function onExpireTimeoutChanged() { toastSurface.updateNotification() }
        function onPropertiesChanged() { toastSurface.updateNotification() }

        function onClosed() {
          root.closeToast(toastSurface, "")
        }

        function onTrackedChanged() {
          if (target && !target.tracked)
            root.closeToast(toastSurface, "")
        }
      }

      Timer {
        id: notificationExpiryTimer
        onTriggered: {
          if (toastSurface.notification
              && Number(toastSurface.notification.expireTimeout) === 0
              && SettingsData.notificationPersistentToastAutoHide) {
            toastSurface.expiryRemainingMs = 0
            toastSurface.autoHideHidden = true
            root.reflowToasts()
          } else {
            root.closeToast(toastSurface, "expire")
          }
        }
      }

      Timer {
        id: presentationBudgetTimer
        onTriggered: {
          toastSurface.presentationRemainingMs = 0
          if (root.isFullscreen
              && SettingsData.notificationToastsOverFullscreen) {
            toastSurface.presentationHidden = true
            toastSurface.pauseNotificationExpiry()
          }
          root.reflowToasts()
        }
      }

      Rectangle {
        id: toastCard
        width: toastSurface.width
        implicitHeight: toastColumn.implicitHeight + Theme.spaceM * 2
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainer, 0.96)
        border.width: 1
        border.color: Theme.withAlpha(Theme.outline, 0.35)

        HoverHandler {
          onHoveredChanged: {
            toastSurface.pointerHovered = hovered
            if (hovered) {
              toastSurface.pauseNotificationExpiry()
              toastSurface.pausePresentationBudgetTimer()
            } else {
              toastSurface.resumeNotificationExpiry()
              toastSurface.resumePresentationBudgetTimer()
            }
          }
        }

        ColumnLayout {
          id: toastColumn
          anchors.fill: parent
          anchors.margins: Theme.spaceM
          spacing: Theme.spaceXS

          RowLayout {
            Layout.fillWidth: true

            IconImage {
              Layout.preferredWidth: Theme.iconSize
              Layout.preferredHeight: Theme.iconSize
              source: toastSurface.notification
                ? root.iconSource(toastSurface.notification.appIcon) : ""
              visible: status === Image.Ready
              asynchronous: true
            }

            Text {
              Layout.fillWidth: true
              text: toastSurface.notification
                ? (toastSurface.notification.appName || qsTr("Notification")) : ""
              color: Theme.withAlpha(Theme.surfaceText, 0.7)
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              elide: Text.ElideRight
            }

            DmsIcon {
              name: "close"
              size: Theme.iconSize
              color: Theme.widgetInactiveIconColor

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeToast(toastSurface, "dismiss")
              }
            }
          }

          Text {
            Layout.fillWidth: true
            text: toastSurface.notification ? toastSurface.notification.summary : ""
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
            text: toastSurface.notification ? toastSurface.notification.body : ""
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
            Layout.preferredWidth: 96
            Layout.preferredHeight: 72
            visible: toastSurface.notification !== null
              && toastSurface.notification.image.length > 0

            Image {
              anchors.fill: parent
              source: toastSurface.notification ? toastSurface.notification.image : ""
              fillMode: Image.PreserveAspectFit
              visible: animatedToastImage.status === Image.Error
              asynchronous: true
            }

            AnimatedImage {
              id: animatedToastImage
              anchors.fill: parent
              source: toastSurface.notification ? toastSurface.notification.image : ""
              fillMode: Image.PreserveAspectFit
              playing: visible
              asynchronous: true
            }
          }

          Flow {
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight
            visible: toastSurface.notification !== null
              && (NotificationFocusService.actionsForDisplay(
                  toastSurface.notification
                ).length > 0
                || NotificationFocusService.defaultAction(
                  toastSurface.notification
                ) !== null
                || NotificationFocusService.canFocus(toastSurface.notification))
            spacing: Theme.spaceXS

            Repeater {
              model: NotificationFocusService.actionsForDisplay(
                toastSurface.notification
              )

              delegate: Rectangle {
                required property var modelData
                readonly property real labelWidth: Math.min(
                  180, actionLabel.implicitWidth
                )

                width: actionRow.implicitWidth + Theme.spaceM * 2
                height: actionRow.implicitHeight + Theme.spaceS
                radius: Theme.hoverRadius
                color: Theme.withAlpha(Theme.primary, actionMouse.containsMouse ? 0.2 : 0.1)

                Row {
                  id: actionRow
                  anchors.centerIn: parent
                  spacing: Theme.spaceXS

                  IconImage {
                    visible: toastSurface.notification
                      && toastSurface.notification.hasActionIcons
                    width: visible ? Theme.iconSizeSmall : 0
                    height: visible ? Theme.iconSizeSmall : 0
                    anchors.verticalCenter: parent.verticalCenter
                    source: root.iconSource(modelData.identifier)
                    asynchronous: true
                  }

                  Text {
                    id: actionLabel
                    width: labelWidth
                    text: modelData.text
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
                  onClicked: toastSurface.invokeAction(modelData)
                }
              }
            }

            NotificationOpenButton {
              target: toastSurface.notification
              onInvoked: function(action) { toastSurface.invokeAction(action) }
            }

            NotificationFocusButton {
              target: toastSurface.notification
            }
          }
        }
      }
    }
  }
}
