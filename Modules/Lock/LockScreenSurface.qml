import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

Item {
  id: root

  required property bool lockSecure
  readonly property var activePlayer: {
    const players = Mpris.players ? Mpris.players.values : []
    return players.find(player => player.isPlaying)
      || players.find(player => String(player.trackTitle || "").trim() !== "")
      || null
  }

  function focusPasswordInput() {
    if (root.lockSecure && passwordInput.enabled && passwordInput.Window.active)
      passwordInput.forceActiveFocus(Qt.OtherFocusReason)
  }

  Connections {
    target: passwordInput.Window.window

    function onActiveChanged() {
      if (passwordInput.Window.active)
        Qt.callLater(root.focusPasswordInput)
    }
  }

  onLockSecureChanged: Qt.callLater(root.focusPasswordInput)

  Rectangle {
    anchors.fill: parent
    color: Theme.surface
  }

  Column {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.top
    anchors.topMargin: Math.max(Theme.spaceXL, parent.height * 0.16)
    spacing: Theme.spaceS

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: ClockService.timeString
      color: Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Math.min(112, root.height * 0.16)
      font.weight: Font.Light
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: ClockService.weekdayString + ", " + ClockService.dateString
      color: Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Theme.fontSizeMedium * 1.4
      visible: SettingsData.lockScreenShowDate
    }
  }

  Column {
    anchors.centerIn: parent
    width: Math.min(420, parent.width - Theme.spaceXL * 2)
    spacing: Theme.spaceM

    Rectangle {
      width: parent.width
      height: passwordInput.implicitHeight + Theme.spaceM * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      TextInput {
        id: passwordInput
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        focus: true
        enabled: !LockScreenService.authenticating
          || LockScreenService.awaitingPamResponse
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData
        color: Theme.surfaceText
        selectionColor: Theme.primary
        selectedTextColor: Theme.primaryText
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMedium
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        text: LockScreenService.passwordBuffer

        onTextEdited: LockScreenService.setPassword(text)
        onAccepted: LockScreenService.tryUnlock()
        Keys.onReturnPressed: LockScreenService.tryUnlock()
        onEnabledChanged: {
          if (enabled)
            Qt.callLater(root.focusPasswordInput)
        }

        TapHandler {
          onTapped: passwordInput.forceActiveFocus(Qt.MouseFocusReason)
        }

        Connections {
          target: LockScreenService
          function onPasswordBufferChanged() {
            if (passwordInput.text !== LockScreenService.passwordBuffer)
              passwordInput.text = LockScreenService.passwordBuffer
          }
        }

        Text {
          anchors.fill: parent
          verticalAlignment: Text.AlignVCenter
          text: LockScreenService.awaitingPamResponse
            ? "Enter password"
            : (LockScreenService.authenticating
              ? "Authenticating…" : "Enter password")
          color: Theme.surfaceVariantText
          font: passwordInput.font
          visible: passwordInput.text.length === 0
        }
      }
    }

    Row {
      width: parent.width
      height: Theme.spaceXL + Theme.spaceS
      spacing: Theme.spaceS

      Rectangle {
        width: (parent.width - parent.spacing) * 0.66
        height: parent.height
        radius: Theme.cornerRadius
        color: Theme.primary
        opacity: LockScreenService.authenticating ? 0.55 : 1

        Text {
          anchors.centerIn: parent
          text: LockScreenService.awaitingPamResponse ? "Continue"
            : (LockScreenService.authenticating ? "Authenticating…" : "Unlock")
          color: Theme.primaryText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          font.weight: Font.DemiBold
        }

        MouseArea {
          anchors.fill: parent
          enabled: !LockScreenService.authenticating
            || LockScreenService.awaitingPamResponse
          cursorShape: Qt.PointingHandCursor
          onClicked: LockScreenService.tryUnlock()
        }
      }

      Rectangle {
        width: (parent.width - parent.spacing) * 0.34
        height: parent.height
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainerHigh, 0.9)
        visible: SettingsData.lockScreenShowNotificationCount
          && NotificationService.count > 0

        Text {
          anchors.centerIn: parent
          text: NotificationService.count + " notifications"
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
        }
      }
    }

    Text {
      width: parent.width
      visible: LockScreenService.statusMessage !== ""
      text: LockScreenService.statusMessage
      color: LockScreenService.authError ? Theme.error : Theme.surfaceText
      font.family: Theme.fontFamily
      font.pixelSize: Theme.fontSizeSmall
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
    }

    Rectangle {
      width: parent.width
      visible: SettingsData.lockScreenShowMediaPlayer
        && root.activePlayer !== null
      height: mediaRow.implicitHeight + Theme.spaceM * 2
      radius: Theme.cornerRadius
      color: Theme.withAlpha(Theme.surfaceContainer, 0.88)
      border.width: 1
      border.color: Theme.withAlpha(Theme.outlineVariant, 0.7)

      Row {
        id: mediaRow
        anchors.fill: parent
        anchors.margins: Theme.spaceM
        spacing: Theme.spaceS

        Column {
          width: parent.width - Theme.spaceXL * 3 - parent.spacing * 3
          anchors.verticalCenter: parent.verticalCenter
          spacing: Theme.spaceXXS

          Text {
            width: parent.width
            text: root.activePlayer
              ? (root.activePlayer.trackTitle || "Unknown track") : ""
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
          }

          Text {
            width: parent.width
            text: root.activePlayer
              ? (root.activePlayer.trackArtist || "Unknown artist") : ""
            color: Theme.surfaceVariantText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            elide: Text.ElideRight
          }
        }

        MouseArea {
          width: Theme.spaceXL
          height: Theme.spaceXL
          anchors.verticalCenter: parent.verticalCenter
          enabled: root.activePlayer !== null && root.activePlayer.canGoPrevious
          onClicked: root.activePlayer.previous()

          DmsIcon {
            anchors.centerIn: parent
            name: "skip_previous"
            color: Theme.surfaceText
          }
        }

        MouseArea {
          width: Theme.spaceXL
          height: Theme.spaceXL
          anchors.verticalCenter: parent.verticalCenter
          enabled: root.activePlayer !== null && root.activePlayer.canGoNext
          onClicked: root.activePlayer.next()

          DmsIcon {
            anchors.centerIn: parent
            name: "skip_next"
            color: Theme.surfaceText
          }
        }

        MouseArea {
          width: Theme.spaceXL
          height: Theme.spaceXL
          anchors.verticalCenter: parent.verticalCenter
          enabled: root.activePlayer !== null
            && root.activePlayer.canTogglePlaying
          onClicked: root.activePlayer.togglePlaying()

          DmsIcon {
            anchors.centerIn: parent
            name: root.activePlayer !== null && root.activePlayer.isPlaying
              ? "pause" : "play_arrow"
            color: Theme.primary
          }
        }
      }
    }
  }

  Row {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Theme.spaceXL
    spacing: Theme.spaceS

    Repeater {
      model: [
        { label: "Suspend", action: "suspend", icon: "bedtime" },
        { label: "Restart", action: "reboot", icon: "restart_alt" },
        { label: "Power off", action: "poweroff", icon: "power_settings_new" }
      ]

      delegate: Rectangle {
        required property var modelData
        width: powerLabel.implicitWidth + Theme.spaceM * 2
        height: Theme.spaceXL + Theme.spaceS
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainer, 0.85)

        Text {
          id: powerLabel
          anchors.centerIn: parent
          text: modelData.label
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: LockScreenService.powerAction(modelData.action)
        }
      }
    }
  }

  Text {
    anchors.right: parent.right
    anchors.bottom: parent.bottom
    anchors.margins: Theme.spaceM
    text: root.lockSecure ? "Session locked" : "Securing session…"
    color: Theme.withAlpha(Theme.surfaceText, 0.8)
    font.family: Theme.fontFamily
    font.pixelSize: Theme.fontSizeSmall
  }
}
