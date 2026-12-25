import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Common
import qs.Modules.Bar.Widgets
import qs.Services

Item {
  id: root

  function isTargetScreen(screen) {
    const focused = LauncherService.focusedMonitorName()
    return !focused || screen.name === focused
  }

  Variants {
    model: Quickshell.screens

    delegate: PanelWindow {
      id: launcherWindow
      required property var modelData
      screen: modelData
      visible: LauncherService.visible && root.isTargetScreen(modelData)
      anchors {
        top: true
        bottom: true
        left: true
        right: true
      }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      surfaceFormat.opaque: false
      WlrLayershell.namespace: "myquickshell-launcher"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: visible
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      onVisibleChanged: {
        if (visible)
          Qt.callLater(queryInput.forceActiveFocus)
      }

      Connections {
        target: LauncherService
        function onNvimSnapshotChanged() {
          queryInput.cursorPosition = LauncherService.nvimCursorPosition
          if (LauncherService.nvimSelectionStart >= 0
              && LauncherService.nvimSelectionEnd > LauncherService.nvimSelectionStart)
            queryInput.select(
              LauncherService.nvimSelectionStart,
              LauncherService.nvimSelectionEnd
            )
          else
            queryInput.deselect()
        }
      }

      Component {
        id: launcherResultDelegate

        Item {
          id: resultRow
          required property var modelData
          width: parent ? parent.width : 0
          height: isImageResult
            ? Theme.spaceXL * 8
            : Theme.spaceXL * 2 + Theme.spaceXS
          readonly property int resultIndex: modelData.resultIndex
          readonly property bool isHistoryResult:
            modelData.provider === "history" || modelData.history === true
          readonly property bool isImageResult: modelData.kind === "image"
          readonly property bool isSymbolResult: modelData.kind === "symbol"

          Rectangle {
            anchors.fill: parent
            radius: Theme.hoverRadius
            color: resultRow.resultIndex === LauncherService.selectedIndex
              ? Theme.withAlpha(Theme.primary, 0.18)
              : "transparent"

            Item {
              id: resultContent
              anchors.fill: parent
              anchors.leftMargin: Theme.spaceS
              anchors.rightMargin: Theme.spaceS
              layer.enabled: resultRow.isHistoryResult
                && SettingsData.launcherBlurHistoryResults
                && !resultMouseArea.containsMouse
              layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1.0
              }

              Column {
                id: resultStack
                anchors.fill: parent
                spacing: resultRow.isImageResult ? Theme.spaceXXS : 0

                Row {
                  width: parent.width
                  height: resultRow.isImageResult
                    ? parent.height - imageActions.height - resultStack.spacing
                    : parent.height
                  spacing: Theme.spaceM

                  Item {
                    width: resultRow.isImageResult
                      ? Theme.spaceXL * 5 : Theme.spaceXL
                    height: parent.height

                    Rectangle {
                      id: imagePreviewFrame
                      visible: resultRow.isImageResult
                      width: parent.width
                      height: Math.min(parent.height, Theme.spaceXL * 5)
                      anchors.centerIn: parent
                      radius: Theme.cornerRadius
                      color: Theme.surfaceContainerHighest
                      clip: true

                      Image {
                        anchors.fill: parent
                        source: resultRow.modelData.thumbnailUrl
                          || resultRow.modelData.imageUrl || ""
                        asynchronous: true
                        cache: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.width: width
                        sourceSize.height: height
                      }
                    }

                    Image {
                      id: resultLogoImage
                      anchors.centerIn: parent
                      visible: !resultRow.isImageResult
                        && resultRow.modelData.kind === "web-result"
                        && status === Image.Ready
                      width: Theme.spaceXL + Theme.spaceXS
                      height: width
                      source: resultRow.modelData.faviconUrl || ""
                      asynchronous: true
                      cache: true
                      fillMode: Image.PreserveAspectFit
                      sourceSize.width: width * 2
                      sourceSize.height: height * 2
                    }

                    Text {
                      visible: resultRow.isSymbolResult
                      anchors.centerIn: parent
                      text: resultRow.modelData.glyph || ""
                      color: Theme.surfaceText
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeMedium
                      horizontalAlignment: Text.AlignHCenter
                      verticalAlignment: Text.AlignVCenter
                    }

                    IconImage {
                      visible: !resultRow.isImageResult
                        && !resultRow.isSymbolResult
                        && !resultLogoImage.visible
                      anchors.centerIn: parent
                      implicitSize: Theme.spaceXL
                      asynchronous: false
                      source: {
                        const item = resultRow.modelData
                        if (item.kind === "file") {
                          return DesktopService.iconSource(
                            DesktopService.iconNameFor({
                              isDirectory: false,
                              isDesktopEntry: false,
                              name: item.label,
                              path: item.path
                            })
                          )
                        }
                        const appId = item.appId
                          || (item.entry ? item.entry.id : "")
                        const entryIcon = item.icon
                          ? Theme.themedIconPath(item.icon) : ""
                        if (entryIcon)
                          return entryIcon
                        return appId
                          ? Theme.getAppIcon(appId)
                          : Theme.themedIconPath(
                            item.icon || (item.kind === "command"
                              ? "utilities-terminal"
                              : "system-search")
                          )
                      }
                    }
                  }

                  Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                      - (resultRow.isImageResult
                        ? Theme.spaceXL * 5 : Theme.spaceXL)
                      - Theme.spaceM
                    spacing: Theme.spaceXXS

                    Text {
                      width: parent.width
                      text: resultRow.modelData.label
                      color: Theme.surfaceText
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeMedium
                      elide: Text.ElideRight
                    }

                    Text {
                      width: parent.width
                      visible: !!resultRow.modelData.description
                      text: resultRow.modelData.description || ""
                      color: Theme.surfaceVariantText
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeSmall
                      elide: Text.ElideRight
                    }
                  }
                }

                Row {
                  id: imageActions
                  width: parent.width
                  height: resultRow.isImageResult
                    ? Theme.spaceXL * 2 : 0
                  spacing: Theme.spaceXS
                  visible: resultRow.isImageResult

                  Item { width: Theme.spaceXL * 5 }

                  Rectangle {
                    width: (parent.width - Theme.spaceXL * 5
                      - parent.spacing * 2) / 2
                    height: parent.height
                    radius: Theme.hoverRadius
                    color: copyImageMouse.containsMouse
                      ? Theme.withAlpha(Theme.primary, 0.2)
                      : Theme.withAlpha(Theme.surfaceContainerHighest, 0.75)

                    Text {
                      anchors.centerIn: parent
                      text: qsTr("Copy image")
                      color: Theme.surfaceText
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeSmall
                    }

                    MouseArea {
                      id: copyImageMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: LauncherService.selectResult(
                        resultRow.resultIndex
                      )
                      onClicked: LauncherService.copyImage(resultRow.modelData)
                    }
                  }

                  Rectangle {
                    width: (parent.width - Theme.spaceXL * 5
                      - parent.spacing * 2) / 2
                    height: parent.height
                    radius: Theme.hoverRadius
                    color: saveImageMouse.containsMouse
                      ? Theme.withAlpha(Theme.primary, 0.2)
                      : Theme.withAlpha(Theme.surfaceContainerHighest, 0.75)

                    Text {
                      anchors.centerIn: parent
                      text: qsTr("Save image")
                      color: Theme.surfaceText
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeSmall
                    }

                    MouseArea {
                      id: saveImageMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onEntered: LauncherService.selectResult(
                        resultRow.resultIndex
                      )
                      onClicked: {
                        if (LauncherService.prepareImageSave(
                              resultRow.modelData
                            ))
                          imageSaveDialog.open()
                      }
                    }
                  }
                }
              }
            }
          }

          MouseArea {
            id: resultMouseArea
            z: -1
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: LauncherService.selectResult(resultRow.resultIndex)
            onClicked: {
              LauncherService.selectResult(resultRow.resultIndex)
              LauncherService.activate(
                LauncherService.results[resultRow.resultIndex]
              )
            }
          }
        }
      }

      Item {
        id: overlay
        anchors.fill: parent

        Rectangle {
          anchors.fill: parent
          color: Theme.withAlpha(Theme.scrim, 0.34)

          MouseArea {
            anchors.fill: parent
            onClicked: LauncherService.close()
          }
        }

        Rectangle {
          id: launcherCard
          width: Math.max(1, Math.min(parent.width - Theme.spaceXL * 2, 900))
          height: Math.max(1, Math.min(
            parent.height - Theme.spaceXL * 2,
            launcherContent.implicitHeight + Theme.spaceL * 2
          ))
          anchors.centerIn: parent
          radius: Theme.cornerRadius
          color: Theme.withAlpha(
            Theme.widgetBaseBackgroundColor,
            SettingsData.popupTransparency
          )
          border.width: 1
          border.color: Theme.withAlpha(Theme.outline, 0.4)
          clip: true

          Column {
            id: launcherContent
            anchors.fill: parent
            anchors.margins: Theme.spaceL
            spacing: Theme.spaceM

            Row {
              width: parent.width
              height: Theme.spaceXL * 2
              spacing: Theme.spaceM

              DmsIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: Theme.spaceXL
                color: Theme.primary
              }

              TextInput {
                id: queryInput
                width: parent.width - Theme.spaceXL * 4 - Theme.spaceM * 2
                height: parent.height
                text: LauncherService.query
                readOnly: LauncherService.nvimAvailable
                cursorVisible: LauncherService.nvimAvailable && activeFocus
                cursorDelegate: Rectangle {
                  width: LauncherService.nvimMode.startsWith("i")
                    ? 2 : Math.max(2, queryInput.font.pixelSize * 0.6)
                  height: queryInput.cursorRectangle.height
                  color: LauncherService.nvimMode.startsWith("i")
                    ? Theme.primary : Theme.withAlpha(Theme.primary, 0.62)
                }
                color: Theme.surfaceText
                selectionColor: Theme.withAlpha(Theme.primary, 0.35)
                selectedTextColor: Theme.surfaceText
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(Theme.fontSizeMedium * 1.3)
                verticalAlignment: TextInput.AlignVCenter
                selectByMouse: !LauncherService.nvimAvailable
                clip: true
                function canAcceptHistoryCompletion() {
                  const completion = LauncherService.historyCompletion
                  if (!completion || completion.length <= text.length
                      || completion.toLowerCase().indexOf(
                        text.toLowerCase()
                      ) !== 0)
                    return false
                  if (LauncherService.nvimAvailable)
                    return LauncherService.nvimMode.startsWith("i")
                      && LauncherService.nvimCursorPosition === text.length
                      && LauncherService.nvimSelectionStart < 0
                  return cursorPosition === text.length && selectionStart < 0
                }

                function acceptHistoryCompletion() {
                  if (!canAcceptHistoryCompletion())
                    return false
                  const completion = LauncherService.historyCompletion
                  LauncherService.setQuery(completion)
                  if (LauncherService.nvimAvailable)
                    LauncherService.nvimSetCursor(completion.length)
                  else
                    cursorPosition = completion.length
                  return true
                }

                onTextEdited: {
                  if (!LauncherService.nvimAvailable)
                    LauncherService.setQuery(text)
                }
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: function(event) {
                  if (event.key === Qt.Key_Escape) {
                    if (LauncherService.nvimAvailable
                        && !LauncherService.nvimMode.startsWith("n")) {
                      LauncherService.nvimInput("<Esc>")
                    } else {
                      LauncherService.close()
                    }
                    event.accepted = true
                  } else if (LauncherService.selectedItem
                      && LauncherService.selectedItem.kind === "image"
                      && event.modifiers === Qt.ControlModifier
                      && event.key === Qt.Key_C) {
                    LauncherService.copyImage(LauncherService.selectedItem)
                    event.accepted = true
                  } else if (LauncherService.selectedItem
                      && LauncherService.selectedItem.kind === "image"
                      && event.modifiers === Qt.ControlModifier
                      && event.key === Qt.Key_S) {
                    if (LauncherService.prepareImageSave(
                          LauncherService.selectedItem
                        ))
                      imageSaveDialog.open()
                    event.accepted = true
                  } else if ((event.modifiers & Qt.ControlModifier) !== 0
                      && (event.key === Qt.Key_Left
                        || event.key === Qt.Key_Right)) {
                    if (LauncherService.focusNextGroup(
                      event.key === Qt.Key_Left ? -1 : 1
                    )) {
                      event.accepted = true
                    } else if (LauncherService.nvimAvailable) {
                      const input = NotesService.keyForNvim(event)
                      if (input)
                        LauncherService.nvimInput(input)
                      event.accepted = true
                    }
                  } else if ((event.modifiers & Qt.ControlModifier) !== 0
                      && (event.key === Qt.Key_Up
                        || event.key === Qt.Key_Down)) {
                    if (LauncherService.navigateCommandHistory(
                      event.key === Qt.Key_Up ? -1 : 1
                    )) {
                      event.accepted = true
                    } else if (LauncherService.nvimAvailable) {
                      const input = NotesService.keyForNvim(event)
                      if (input)
                        LauncherService.nvimInput(input)
                      event.accepted = true
                    }
                  } else if (event.key === Qt.Key_Right
                      && event.modifiers === Qt.NoModifier
                      && canAcceptHistoryCompletion()) {
                    acceptHistoryCompletion()
                    event.accepted = true
                  } else if (event.key === Qt.Key_Up) {
                    LauncherService.moveSelection(-1)
                    event.accepted = true
                  } else if (event.key === Qt.Key_Down) {
                    LauncherService.moveSelection(1)
                    event.accepted = true
                  } else if (event.key === Qt.Key_Tab
                      && (event.modifiers & Qt.ControlModifier) !== 0) {
                    LauncherService.focusNextSubGroup(
                      (event.modifiers & Qt.ShiftModifier) !== 0 ? -1 : 1
                    )
                    event.accepted = true
                  } else if (event.key === Qt.Key_Tab) {
                    if (!LauncherService.completeCommandInput()
                        && !acceptHistoryCompletion())
                      LauncherService.completeSelection()
                    event.accepted = true
                  } else if (event.key === Qt.Key_Return
                      || event.key === Qt.Key_Enter) {
                    if (LauncherService.results.length > 0)
                      LauncherService.activate(
                        LauncherService.results[LauncherService.selectedIndex]
                      )
                    event.accepted = true
                  } else if (LauncherService.nvimAvailable) {
                    const input = NotesService.keyForNvim(event)
                    if (input)
                      LauncherService.nvimInput(input)
                    event.accepted = true
                  }
                }

                Text {
                  x: queryInput.positionToRectangle(
                    queryInput.cursorPosition
                  ).x
                  width: Math.max(0, parent.width - x)
                  height: parent.height
                  visible: queryInput.canAcceptHistoryCompletion()
                  text: LauncherService.historyCompletion.slice(
                    queryInput.text.length
                  )
                  color: Theme.surfaceVariantText
                  font.family: queryInput.font.family
                  font.pixelSize: queryInput.font.pixelSize
                  verticalAlignment: Text.AlignVCenter
                  elide: Text.ElideRight
                  z: 1
                  layer.enabled: visible
                    && SettingsData.launcherBlurHistoryResults
                  layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 1.0
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  visible: LauncherService.nvimAvailable
                  acceptedButtons: Qt.LeftButton
                  preventStealing: true
                  cursorShape: Qt.IBeamCursor
                  property int anchorPosition: 0

                  function editorPosition(mouse) {
                    return Math.max(0, Math.min(
                      queryInput.length,
                      queryInput.positionAt(mouse.x, mouse.y)
                    ))
                  }

                  onPressed: function(mouse) {
                    queryInput.forceActiveFocus()
                    anchorPosition = editorPosition(mouse)
                    queryInput.cursorPosition = anchorPosition
                    queryInput.deselect()
                    LauncherService.nvimSetCursor(anchorPosition)
                    mouse.accepted = true
                  }

                  onPositionChanged: function(mouse) {
                    if (!pressed)
                      return
                    const position = editorPosition(mouse)
                    const start = Math.min(anchorPosition, position)
                    const end = Math.max(anchorPosition, position)
                    if (end > start) {
                      queryInput.select(start, end)
                      LauncherService.nvimSetSelection(
                        anchorPosition, position
                      )
                    }
                  }
                }
              }

              Rectangle {
                width: Theme.spaceXL * 2
                height: Theme.spaceXL * 2
                radius: Theme.pillRadius
                color: settingsMouse.containsMouse
                  ? Theme.withAlpha(Theme.primary, 0.2) : "transparent"

                DmsIcon {
                  anchors.centerIn: parent
                  name: "tune"
                  size: Theme.spaceL
                  color: Theme.widgetIconColor
                }

                MouseArea {
                  id: settingsMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: LauncherService.openSettings()
                }
              }
            }

            Rectangle {
              width: parent.width
              height: 1
              color: Theme.withAlpha(Theme.outlineVariant, 0.5)
            }

            Column {
              id: webAiOverview
              width: parent.width
              spacing: Theme.spaceXS
              visible: LauncherService.query.trim().startsWith("@")
                && LauncherService.webAiQuery
                  === LauncherService.query.trim().slice(1).trim()
                    .replace(/^!\s*/, "")
                && (LauncherService.webAiPending
                  || LauncherService.webAiStatus !== ""
                  || LauncherService.webAiThinking !== ""
                  || LauncherService.webAiSummary !== ""
                  || LauncherService.webAiMessages.length > 0)

              Text {
                width: parent.width
                text: LauncherService.webAiActiveModel
                  ? qsTr("AI Overview · %1").arg(
                    LauncherService.webAiActiveModel
                  )
                  : qsTr("AI Overview · OpenRouter")
                color: Theme.primary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                elide: Text.ElideRight
              }

              Flickable {
                id: webAiConversationViewport
                width: parent.width
                height: Math.min(
                  webAiConversationContent.implicitHeight,
                  Theme.spaceXL * 12
                )
                visible: webAiConversationContent.implicitHeight > 0
                clip: true
                contentWidth: width
                contentHeight: webAiConversationContent.implicitHeight
                interactive: contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                rightMargin: Theme.spaceS

                Column {
                  id: webAiConversationContent
                  width: webAiConversationViewport.width
                  spacing: Theme.spaceXS
                  onImplicitHeightChanged: {
                    if (webAiConversationViewport.contentHeight
                        > webAiConversationViewport.height) {
                      webAiConversationViewport.contentY =
                        webAiConversationViewport.contentHeight
                        - webAiConversationViewport.height
                    }
                  }

                  Text {
                    width: parent.width
                    visible: LauncherService.webAiThinking !== ""
                    text: qsTr("Thought process: %1")
                      .arg(LauncherService.webAiThinking)
                    color: Theme.surfaceVariantText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    font.italic: true
                    wrapMode: Text.Wrap
                  }

                  Text {
                    width: parent.width
                    visible: LauncherService.webAiSummary !== ""
                    text: LauncherService.webAiSummary
                    textFormat: Text.MarkdownText
                    color: Theme.surfaceText
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    wrapMode: Text.Wrap
                    onLinkActivated: function(link) {
                      LauncherService.openWebLink(link)
                    }
                  }

                  Repeater {
                    model: LauncherService.webAiMessages

                    delegate: Text {
                      required property var modelData
                      width: webAiConversationContent.width
                      text: modelData.text
                      textFormat: modelData.role === "assistant"
                        ? Text.MarkdownText : Text.PlainText
                      color: modelData.role === "assistant"
                        ? Theme.surfaceText : Theme.primary
                      font.family: Theme.fontFamily
                      font.pixelSize: Theme.fontSizeSmall
                      wrapMode: Text.Wrap
                      onLinkActivated: function(link) {
                        LauncherService.openWebLink(link)
                      }
                    }
                  }
                }

                ScrollBar.vertical: ScrollBar {
                  width: Theme.spaceXS
                  policy: ScrollBar.AsNeeded
                  background: Rectangle { color: "transparent" }
                  contentItem: Rectangle {
                    implicitWidth: Theme.spaceXXS
                    radius: Theme.pillRadius
                    color: Theme.withAlpha(Theme.primary, 0.62)
                  }
                }
              }

              Text {
                width: parent.width
                visible: LauncherService.webAiStatus !== ""
                  || LauncherService.webAiPending
                text: LauncherService.webAiStatus !== ""
                  ? LauncherService.webAiStatus
                  : qsTr("Generating AI overview…")
                color: LauncherService.webAiError !== ""
                  ? Theme.error : Theme.surfaceVariantText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall - 1
                wrapMode: Text.Wrap
              }

              Row {
                width: parent.width
                spacing: Theme.spaceXS
                visible: LauncherService.webAiSessionId !== ""
                  && LauncherService.webAiSummary !== ""

                TextField {
                  id: webAiChatInput
                  width: parent.width - webAiSendButton.width
                    - parent.spacing
                  height: Theme.spaceXL * 2
                  placeholderText: qsTr("Ask a follow-up…")
                  enabled: !LauncherService.webAiPending
                  color: Theme.surfaceText
                  font.family: Theme.fontFamily
                  font.pixelSize: Theme.fontSizeSmall
                  selectByMouse: true
                  background: Rectangle {
                    radius: Theme.cornerRadius
                    color: Theme.withAlpha(
                      Theme.surfaceContainerHighest, 0.75
                    )
                    border.width: 1
                    border.color: webAiChatInput.activeFocus
                      ? Theme.primary : Theme.outlineVariant
                  }
                  onAccepted: {
                    if (LauncherService.sendWebAiMessage(text))
                      clear()
                  }
                }

                Rectangle {
                  id: webAiSendButton
                  width: Theme.spaceXL * 2
                  height: Theme.spaceXL * 2
                  radius: Theme.hoverRadius
                  color: webAiSendMouse.containsMouse
                    ? Theme.withAlpha(Theme.primary, 0.24)
                    : Theme.withAlpha(Theme.surfaceContainerHighest, 0.75)
                  opacity: LauncherService.webAiPending ? 0.5 : 1

                  Text {
                    anchors.centerIn: parent
                    text: qsTr("Ask")
                    color: Theme.primary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                  }

                  MouseArea {
                    id: webAiSendMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !LauncherService.webAiPending
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (LauncherService.sendWebAiMessage(webAiChatInput.text))
                        webAiChatInput.clear()
                    }
                  }
                }
              }
            }

            Flickable {
              id: resultsViewport
              width: parent.width
              height: Math.min(resultsRow.implicitHeight, Theme.spaceXL * 20)
              visible: LauncherService.resultGroups.length > 0
              clip: true
              contentWidth: resultsRow.implicitWidth
              contentHeight: resultsRow.implicitHeight
              flickableDirection: Flickable.HorizontalFlick
              interactive: contentWidth > width
              boundsBehavior: Flickable.StopAtBounds

              ScrollBar.horizontal: ScrollBar {
                height: Theme.spaceXS
                policy: ScrollBar.AsNeeded
                background: Rectangle { color: "transparent" }
                contentItem: Rectangle {
                  implicitHeight: Theme.spaceXXS
                  radius: Theme.pillRadius
                  color: Theme.withAlpha(Theme.primary, 0.62)
                }
              }

                Row {
                  id: resultsRow
                  spacing: Theme.spaceM

                  Repeater {
                    model: LauncherService.resultGroups

                    delegate: Column {
                      id: groupColumn
                      required property int index
                      required property var modelData
                      width: Math.max(
                        Theme.spaceXL * 6,
                        (resultsViewport.width
                          - Theme.spaceM * (LauncherService.resultGroups.length - 1))
                          / Math.max(1, LauncherService.resultGroups.length)
                      )
                      spacing: Theme.spaceS

                      Text {
                        width: parent.width
                        text: modelData.title
                        color: Theme.primary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                      }

                      ListView {
                        id: groupItems
                        width: parent.width
                        readonly property bool isApplications:
                          modelData.title === qsTr("Applications")
                        readonly property int selectedApplicationIndex:
                          modelData.items.findIndex(item =>
                            item.id === LauncherService.selectedApplicationId
                          )
                        height: isApplications
                          ? Theme.spaceXL * 9
                          : Math.min(contentHeight, Theme.spaceXL * 18)
                        rightMargin: Theme.spaceS
                        clip: true
                        spacing: 0
                        interactive: contentHeight > height
                        model: modelData.items
                        currentIndex: isApplications
                          ? selectedApplicationIndex
                          : modelData.resultIndices.indexOf(
                              LauncherService.selectedIndex
                            )
                        highlightFollowsCurrentItem: false
                        boundsBehavior: Flickable.StopAtBounds

                        onCurrentIndexChanged: {
                          if (currentIndex >= 0)
                            positionViewAtIndex(
                              currentIndex, ListView.Contain
                            )
                        }

                        ScrollBar.vertical: ScrollBar {
                          width: Theme.spaceXS
                          policy: ScrollBar.AsNeeded
                          background: Rectangle { color: "transparent" }
                          contentItem: Rectangle {
                            implicitWidth: Theme.spaceXXS
                            radius: Theme.pillRadius
                            color: Theme.withAlpha(Theme.primary, 0.62)
                          }
                        }

                        delegate: launcherResultDelegate
                      }

                      Repeater {
                        model: modelData.title === qsTr("Applications")
                          && LauncherService.selectedApplicationActions.length > 0
                          ? [LauncherService.selectedApplicationActions] : []

                        delegate: Column {
                          required property var modelData
                          width: groupColumn.width
                          spacing: Theme.spaceXS

                          Text {
                            width: parent.width
                            text: qsTr("Desktop actions")
                            color: Theme.primary
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                          }

                          ListView {
                            width: parent.width
                            height: Theme.spaceXL * 8
                            rightMargin: Theme.spaceS
                            clip: true
                            spacing: 0
                            interactive: contentHeight > height
                            model: modelData
                            currentIndex: modelData.findIndex(item =>
                              item.resultIndex === LauncherService.selectedIndex
                            )
                            highlightFollowsCurrentItem: false
                            boundsBehavior: Flickable.StopAtBounds

                            onCurrentIndexChanged: {
                              if (currentIndex >= 0)
                                positionViewAtIndex(
                                  currentIndex, ListView.Contain
                                )
                            }

                            ScrollBar.vertical: ScrollBar {
                              width: Theme.spaceXS
                              policy: ScrollBar.AsNeeded
                              background: Rectangle { color: "transparent" }
                              contentItem: Rectangle {
                                implicitWidth: Theme.spaceXXS
                                radius: Theme.pillRadius
                                color: Theme.withAlpha(Theme.primary, 0.62)
                              }
                            }

                            delegate: launcherResultDelegate
                          }
                        }
                      }

                      Column {
                        visible: modelData.title === qsTr("Applications")
                          && LauncherService.selectedApplicationActions.length === 0
                        width: parent.width
                        spacing: Theme.spaceXS

                        Text {
                          width: parent.width
                          text: qsTr("Desktop actions")
                          color: Theme.primary
                          font.family: Theme.fontFamily
                          font.pixelSize: Theme.fontSizeSmall
                          font.weight: Font.DemiBold
                          elide: Text.ElideRight
                        }

                        Item {
                          width: parent.width
                          height: Theme.spaceXL * 8

                          Text {
                            anchors.centerIn: parent
                            text: modelData.items.length > 0
                              ? qsTr("No desktop actions for this application")
                              : qsTr("No matching applications")
                            color: Theme.surfaceVariantText
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignHCenter
                          }
                        }
                      }
                    }
                  }
                }
              }

            Text {
              visible: (LauncherService.results.length === 0
                && LauncherService.query !== "")
                || (LauncherService.webSearchError !== ""
                  && LauncherService.query.trim().startsWith("@"))
              width: parent.width
              text: LauncherService.webSearchStatus !== ""
                && LauncherService.query.trim().startsWith("@")
                ? LauncherService.webSearchStatus
                : LauncherService.menuError !== ""
                  ? LauncherService.menuError
                  : LauncherService.commandError !== ""
                    ? LauncherService.commandError
                    : qsTr("No matching results")
              color: (LauncherService.webSearchError !== ""
                && LauncherService.query.trim().startsWith("@"))
                || LauncherService.menuError !== ""
                || LauncherService.commandError !== ""
                ? Theme.error : Theme.surfaceVariantText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall
              wrapMode: Text.Wrap
            }

            Row {
              width: parent.width
              spacing: Theme.spaceL

              Text {
                width: parent.width - nvimStatus.implicitWidth - Theme.spaceL
                text: LauncherService.selectedItem
                  && LauncherService.selectedItem.kind === "image"
                  ? qsTr("Ctrl+C copy image · Ctrl+S save image · ↑↓ results · Ctrl+←/→ section")
                  : qsTr("↑↓ results · Ctrl+↑/↓ history · Ctrl+Tab subsection · Ctrl+←/→ section · Enter select/run · Tab accept/complete · Esc close")
                color: Theme.widgetInactiveIconColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
              }

              Text {
                id: nvimStatus
                text: LauncherService.nvimAvailable
                  ? qsTr("Neovim · %1").arg(
                    LauncherService.nvimMode.startsWith("i") ? qsTr("INSERT")
                      : LauncherService.nvimMode.startsWith("v")
                        || LauncherService.nvimMode.startsWith("V")
                        || LauncherService.nvimMode === "\u0016"
                        ? qsTr("VISUAL")
                        : LauncherService.nvimMode.startsWith("n")
                          ? qsTr("NORMAL")
                          : LauncherService.nvimMode.startsWith("c")
                            ? qsTr("COMMAND")
                            : LauncherService.nvimMode.toUpperCase()
                  )
                  : LauncherService.nvimStarting
                    ? qsTr("Starting Neovim…") : qsTr("Text input")
                color: LauncherService.nvimAvailable
                  ? Theme.primary : Theme.widgetInactiveIconColor
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall - 1
              }
            }

            Text {
              visible: LauncherService.nvimError !== ""
                || LauncherService.lastCommandStatus !== ""
              width: parent.width
              text: LauncherService.nvimError !== ""
                ? LauncherService.nvimError : LauncherService.lastCommandStatus
              color: LauncherService.nvimError !== ""
                || LauncherService.commandError !== ""
                ? Theme.error : Theme.surfaceVariantText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall - 1
              wrapMode: Text.Wrap
            }

            Text {
              visible: LauncherService.imageActionStatus !== ""
              width: parent.width
              text: LauncherService.imageActionStatus
              color: LauncherService.imageActionError
                ? Theme.error : Theme.surfaceVariantText
              font.family: Theme.fontFamily
              font.pixelSize: Theme.fontSizeSmall - 1
              wrapMode: Text.Wrap
            }
          }
        }
      }

      FileDialog {
        id: imageSaveDialog
        title: qsTr("Save image")
        fileMode: FileDialog.SaveFile
        currentFile: LauncherService.imageSaveSuggestion(
          LauncherService.pendingImageSave
        )
        nameFilters: [
          qsTr("Images (*.png *.jpg *.jpeg *.webp *.gif *.avif *.bmp *.svg)"),
          qsTr("All files (*)")
        ]
        defaultSuffix: LauncherService.imageFileExtension(
          LauncherService.pendingImageSave
        ) || "img"
        onAccepted: LauncherService.saveImageToFile(
          LauncherService.pendingImageSave, selectedFile
        )
        onRejected: LauncherService.pendingImageSave = null
      }
    }
  }
}
