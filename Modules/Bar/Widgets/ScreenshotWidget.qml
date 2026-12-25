import QtQuick
import Quickshell
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

BasePill {
  id: root

  property var barWindow: null
  property var parentScreen: null
  property int popupX: 0
  property int popupY: 0
  property string pendingDirectory: ""
  property string pendingMode: "region"
  property int pendingDelaySeconds: 0
  property string pendingFormat: "webp"
  property bool pendingRememberRegion: true
  property bool pendingShowMagnifier: true
  property bool pendingMagnifierSquare: false
  property bool pendingShowPointer: true
  property bool pendingShowOcrLoading: true
  property string pendingOcrLanguages: "eng"
  property bool pendingOcrUseVlm: false
  property string settingsError: ""

  onClicked: ScreenshotService.start()
  onRightClicked: function(x, y) {
    root.openConfiguration(x, y)
  }

  function openConfiguration(x, y) {
    root.pendingDirectory = SettingsData.screenshotDirectory
    root.pendingMode = SettingsData.screenshotMode
    root.pendingDelaySeconds = SettingsData.screenshotDelaySeconds
    root.pendingFormat = ["png", "webp", "avif"].indexOf(
      SettingsData.screenshotFormat
    ) >= 0 ? SettingsData.screenshotFormat : "png"
    ScreenshotService.pendingShortcut = SettingsData.screenshotShortcut
      || ScreenshotService.defaultShortcut
    ScreenshotService.pendingLiveAnnotationShortcut =
      SettingsData.liveAnnotationShortcut || "SUPER + X"
    ScreenshotService.pendingPassthroughShortcut =
      SettingsData.annotationPassthroughShortcut || "ALT + SHIFT + X"
    root.pendingRememberRegion = SettingsData.screenshotRememberRegion
    root.pendingShowMagnifier = SettingsData.screenshotShowMagnifier
    root.pendingMagnifierSquare = SettingsData.screenshotMagnifierSquare
    root.pendingShowPointer = SettingsData.screenshotShowPointer
    root.pendingShowOcrLoading = SettingsData.screenshotShowOcrLoading
    root.pendingOcrLanguages = SettingsData.screenshotOcrLanguages || "eng"
    root.pendingOcrUseVlm = SettingsData.screenshotOcrUseVlm
    root.settingsError = ""
    if (!root.barWindow)
      return

    const point = root.mapToItem(root.barWindow.contentItem, x, y)
    const popupWidth = configPopup.implicitWidth
    const popupHeight = configPopup.implicitHeight
    const screenWidth = root.parentScreen ? root.parentScreen.width : root.barWindow.width
    const screenHeight = root.parentScreen ? root.parentScreen.height : root.barWindow.height
    root.popupX = Math.round(Math.max(
      Theme.spaceS,
      Math.min(screenWidth - popupWidth - Theme.spaceS,
        point.x + root.width / 2 - popupWidth / 2)
    ))
    const below = point.y + root.height + Theme.spaceXS
    root.popupY = Math.round(below + popupHeight <= screenHeight
      ? below : Math.max(Theme.spaceXS, point.y - popupHeight - Theme.spaceXS))
    configPopup.visible = true
  }

  function missingOcrLanguages() {
    return ScreenshotService.missingOcrLanguages(root.pendingOcrLanguages)
  }

  function saveConfiguration() {
    if (root.pendingDirectory.trim() === SettingsData.screenshotDirectory
        && root.pendingMode === SettingsData.screenshotMode
        && root.pendingDelaySeconds === SettingsData.screenshotDelaySeconds
        && root.pendingFormat === SettingsData.screenshotFormat
        && root.pendingRememberRegion === SettingsData.screenshotRememberRegion
        && root.pendingShowMagnifier === SettingsData.screenshotShowMagnifier
        && root.pendingMagnifierSquare === SettingsData.screenshotMagnifierSquare
        && root.pendingShowPointer === SettingsData.screenshotShowPointer
        && root.pendingShowOcrLoading
          === SettingsData.screenshotShowOcrLoading
        && root.pendingOcrLanguages.trim()
          === SettingsData.screenshotOcrLanguages
        && root.pendingOcrUseVlm === SettingsData.screenshotOcrUseVlm) {
      root.settingsError = ""
      configPopup.visible = false
      return
    }
    if (!SettingsData.setMany({
      screenshotDirectory: root.pendingDirectory.trim(),
      screenshotMode: root.pendingMode,
      screenshotDelaySeconds: root.pendingDelaySeconds,
      screenshotFormat: root.pendingFormat,
      screenshotRememberRegion: root.pendingRememberRegion,
      screenshotLastRegion: root.pendingRememberRegion
        ? SettingsData.screenshotLastRegion : ({}),
      screenshotShowMagnifier: root.pendingShowMagnifier,
      screenshotMagnifierSquare: root.pendingMagnifierSquare,
      screenshotShowPointer: root.pendingShowPointer,
      screenshotShowOcrLoading: root.pendingShowOcrLoading,
      screenshotOcrLanguages: root.pendingOcrLanguages.trim(),
      screenshotOcrUseVlm: root.pendingOcrUseVlm
    })) {
      root.settingsError = qsTr("Could not save screenshot settings.")
      return
    }
    if (!root.pendingRememberRegion)
      ScreenshotService.lastSelection = null
    root.settingsError = ""
    configPopup.visible = false
  }

  content: Component {
    Row {
      spacing: Theme.spaceXS
      anchors.verticalCenter: parent.verticalCenter

      DmsIcon {
        anchors.verticalCenter: parent.verticalCenter
        name: "screenshot_monitor"
        size: root.iconSize(-2)
        color: Theme.widgetIconColor
      }
    }
  }

  PopupWindow {
    id: configPopup
    anchor.window: root.barWindow
    anchor.rect.x: root.popupX
    anchor.rect.y: root.popupY
    visible: false
    grabFocus: true
    color: "transparent"
    surfaceFormat.opaque: false
    readonly property int maxPopupHeight: root.parentScreen
      ? Math.max(240, root.parentScreen.height
        - (root.barWindow ? root.barWindow.height : 0)
        - Theme.spaceXS * 2 - Theme.spaceL)
      : 600
    implicitWidth: Math.max(1, Math.min(360,
      (root.parentScreen ? root.parentScreen.width : 360) - Theme.spaceL * 2))
    implicitHeight: Math.min(
      configColumn.implicitHeight + Theme.spaceL * 2,
      maxPopupHeight
    )
    onVisibleChanged: {
      if (!visible && ScreenshotService.shortcutCaptureActive)
        ScreenshotService.cancelShortcutCapture()
    }

    Rectangle {
      id: shortcutConfigSurface
      anchors.fill: parent
      focus: configPopup.visible
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (ScreenshotService.shortcutCaptureActive
            && ScreenshotService.captureShortcut(event.key, event.modifiers))
          event.accepted = true
      }
      radius: Theme.cornerRadius
      color: Theme.withAlpha(
        Theme.widgetBaseBackgroundColor, SettingsData.popupTransparency
      )
      border.width: 1
      border.color: Theme.withAlpha(Theme.outline, 0.35)

      Flickable {
        anchors.fill: parent
        anchors.margins: Theme.spaceL
        clip: true
        contentWidth: width
        contentHeight: configColumn.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: configColumn
          width: parent.width
          spacing: Theme.spaceM

        Row {
          width: parent.width
          height: Theme.spaceXL

          Text {
            width: parent.width - closeLabel.implicitWidth
            height: parent.height
            text: qsTr("Screenshot settings")
            color: Theme.widgetTextColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.DemiBold
            verticalAlignment: Text.AlignVCenter
          }

          Text {
            id: closeLabel
            width: implicitWidth
            height: parent.height
            text: qsTr("Done")
            color: Theme.primary
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            verticalAlignment: Text.AlignVCenter

            MouseArea {
              anchors.fill: parent
              anchors.margins: -Theme.spaceXS
              cursorShape: Qt.PointingHandCursor
              onClicked: configPopup.visible = false
            }
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Text {
            width: parent.width
            text: qsTr("Screenshot shortcut")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Text {
            width: parent.width
            text: qsTr("Shortcut: %1").arg(ScreenshotService.pendingShortcut)
            color: Theme.surfaceText
            font.family: Theme.monoFontFamily
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
          }

          Text {
            width: parent.width
            text: ScreenshotService.shortcutStatus
            color: ScreenshotService.shortcutStatusIsError
              ? Theme.error : Theme.surfaceVariantText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            wrapMode: Text.Wrap
          }

          Row {
            width: parent.width
            spacing: Theme.spaceS

            Rectangle {
              width: (parent.width - parent.spacing) / 2
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: recordShortcutMouse.containsMouse
                ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

              Text {
                anchors.fill: parent
                text: ScreenshotService.shortcutCaptureActive
                  ? qsTr("Press a shortcut…") : qsTr("Record shortcut")
                color: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
              }

              MouseArea {
                id: recordShortcutMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                  ScreenshotService.beginShortcutCapture()
                  shortcutConfigSurface.forceActiveFocus()
                }
              }
            }

            Rectangle {
              width: (parent.width - parent.spacing) / 2
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: applyShortcutMouse.containsMouse
                ? Theme.withAlpha(Theme.primary, 0.22) : Theme.primary
              opacity: ScreenshotService.shortcutCheckPending
                || ScreenshotService.shortcutApplyPending ? 0.55 : 1

              Text {
                anchors.fill: parent
                text: qsTr("Apply shortcut")
                color: Theme.primaryText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
              }

              MouseArea {
                id: applyShortcutMouse
                anchors.fill: parent
                enabled: !ScreenshotService.shortcutCheckPending
                  && !ScreenshotService.shortcutApplyPending
                hoverEnabled: true
                onClicked: ScreenshotService.applyShortcut()
              }
            }
          }

          Text {
            width: parent.width
            text: qsTr("Checks Hyprland and Lua config binds before applying.")
            color: Theme.widgetInactiveIconColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }
        }

        Repeater {
          model: [
            {
              action: "liveAnnotation",
              title: qsTr("Live annotation shortcut")
            },
            {
              action: "passthrough",
              title: qsTr("Pointer passthrough shortcut")
            }
          ]

          delegate: Column {
            required property var modelData
            width: parent.width
            spacing: Theme.spaceXS

            function shortcutText() {
              return modelData.action === "liveAnnotation"
                ? ScreenshotService.pendingLiveAnnotationShortcut
                : ScreenshotService.pendingPassthroughShortcut
            }

            function shortcutStatus() {
              return modelData.action === "liveAnnotation"
                ? ScreenshotService.liveAnnotationShortcutStatus
                : ScreenshotService.passthroughShortcutStatus
            }

            Text {
              width: parent.width
              text: modelData.title
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
            }

            Text {
              width: parent.width
              text: qsTr("Shortcut: %1").arg(parent.shortcutText())
              color: Theme.surfaceText
              font.family: Theme.monoFontFamily
              font.pixelSize: Theme.fontSizeSmall
              wrapMode: Text.Wrap
            }

            Text {
              width: parent.width
              text: parent.shortcutStatus()
              visible: text !== ""
              color: text.startsWith(qsTr("Not applied"))
                ? Theme.error : Theme.surfaceVariantText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              wrapMode: Text.Wrap
            }

            Row {
              width: parent.width
              spacing: Theme.spaceS

              Rectangle {
                width: (parent.width - parent.spacing) / 2
                height: Theme.spaceXL
                radius: Theme.hoverRadius
                color: recordAuxShortcutMouse.containsMouse
                  ? Theme.withAlpha(Theme.surfaceText, 0.12)
                  : "transparent"

                Text {
                  anchors.fill: parent
                  text: ScreenshotService.shortcutCaptureActive
                    && ScreenshotService.shortcutCaptureAction
                      === modelData.action
                    ? qsTr("Press a shortcut…") : qsTr("Record shortcut")
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  elide: Text.ElideRight
                }

                MouseArea {
                  id: recordAuxShortcutMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  onClicked: {
                    ScreenshotService.beginAuxiliaryShortcutCapture(
                      modelData.action
                    )
                    shortcutConfigSurface.forceActiveFocus()
                  }
                }
              }

              Rectangle {
                width: (parent.width - parent.spacing) / 2
                height: Theme.spaceXL
                radius: Theme.hoverRadius
                color: applyAuxShortcutMouse.containsMouse
                  ? Theme.withAlpha(Theme.primary, 0.22) : Theme.primary
                opacity: ScreenshotService.shortcutCheckPending
                  || ScreenshotService.shortcutApplyPending ? 0.55 : 1

                Text {
                  anchors.fill: parent
                  text: qsTr("Apply shortcut")
                  color: Theme.primaryText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  font.weight: Font.DemiBold
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  elide: Text.ElideRight
                }

                MouseArea {
                  id: applyAuxShortcutMouse
                  anchors.fill: parent
                  enabled: !ScreenshotService.shortcutCheckPending
                    && !ScreenshotService.shortcutApplyPending
                    && !ScreenshotService.shortcutCaptureActive
                  hoverEnabled: true
                  onClicked: ScreenshotService.applyAuxiliaryShortcut(
                    modelData.action
                  )
                }
              }
            }

            Text {
              width: parent.width
              text: qsTr("Conflicts are left unapplied; the current Hyprland bind is preserved.")
              color: Theme.widgetInactiveIconColor
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall - 1
              wrapMode: Text.Wrap
            }
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Text {
            width: parent.width
            text: qsTr("Save directory")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Rectangle {
            width: parent.width
            height: Theme.spaceXL * 1.5
            radius: Theme.hoverRadius
            color: Theme.withAlpha(
              Theme.surfaceContainerHigh, SettingsData.popupTransparency
            )
            border.width: 1
            border.color: Theme.withAlpha(Theme.outlineVariant, 0.5)

            TextInput {
              anchors.fill: parent
              anchors.leftMargin: Theme.spaceS
              anchors.rightMargin: Theme.spaceS
              text: root.pendingDirectory
              color: Theme.surfaceText
              selectionColor: Theme.withAlpha(Theme.primary, 0.35)
              selectedTextColor: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              verticalAlignment: TextInput.AlignVCenter
              selectByMouse: true
              clip: true
              onTextEdited: root.pendingDirectory = text
            }
          }

          Text {
            width: parent.width
            text: qsTr("Leave blank to use %1").arg(
              ScreenshotService.defaultScreenshotDirectory
            )
            color: Theme.widgetInactiveIconColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Text {
            text: qsTr("Capture options")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Repeater {
            model: [
              {
                label: qsTr("Remember the last region"),
                key: "rememberRegion"
              },
              {
                label: qsTr("Show pixel magnifier"),
                key: "showMagnifier"
              },
              {
                label: qsTr("Use a square magnifier"),
                key: "magnifierSquare"
              },
              {
                label: qsTr("Show pointer in screenshot"),
                key: "showPointer"
              }
            ]

            delegate: Rectangle {
              id: optionDelegate
              required property var modelData
              width: parent.width
              height: Theme.spaceXL
              radius: Theme.hoverRadius
              color: optionMouse.containsMouse
                ? Theme.withAlpha(Theme.primary, 0.12) : "transparent"

              function optionEnabled() {
                if (modelData.key === "rememberRegion")
                  return root.pendingRememberRegion
                if (modelData.key === "showMagnifier")
                  return root.pendingShowMagnifier
                if (modelData.key === "magnifierSquare")
                  return root.pendingMagnifierSquare
                return root.pendingShowPointer
              }

              Row {
                anchors.fill: parent
                spacing: Theme.spaceS

                Rectangle {
                  width: Theme.spaceM
                  height: Theme.spaceM
                  anchors.verticalCenter: parent.verticalCenter
                  radius: Theme.hoverRadius
                  color: optionDelegate.optionEnabled()
                    ? Theme.primary : "transparent"
                  border.width: 1
                  border.color: optionDelegate.optionEnabled()
                    ? Theme.primary : Theme.outline

                  Text {
                    anchors.centerIn: parent
                    visible: optionDelegate.optionEnabled()
                    text: "✓"
                    color: Theme.primaryText
                    font.pixelSize: Theme.fontSizeSmall - 1
                  }
                }

                Text {
                  height: parent.height
                  text: modelData.label
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  verticalAlignment: Text.AlignVCenter
                }
              }

              MouseArea {
                id: optionMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                  if (modelData.key === "rememberRegion") {
                    const enabled = !root.pendingRememberRegion
                    const updates = {
                      screenshotRememberRegion: enabled
                    }
                    if (!enabled)
                      updates.screenshotLastRegion = ({})
                    if (!SettingsData.setMany(updates)) {
                      root.settingsError = qsTr("Could not save screenshot settings.")
                      return
                    }
                    root.pendingRememberRegion = enabled
                    if (!enabled)
                      ScreenshotService.lastSelection = null
                  } else if (modelData.key === "showMagnifier")
                    root.pendingShowMagnifier = !root.pendingShowMagnifier
                  else if (modelData.key === "magnifierSquare")
                    root.pendingMagnifierSquare = !root.pendingMagnifierSquare
                  else
                    root.pendingShowPointer = !root.pendingShowPointer
                }
              }
            }
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Text {
            text: qsTr("Capture mode")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Row {
            spacing: Theme.spaceXS

            Repeater {
              model: [
                { label: qsTr("Region"), value: "region" },
                { label: qsTr("Display"), value: "display" }
              ]

              delegate: Rectangle {
                required property var modelData
                width: (configColumn.width - Theme.spaceXS) / 2
                height: Theme.spaceXL
                radius: Theme.hoverRadius
                color: root.pendingMode === modelData.value
                  ? Theme.withAlpha(Theme.primary, 0.2) : "transparent"

                Text {
                  anchors.fill: parent
                  text: modelData.label
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                  anchors.fill: parent
                  onClicked: root.pendingMode = modelData.value
                }
              }
            }
          }

          Text {
            text: root.pendingMode === "display"
              ? qsTr("Choose a display to capture its full screen.")
              : qsTr("Drag a region on any display.")
            color: Theme.widgetInactiveIconColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Text {
            text: qsTr("Capture delay")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Row {
            spacing: Theme.spaceXS

            Repeater {
              model: [0, 3, 5, 10]

              delegate: Rectangle {
                required property int modelData
                width: (configColumn.width - Theme.spaceXS * 3) / 4
                height: Theme.spaceXL
                radius: Theme.hoverRadius
                color: root.pendingDelaySeconds === modelData
                  ? Theme.withAlpha(Theme.primary, 0.2) : "transparent"

                Text {
                  anchors.fill: parent
                  text: modelData === 0 ? qsTr("Off") : qsTr("%1s").arg(modelData)
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                  anchors.fill: parent
                  onClicked: root.pendingDelaySeconds = modelData
                }
              }
            }
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Text {
            text: qsTr("Image format")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Row {
            spacing: Theme.spaceXS

            Repeater {
              model: ["png", "webp", "avif"]

              delegate: Rectangle {
                required property string modelData
                width: (configColumn.width - Theme.spaceXS * 2) / 3
                height: Theme.spaceXL
                radius: Theme.hoverRadius
                color: root.pendingFormat === modelData
                  ? Theme.withAlpha(Theme.primary, 0.2) : "transparent"

                Text {
                  anchors.fill: parent
                  text: modelData.toUpperCase()
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                  anchors.fill: parent
                  onClicked: root.pendingFormat = modelData
                }
              }
            }
          }

          Text {
            text: qsTr("WebP needs cwebp; AVIF uses the optional avifenc encoder.")
            color: Theme.widgetInactiveIconColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }
        }

        Column {
          width: parent.width
          spacing: Theme.spaceXS

          Rectangle {
            width: parent.width
            height: vlmToggleRow.implicitHeight + Theme.spaceS * 2
            radius: Theme.hoverRadius
            color: vlmToggleMouse.containsMouse
              ? Theme.withAlpha(Theme.primary, 0.12) : "transparent"

            Row {
              id: vlmToggleRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Theme.spaceS
              anchors.rightMargin: Theme.spaceS
              spacing: Theme.spaceS

              Rectangle {
                width: 16
                height: 16
                radius: Theme.hoverRadius
                anchors.verticalCenter: parent.verticalCenter
                color: root.pendingOcrUseVlm ? Theme.primary : "transparent"
                border.width: 1.5
                border.color: root.pendingOcrUseVlm
                  ? Theme.primary : Theme.outline

                Text {
                  anchors.centerIn: parent
                  text: "✓"
                  visible: root.pendingOcrUseVlm
                  color: Theme.primaryText
                  font.pixelSize: 11
                  font.bold: true
                }
              }

              Column {
                width: parent.width - 16 - Theme.spaceS
                spacing: 2

                Text {
                  width: parent.width
                  text: qsTr("Use RapidOCR for UI text")
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  wrapMode: Text.WordWrap
                }

                Text {
                  width: parent.width
                  text: qsTr("Better dark-mode & UI text detection (~/.local/share/myquickshell/ocr-venv); falls back to Tesseract.")
                  color: Theme.widgetInactiveIconColor
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall - 2
                  wrapMode: Text.WordWrap
                }
              }
            }

            MouseArea {
              id: vlmToggleMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: {
                const enabled = !root.pendingOcrUseVlm
                if (!SettingsData.setMany({
                  screenshotOcrUseVlm: enabled
                })) {
                  root.settingsError = qsTr("Could not save screenshot settings.")
                  return
                }
                root.pendingOcrUseVlm = enabled
                root.settingsError = ""
              }
            }
          }

          Rectangle {
            width: parent.width
            height: ocrLoadingToggleRow.implicitHeight + Theme.spaceS * 2
            radius: Theme.hoverRadius
            color: ocrLoadingToggleMouse.containsMouse
              ? Theme.withAlpha(Theme.primary, 0.12) : "transparent"

            Row {
              id: ocrLoadingToggleRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Theme.spaceS
              anchors.rightMargin: Theme.spaceS
              spacing: Theme.spaceS

              Rectangle {
                width: 16
                height: 16
                radius: Theme.hoverRadius
                anchors.verticalCenter: parent.verticalCenter
                color: root.pendingShowOcrLoading
                  ? Theme.primary : "transparent"
                border.width: 1.5
                border.color: root.pendingShowOcrLoading
                  ? Theme.primary : Theme.outline

                Text {
                  anchors.centerIn: parent
                  text: "✓"
                  visible: root.pendingShowOcrLoading
                  color: Theme.primaryText
                  font.pixelSize: 11
                  font.bold: true
                }
              }

              Column {
                width: parent.width - 16 - Theme.spaceS
                spacing: 2

                Text {
                  width: parent.width
                  text: qsTr("Show text recognition loading animation")
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  wrapMode: Text.WordWrap
                }

                Text {
                  width: parent.width
                  text: qsTr("Show a loading indicator while Select text is recognizing the selected region.")
                  color: Theme.widgetInactiveIconColor
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall - 2
                  wrapMode: Text.WordWrap
                }
              }
            }

            MouseArea {
              id: ocrLoadingToggleMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: {
                const enabled = !root.pendingShowOcrLoading
                if (!SettingsData.setMany({
                  screenshotShowOcrLoading: enabled
                })) {
                  root.settingsError = qsTr("Could not save screenshot settings.")
                  return
                }
                root.pendingShowOcrLoading = enabled
                root.settingsError = ""
              }
            }
          }

          Text {
            text: qsTr("OCR languages")
            color: Theme.surfaceText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
          }

          Rectangle {
            width: parent.width
            height: Theme.spaceXL * 1.5
            radius: Theme.hoverRadius
            color: Theme.withAlpha(
              Theme.surfaceContainerHigh, SettingsData.popupTransparency
            )
            border.width: 1
            border.color: Theme.withAlpha(Theme.outlineVariant, 0.5)

            TextInput {
              anchors.fill: parent
              anchors.leftMargin: Theme.spaceS
              anchors.rightMargin: Theme.spaceS
              text: root.pendingOcrLanguages
              color: Theme.surfaceText
              selectionColor: Theme.withAlpha(Theme.primary, 0.35)
              selectedTextColor: Theme.surfaceText
              font.family: Theme.monoFontFamily
              font.pixelSize: Theme.fontSizeSmall
              verticalAlignment: TextInput.AlignVCenter
              selectByMouse: true
              clip: true
              onTextEdited: root.pendingOcrLanguages = text
            }
          }

          Text {
            width: parent.width
            text: ScreenshotService.ocrLanguagesLoaded
              ? qsTr("Installed: %1").arg(
                ScreenshotService.ocrAvailableLanguages.join(", ")
              )
              : ScreenshotService.ocrLanguageLoadError !== ""
                ? qsTr("Could not read installed Tesseract languages.")
                : qsTr("Checking installed Tesseract languages…")
            color: ScreenshotService.ocrLanguageLoadError !== ""
              ? Theme.error : Theme.widgetInactiveIconColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }

          Text {
            width: parent.width
            text: qsTr("Use + between codes, for example eng+spa. Recognition of emoji and Nerd Font icons depends on the OCR model and may be limited.")
            color: Theme.widgetInactiveIconColor
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }

          Rectangle {
            width: parent.width
            height: Theme.spaceXL
            visible: ScreenshotService.ocrLanguagesLoaded
              && root.missingOcrLanguages().length > 0
            radius: Theme.hoverRadius
            color: Theme.primary
            opacity: ScreenshotService.ocrLanguageInstallPending ? 0.55 : 1

            Text {
              anchors.fill: parent
              text: ScreenshotService.ocrLanguageInstallPending
                ? qsTr("Installing language models…")
                : qsTr("Install selected language models")
              color: Theme.primaryText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              font.weight: Font.DemiBold
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              anchors.fill: parent
              enabled: !ScreenshotService.ocrLanguageInstallPending
              hoverEnabled: true
              onClicked: ScreenshotService.installOcrLanguages(
                root.pendingOcrLanguages
              )
            }
          }

          Text {
            width: parent.width
            visible: ScreenshotService.ocrLanguageInstallError !== ""
            text: ScreenshotService.ocrLanguageInstallError
            color: Theme.error
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall - 1
            wrapMode: Text.Wrap
          }
        }

        Text {
          width: parent.width
          visible: root.settingsError !== ""
          text: root.settingsError
          color: Theme.error
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          wrapMode: Text.Wrap
        }

        Row {
          width: parent.width
          spacing: Theme.spaceS

          Rectangle {
            width: (parent.width - parent.spacing) / 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: defaultMouse.containsMouse
              ? Theme.withAlpha(Theme.surfaceText, 0.12) : "transparent"

            Text {
              anchors.fill: parent
              text: qsTr("Use default")
              color: Theme.surfaceText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: defaultMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: root.pendingDirectory = ""
            }
          }

          Rectangle {
            width: (parent.width - parent.spacing) / 2
            height: Theme.spaceXL
            radius: Theme.hoverRadius
            color: saveMouse.containsMouse
              ? Theme.withAlpha(Theme.primary, 0.22) : Theme.primary

            Text {
              anchors.fill: parent
              text: qsTr("Save")
              color: Theme.primaryText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              font.weight: Font.DemiBold
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
              id: saveMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: root.saveConfiguration()
            }
          }
        }
      }
      }
    }
  }
}
