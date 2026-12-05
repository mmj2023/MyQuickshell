import QtQuick
import QtQuick.Effects
import qs.Common
import qs.Services

Item {
  id: root

  required property var modelData
  required property int index
  required property Item sourceItem
  property var sourcePixelSize: Qt.size(0, 0)
  property bool saving: false
  property real regionX: 0
  property real regionY: 0

  readonly property var bounds:
    ScreenshotService.annotationBounds(modelData, true, true)
  readonly property var shapeBounds:
    ScreenshotService.annotationBounds(modelData, false, true)
  readonly property var points: modelData.points || []
  readonly property real regionLeft: points.length > 0
    ? Math.min(points[0].x, points[points.length - 1].x) : 0
  readonly property real regionTop: points.length > 0
    ? Math.min(points[0].y, points[points.length - 1].y) : 0
  readonly property real regionWidth: points.length > 0
    ? Math.abs(points[points.length - 1].x - points[0].x) : 0
  readonly property real regionHeight: points.length > 0
    ? Math.abs(points[points.length - 1].y - points[0].y) : 0
  readonly property real zoom: Math.max(0.05, Number(modelData.zoom) || 1)
  readonly property real stretchX:
    Math.max(0.05, Number(modelData.stretchX) || 1)
  readonly property real stretchY:
    Math.max(0.05, Number(modelData.stretchY) || 1)
  readonly property real sourceScaleX: sourcePixelSize.width > 0
    && sourceItem.width > 0
    ? Math.max(1, sourcePixelSize.width / sourceItem.width) : 1
  readonly property real sourceScaleY: sourcePixelSize.height > 0
    && sourceItem.height > 0
    ? Math.max(1, sourcePixelSize.height / sourceItem.height) : 1
  readonly property rect advancedSourceRect: {
    const secure = root.modelData.tool === "pixelate"
      && root.modelData.pixelateMode === "secure"
    const padX = secure ? 1 / root.sourceScaleX : 0
    const padY = secure ? 1 / root.sourceScaleY : 0
    const left = Math.max(0, root.regionLeft - padX)
    const top = Math.max(0, root.regionTop - padY)
    const right = Math.min(root.sourceItem.width,
      root.regionLeft + root.regionWidth + padX)
    const bottom = Math.min(root.sourceItem.height,
      root.regionTop + root.regionHeight + padY)
    return Qt.rect(left, top, Math.max(1 / root.sourceScaleX, right - left),
      Math.max(1 / root.sourceScaleY, bottom - top))
  }
  readonly property size advancedSourceTextureSize: Qt.size(
    Math.max(1, Math.ceil(advancedSourceRect.width * sourceScaleX)),
    Math.max(1, Math.ceil(advancedSourceRect.height * sourceScaleY))
  )
  readonly property vector4d advancedSafeArea: {
    const scaleX = root.advancedSourceTextureSize.width
      / root.advancedSourceRect.width
    const scaleY = root.advancedSourceTextureSize.height
      / root.advancedSourceRect.height
    return Qt.vector4d(
      (root.regionLeft - root.advancedSourceRect.x) * scaleX,
      (root.regionTop - root.advancedSourceRect.y) * scaleY,
      root.regionWidth * scaleX,
      root.regionHeight * scaleY
    )
  }

  x: bounds ? bounds.left - (saving ? regionX : 0) : 0
  y: bounds ? bounds.top - (saving ? regionY : 0) : 0
  width: bounds ? Math.max(1, bounds.right - bounds.left) : 1
  height: bounds ? Math.max(1, bounds.bottom - bounds.top) : 1
  visible: !!bounds
    && (ScreenshotService.phase === "annotate" || saving)

  transform: Scale {
    origin.x: root.width / 2
    origin.y: root.height / 2
    xScale: root.zoom * root.stretchX
    yScale: root.zoom * root.stretchY
  }

  Item {
    id: annotationArtwork
    anchors.fill: parent
    layer.enabled: (root.modelData.erasures || []).length > 0
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: ShaderEffectSource {
        sourceItem: erasureMask
        hideSource: true
        live: true
      }
    }

    Canvas {
      id: drawing
      anchors.fill: parent
      visible: root.modelData.tool !== "pixelate"
        && root.modelData.tool !== "blur"
        && root.modelData.tool !== "invert"
        && root.modelData.tool !== "censor"
        && (root.modelData.tool !== "eraser"
          || root.modelData.eraserMode !== "pixels")

      onPaint: {
      const points = root.modelData.points || []
      if (points.length === 0)
        return

      const context = getContext("2d")
      context.clearRect(0, 0, width, height)
      context.save()
      context.translate(-root.bounds.left, -root.bounds.top)

      const annotation = root.modelData
      const renderColor = annotation.colorCss || annotation.color
      context.strokeStyle = renderColor
      context.lineWidth = annotation.width || 3
      context.globalAlpha = annotation.tool === "marker" ? 0.4 : 1
      context.lineCap = "round"
      context.lineJoin = "round"
      context.beginPath()
      context.moveTo(points[0].x, points[0].y)

      if (annotation.tool === "eraser") {
        context.globalAlpha = 0.55
        context.lineWidth = Math.max(1, Number(annotation.width) || 3)
        for (let i = 1; i < points.length; i++)
          context.lineTo(points[i].x, points[i].y)
        context.stroke()
      } else if (annotation.tool === "shape" && points.length > 1) {
        const start = points[0]
        const end = points[points.length - 1]
        const left = Math.min(start.x, end.x)
        const right = Math.max(start.x, end.x)
        const top = Math.min(start.y, end.y)
        const bottom = Math.max(start.y, end.y)
        context.beginPath()
        if (annotation.shapeKind === "ellipse") {
          context.ellipse(
            (left + right) / 2, (top + bottom) / 2,
            (right - left) / 2, (bottom - top) / 2,
            0, 0, Math.PI * 2
          )
        } else if (annotation.shapeKind === "polygon") {
          const sides = Math.max(3, Math.min(20,
            Math.round(Number(annotation.polygonSides) || 5)))
          const centerX = (left + right) / 2
          const centerY = (top + bottom) / 2
          const radiusX = (right - left) / 2
          const radiusY = (bottom - top) / 2
          for (let side = 0; side < sides; side++) {
            const angle = -Math.PI / 2 + side * Math.PI * 2 / sides
            const x = centerX + Math.cos(angle) * radiusX
            const y = centerY + Math.sin(angle) * radiusY
            if (side === 0)
              context.moveTo(x, y)
            else
              context.lineTo(x, y)
          }
          context.closePath()
        } else {
          context.rect(left, top, right - left, bottom - top)
        }

        if (annotation.shapeStyle === "solid") {
          context.fillStyle = renderColor
          context.fill()
        } else if (annotation.shapeStyle === "highlight") {
          context.save()
          context.globalAlpha = 0.28
          context.fillStyle = renderColor
          context.fill()
          context.globalAlpha = 0.85
          context.strokeStyle = renderColor
          context.stroke()
          context.restore()
        } else {
          context.stroke()
        }
      } else if (annotation.tool === "circlecount") {
        const center = points[0]
        const endpoint = points[points.length - 1]
        const radius = Math.max(12, (annotation.width || 3) * 3)
        const deltaX = endpoint.x - center.x
        const deltaY = endpoint.y - center.y
        const length = Math.sqrt(deltaX * deltaX + deltaY * deltaY)
        const luma = annotation.color.r * 0.299
          + annotation.color.g * 0.587 + annotation.color.b * 0.114
        const surfaceTextLuma = Theme.surfaceText.r * 0.299
          + Theme.surfaceText.g * 0.587 + Theme.surfaceText.b * 0.114
        const primaryTextLuma = Theme.primaryText.r * 0.299
          + Theme.primaryText.g * 0.587 + Theme.primaryText.b * 0.114
        const contrast = Math.abs(luma - surfaceTextLuma)
          > Math.abs(luma - primaryTextLuma)
          ? Theme.surfaceText : Theme.primaryText
        if (length > radius) {
          context.strokeStyle = renderColor
          context.lineWidth = annotation.width || 3
          context.beginPath()
          context.moveTo(
            center.x + deltaX / length * radius,
            center.y + deltaY / length * radius
          )
          context.lineTo(endpoint.x, endpoint.y)
          context.stroke()
        }
        context.beginPath()
        context.fillStyle = renderColor
        context.strokeStyle = contrast
        context.lineWidth = 1
        context.arc(center.x, center.y, radius, 0, Math.PI * 2)
        context.fill()
        context.stroke()
        context.fillStyle = contrast
        context.font = "bold " + Math.round(radius * 1.15)
          + "px \"" + Theme.fontFamily + "\""
        context.textAlign = "center"
        context.textBaseline = "middle"
        context.fillText(String(annotation.count), center.x, center.y)
      } else if (annotation.tool === "rectangle") {
        const end = points[points.length - 1]
        context.strokeRect(
          points[0].x, points[0].y,
          end.x - points[0].x, end.y - points[0].y
        )
      } else if (annotation.tool === "rectangleFill") {
        const end = points[points.length - 1]
        context.fillStyle = renderColor
        context.fillRect(
          points[0].x, points[0].y,
          end.x - points[0].x, end.y - points[0].y
        )
      } else if (annotation.tool === "rectangleHighlight") {
        const end = points[points.length - 1]
        context.save()
        context.globalAlpha = 0.28
        context.fillStyle = renderColor
        context.fillRect(
          points[0].x, points[0].y,
          end.x - points[0].x, end.y - points[0].y
        )
        context.globalAlpha = 0.85
        context.strokeStyle = renderColor
        context.strokeRect(
          points[0].x, points[0].y,
          end.x - points[0].x, end.y - points[0].y
        )
        context.restore()
      } else if (annotation.tool === "ellipse" && points.length > 1) {
        const end = points[points.length - 1]
        context.ellipse(
          (points[0].x + end.x) / 2,
          (points[0].y + end.y) / 2,
          Math.abs(end.x - points[0].x) / 2,
          Math.abs(end.y - points[0].y) / 2,
          0, 0, Math.PI * 2
        )
        context.stroke()
      } else if (annotation.tool === "line"
          || annotation.tool === "arrow") {
        const end = points[points.length - 1]
        context.lineTo(end.x, end.y)
        context.stroke()
      } else if (annotation.tool === "text") {
        context.globalAlpha = 1
        context.fillStyle = renderColor
        context.font = Theme.fontSizeMedium + "px \"" + Theme.fontFamily + "\""
        context.textBaseline = "top"
        context.fillText(annotation.text || "", points[0].x, points[0].y)
      } else {
        for (let i = 1; i < points.length; i++)
          context.lineTo(points[i].x, points[i].y)
        context.stroke()
      }

      context.globalAlpha = 1
      if (annotation.tool === "arrow" && points.length > 1) {
        const end = points[points.length - 1]
        const start = points[0]
        const angle = Math.atan2(end.y - start.y, end.x - start.x)
        const headLength = 14
        context.beginPath()
        context.moveTo(end.x, end.y)
        context.lineTo(
          end.x - headLength * Math.cos(angle - Math.PI / 6),
          end.y - headLength * Math.sin(angle - Math.PI / 6)
        )
        context.moveTo(end.x, end.y)
        context.lineTo(
          end.x - headLength * Math.cos(angle + Math.PI / 6),
          end.y - headLength * Math.sin(angle + Math.PI / 6)
        )
        context.stroke()
      }
      context.restore()
    }

      Connections {
        target: root
        function onModelDataChanged() {
          drawing.requestPaint()
          erasureMask.requestPaint()
        }
      }
    }

    ShaderEffectSource {
      id: effectSource
      x: root.regionLeft - (root.bounds ? root.bounds.left : 0)
      y: root.regionTop - (root.bounds ? root.bounds.top : 0)
      width: root.regionWidth
      height: root.regionHeight
      sourceItem: root.sourceItem
      sourceRect: Qt.rect(
        root.regionLeft, root.regionTop, root.regionWidth, root.regionHeight
      )
      textureSize: root.modelData.tool === "pixelate"
        ? Qt.size(
          Math.max(1, Math.ceil(root.regionWidth
            / Math.max(4, (Number(root.modelData.width) || 3) * 4))),
          Math.max(1, Math.ceil(root.regionHeight
            / Math.max(4, (Number(root.modelData.width) || 3) * 4)))
        )
        : Qt.size(Math.max(1, Math.ceil(root.regionWidth)),
          Math.max(1, Math.ceil(root.regionHeight)))
      smooth: root.modelData.tool !== "pixelate"
      live: false
      visible: (root.modelData.tool === "pixelate"
        || root.modelData.tool === "blur")
        && root.regionWidth >= 2 && root.regionHeight >= 2
      layer.enabled: root.modelData.tool === "blur"
      layer.effect: MultiEffect {
        blurEnabled: true
        blur: Math.max(0.1, Math.min(
          1, Number(root.modelData.blur) || 0.55
        ))
      }

      function refresh() {
        if (visible)
          scheduleUpdate()
      }

      onSourceRectChanged: refresh()
      onTextureSizeChanged: refresh()
      onVisibleChanged: refresh()
    }

    ShaderEffectSource {
      id: advancedSource
      x: root.regionLeft - (root.bounds ? root.bounds.left : 0)
      y: root.regionTop - (root.bounds ? root.bounds.top : 0)
      width: root.regionWidth
      height: root.regionHeight
      sourceItem: root.sourceItem
      sourceRect: root.advancedSourceRect
      textureSize: root.advancedSourceTextureSize
      smooth: false
      live: ScreenshotService.liveAnnotationActive
        && !ScreenshotService.freezeFrame
      visible: false

      function refresh() {
        if (root.modelData.tool === "invert"
            || (root.modelData.tool === "pixelate"
              && root.modelData.pixelateMode === "secure"))
          scheduleUpdate()
      }

      Component.onCompleted: refresh()
      onSourceRectChanged: refresh()
      onTextureSizeChanged: refresh()
      Connections {
        target: root
        function onModelDataChanged() {
          advancedSource.refresh()
        }
      }
    }

    ShaderEffect {
      x: root.regionLeft - (root.bounds ? root.bounds.left : 0)
      y: root.regionTop - (root.bounds ? root.bounds.top : 0)
      width: root.regionWidth
      height: root.regionHeight
      visible: (root.modelData.tool === "invert"
        || (root.modelData.tool === "pixelate"
          && root.modelData.pixelateMode === "secure"))
        && root.regionWidth >= 2 && root.regionHeight >= 2
      property var source: advancedSource
      property real pixelCellSize: Math.max(
        4, (Number(root.modelData.width) || 3) * 4
      ) * Math.max(root.sourceScaleX, root.sourceScaleY)
      property vector2d sourceSizePixels: Qt.vector2d(
        root.advancedSourceTextureSize.width,
        root.advancedSourceTextureSize.height
      )
      property vector4d safeArea: root.advancedSafeArea
      property int effectMode: root.modelData.tool === "invert" ? 0 : 1
      fragmentShader: Qt.resolvedUrl("ScreenshotAnnotation.frag.qsb")
    }

    Rectangle {
      visible: root.modelData.tool === "censor"
      x: root.regionLeft - (root.bounds ? root.bounds.left : 0)
      y: root.regionTop - (root.bounds ? root.bounds.top : 0)
      width: root.regionWidth
      height: root.regionHeight
      color: root.modelData.colorCss || root.modelData.color || "black"
      opacity: 1
    }
  }

  Canvas {
    id: erasureMask
    anchors.fill: parent
    visible: false

    onPaint: {
      const context = getContext("2d")
      context.clearRect(0, 0, width, height)
      context.fillStyle = "white"
      context.fillRect(0, 0, width, height)
      context.save()
      context.translate(-root.bounds.left, -root.bounds.top)
      context.globalCompositeOperation = "destination-out"
      context.lineCap = "round"
      context.lineJoin = "round"
      for (const erase of root.modelData.erasures || []) {
        const points = erase.points || []
        if (points.length === 0)
          continue
        context.lineWidth = Math.max(1, Number(erase.width) || 3)
        context.beginPath()
        context.moveTo(points[0].x, points[0].y)
        if (points.length === 1) {
          context.lineTo(points[0].x, points[0].y)
        } else {
          for (let i = 1; i < points.length; i++)
            context.lineTo(points[i].x, points[i].y)
        }
        context.stroke()
      }
      context.restore()
    }
  }

  Rectangle {
    visible: ScreenshotService.phase === "annotate"
      && ScreenshotService.annotationTool === "select"
      && ScreenshotService.selectedAnnotationIndexes.indexOf(root.index) >= 0
      && !!root.shapeBounds
    x: root.shapeBounds ? root.shapeBounds.left - root.bounds.left
      - Theme.spaceXS : 0
    y: root.shapeBounds ? root.shapeBounds.top - root.bounds.top
      - Theme.spaceXS : 0
    width: root.shapeBounds
      ? Math.max(1, root.shapeBounds.right - root.shapeBounds.left
        + Theme.spaceXS * 2) : 1
    height: root.shapeBounds
      ? Math.max(1, root.shapeBounds.bottom - root.shapeBounds.top
        + Theme.spaceXS * 2) : 1
    color: "transparent"
    border.width: 1
    border.color: Theme.primary
    z: 2
  }
}
