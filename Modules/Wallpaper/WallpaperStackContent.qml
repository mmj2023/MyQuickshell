import QtQuick
import qs.Common
import qs.Modules.Wallpaper
import qs.Services

Item {
  id: root

  property var targetScreen: null
  property var layers: []
  property bool captureOnly: false
  readonly property bool ready: {
    const expectedCount = Array.isArray(root.layers) ? root.layers.length : 0
    if (root.width <= 0 || root.height <= 0
        || layerRepeater.count !== expectedCount)
      return false
    for (let index = 0; index < layerRepeater.count; index++) {
      const layer = layerRepeater.itemAt(index)
      if (!layer || !layer.captureReady)
        return false
    }
    return true
  }

  Rectangle {
    anchors.fill: parent
    color: Theme.surface
  }

  Repeater {
    id: layerRepeater
    model: root.layers

    delegate: WallpaperLayer {
      required property var modelData
      required property int index

      anchors.fill: parent
      layerData: modelData
      layerIndex: index
      targetScreen: root.targetScreen
      captureOnly: root.captureOnly
      scrollControlsEnabled: !root.captureOnly
        && WallpaperService.scrollLayerIdForScreen(root.targetScreen)
          === modelData.id
    }
  }
}
