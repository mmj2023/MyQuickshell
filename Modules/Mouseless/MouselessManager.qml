import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Common
import qs.Services

Item {
  Variants {
    model: Quickshell.screens

    delegate: PanelWindow {
      id: mouselessWindow

      required property var modelData

      screen: modelData
      visible: MouselessService.mode !== "closed"
        && MouselessService.targetScreenName === String(modelData.name)
      anchors {
        top: true
        right: true
        bottom: true
        left: true
      }
      color: "transparent"
      surfaceFormat.opaque: false
      focusable: visible
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "myquickshell-mouseless"
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: visible
        ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

      Rectangle {
        anchors.fill: parent
        color: MouselessService.mode === "grid"
          ? Theme.withAlpha(Theme.scrim, 0.12) : "transparent"
      }

      Item {
        id: gridView
        anchors.fill: parent
        visible: MouselessService.mode === "grid"

        Repeater {
          model: MouselessService.selectionDepth === 0
              || (MouselessService.awaitingConfirmation
                  && MouselessService.selectionDepth === 1)
            ? MouselessService.gridKeys.length : 16

          delegate: Rectangle {
            required property int index
            readonly property bool baseGrid:
              MouselessService.selectionDepth === 0
              || (MouselessService.awaitingConfirmation
                  && MouselessService.selectionDepth === 1)
            readonly property bool finalGrid:
              MouselessService.selectionDepth === 2
              && !MouselessService.awaitingConfirmation
            readonly property int parentCell: MouselessService.selectedCell
            readonly property int parentColumn:
              parentCell % MouselessService.baseGridColumns
            readonly property int parentRow:
              Math.floor(parentCell / MouselessService.baseGridColumns)
            readonly property int subcellColumn:
              MouselessService.selectedSubcell
              % MouselessService.refinementGridSize
            readonly property int subcellRow:
              Math.floor(
                MouselessService.selectedSubcell
                / MouselessService.refinementGridSize
              )
            readonly property real firstCellWidth:
              gridView.width / MouselessService.baseGridColumns
            readonly property real firstCellHeight:
              gridView.height / MouselessService.baseGridRows
            readonly property real refinementCellWidth:
              firstCellWidth / MouselessService.refinementGridSize
            readonly property real refinementCellHeight:
              firstCellHeight / MouselessService.refinementGridSize
            readonly property real cellWidth:
              baseGrid ? firstCellWidth
                : finalGrid
                  ? refinementCellWidth / MouselessService.refinementGridSize
                  : refinementCellWidth
            readonly property real cellHeight:
              baseGrid ? firstCellHeight
                : finalGrid
                  ? refinementCellHeight / MouselessService.refinementGridSize
                  : refinementCellHeight
            readonly property bool selectedForConfirmation:
              MouselessService.awaitingConfirmation
              && ((baseGrid && index === parentCell)
                  || (!baseGrid && MouselessService.selectionDepth === 2
                      && index === MouselessService.selectedSubcell))

            x: baseGrid
              ? (index % MouselessService.baseGridColumns) * cellWidth
              : parentColumn * firstCellWidth
                + (finalGrid ? subcellColumn * refinementCellWidth : 0)
                + (index % MouselessService.refinementGridSize) * cellWidth
            y: baseGrid
              ? Math.floor(index / MouselessService.baseGridColumns) * cellHeight
              : parentRow * firstCellHeight
                + (finalGrid ? subcellRow * refinementCellHeight : 0)
                + Math.floor(
                  index / MouselessService.refinementGridSize
                ) * cellHeight
            width: cellWidth
            height: cellHeight
            color: selectedForConfirmation
              ? Theme.withAlpha(Theme.primary, 0.28)
              : baseGrid
                ? Theme.withAlpha(Theme.surfaceContainerHigh, 0.08)
                : Theme.withAlpha(Theme.primary, 0.12)
            border.width: Theme.spaceXXS
            border.color: selectedForConfirmation
              ? Theme.primary
              : Theme.withAlpha(Theme.primary, 0.8)

            Text {
              anchors.centerIn: parent
              text: MouselessService.gridKeys[index].toUpperCase()
              color: Theme.surfaceText
              font.family: Theme.monoFontFamily
              font.pixelSize: Math.round(Math.min(
                Theme.fontSizeLarge, parent.width / 4
              ))
              font.weight: Font.Bold
            }
          }
        }
      }

      Rectangle {
        id: helpPanel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Theme.spaceL
        width: Math.min(
          mouselessWindow.width - Theme.spaceXL * 2,
          helpText.width + Theme.spaceL * 2
        )
        height: helpText.implicitHeight + Theme.spaceS * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainerHigh
        border.width: Theme.spaceXXS
        border.color: Theme.outlineVariant

        Text {
          id: helpText
          anchors.centerIn: parent
          width: Math.min(mouselessWindow.width - Theme.spaceXL * 4,
                          implicitWidth)
          text: MouselessService.mode === "free"
            ? qsTr("FREE  ·  HJKL/arrows move  ·  Space/R/E hold buttons  ·  M , . / scroll  ·  Tab grid  ·  Esc close")
            : MouselessService.selectionDepth === 0
              ? qsTr("Grid: choose 6×5 cell  ·  Space refine  ·  Enter click  ·  M move  ·  Tab free")
              : MouselessService.awaitingConfirmation
                ? qsTr("Space to refine  ·  Enter clicks center  ·  Backspace undo")
                : MouselessService.selectionDepth === 1
                  ? qsTr("Choose 4×4 subcell  ·  Space refine  ·  Enter click  ·  Backspace undo")
                  : qsTr("Choose final 4×4 cell  ·  Shift right-click  ·  Alt drag  ·  Backspace undo")
          color: Theme.surfaceText
          font.family: Theme.fontFamily
          font.pixelSize: Theme.fontSizeSmall
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          wrapMode: Text.Wrap
        }
      }

      Connections {
        target: mouselessWindow.WlrLayershell

        function onWindowConnected() {
          MouselessService.makeWindowPointerTransparent(
            mouselessWindow.WlrLayershell._backingWindow
          )
        }
      }

      Item {
        id: keyHandler
        anchors.fill: parent
        focus: mouselessWindow.visible

        Keys.onPressed: function(event) {
          if (MouselessService.handleKeyPressed(
                event.key, event.text, event.modifiers, event.isAutoRepeat
              ))
            event.accepted = true
        }

        Keys.onReleased: function(event) {
          if (MouselessService.handleKeyReleased(event.key))
            event.accepted = true
        }
      }

      onVisibleChanged: {
        if (visible)
          Qt.callLater(function() { keyHandler.forceActiveFocus() })
      }

      Component.onCompleted: {
        if (visible)
          Qt.callLater(function() { keyHandler.forceActiveFocus() })
      }
    }
  }
}
