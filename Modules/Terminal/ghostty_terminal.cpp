#include "ghostty_terminal.hpp"

#include <QColor>
#include <QFontMetricsF>
#include <QFile>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPainter>
#include <QWheelEvent>
#include <QQuickWindow>
#include <QtQml>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <vector>

extern "C" {
#include <ghostty/vt/allocator.h>
}
#include <ghostty/vt/sys.h>

namespace {

constexpr qsizetype MaxRuntimeFrameBytes = 1'048'576;
constexpr qsizetype MaxRuntimeInputBytes = 65'536;
constexpr uint32_t KittyUnicodePlaceholderCodepoint = 0x10EEEE;

int boundedPixelExtent(qreal extent, qreal devicePixelRatio) {
  return std::clamp(
      qRound(extent * devicePixelRatio), 1,
      static_cast<int>(std::numeric_limits<uint16_t>::max()));
}

bool decodePng(
    void *, const GhosttyAllocator *allocator, const uint8_t *data,
    size_t dataLength, GhosttySysImage *out) {
  static constexpr uint8_t pngSignature[] = {
      0x89, 'P', 'N', 'G', 0x0d, 0x0a, 0x1a, 0x0a};
  if (allocator == nullptr || data == nullptr || out == nullptr
      || dataLength < 24
      || std::memcmp(data, pngSignature, sizeof(pngSignature)) != 0
      || data[8] != 0 || data[9] != 0 || data[10] != 0 || data[11] != 13
      || std::memcmp(data + 12, "IHDR", 4) != 0) {
    return false;
  }
  const auto readBigEndian = [](const uint8_t *value) {
    return (static_cast<uint32_t>(value[0]) << 24)
        | (static_cast<uint32_t>(value[1]) << 16)
        | (static_cast<uint32_t>(value[2]) << 8)
        | static_cast<uint32_t>(value[3]);
  };
  const uint32_t width = readBigEndian(data + 16);
  const uint32_t height = readBigEndian(data + 20);
  const uint64_t pixelCount = static_cast<uint64_t>(width) * height;
  constexpr uint64_t maxPixels = 2'500'000;
  if (width == 0 || height == 0
      || width > static_cast<uint32_t>(std::numeric_limits<int>::max())
      || height > static_cast<uint32_t>(std::numeric_limits<int>::max())
      || pixelCount > maxPixels
      || pixelCount > std::numeric_limits<size_t>::max() / 4
      || dataLength > static_cast<size_t>(std::numeric_limits<int>::max())) {
    return false;
  }

  const QImage decoded = QImage::fromData(
      data, static_cast<int>(dataLength), "PNG");
  if (decoded.isNull() || decoded.width() != static_cast<int>(width)
      || decoded.height() != static_cast<int>(height)) {
    return false;
  }
  const QImage rgba = decoded.convertToFormat(QImage::Format_RGBA8888);
  if (rgba.isNull())
    return false;

  const size_t rowLength = static_cast<size_t>(width) * 4;
  const size_t outputLength = rowLength * height;
  uint8_t *pixels = ghostty_alloc(allocator, outputLength);
  if (pixels == nullptr)
    return false;
  for (uint32_t row = 0; row < height; ++row)
    std::memcpy(pixels + rowLength * row, rgba.constScanLine(row), rowLength);
  out->width = width;
  out->height = height;
  out->data = pixels;
  out->data_len = outputLength;
  return true;
}

GhosttyResult configureGhosttySystem() {
  static const GhosttyResult result = [] {
    const GhosttySysDecodePngFn decoder = &decodePng;
    return ghostty_sys_set(
        GHOSTTY_SYS_OPT_DECODE_PNG,
        reinterpret_cast<const void *>(decoder));
  }();
  return result;
}

bool navigationBindingMatches(
    QKeyEvent *event, const QVariant &bindingValue) {
  if (bindingValue.typeId() != QMetaType::QString)
    return false;
  QStringList parts = bindingValue.toString().toUpper()
      .replace(" ", "")
      .split('+', Qt::SkipEmptyParts);
  if (parts.isEmpty())
    return false;
  bool requireCtrl = parts.contains("CTRL");
  bool requireAlt = parts.contains("ALT");
  bool requireShift = parts.contains("SHIFT");
  bool requireSuper = parts.contains("SUPER")
      || parts.contains("META");
  if (event->modifiers().testFlag(Qt::ControlModifier) != requireCtrl
      || event->modifiers().testFlag(Qt::AltModifier) != requireAlt
      || event->modifiers().testFlag(Qt::ShiftModifier) != requireShift
      || event->modifiers().testFlag(Qt::MetaModifier) != requireSuper)
    return false;
  const QString key = parts.last();
  if (key.size() != 1)
    return false;
  return event->key() == Qt::Key(key.at(0).unicode());
}

QColor toColor(const GhosttyColorRgb &color) {
  return QColor(color.r, color.g, color.b);
}

GhosttyKey keyForQtKey(int key) {
  if (key >= Qt::Key_A && key <= Qt::Key_Z)
    return static_cast<GhosttyKey>(GHOSTTY_KEY_A + key - Qt::Key_A);
  if (key >= Qt::Key_0 && key <= Qt::Key_9)
    return static_cast<GhosttyKey>(GHOSTTY_KEY_DIGIT_0 + key - Qt::Key_0);
  if (key >= Qt::Key_F1 && key <= Qt::Key_F12)
    return static_cast<GhosttyKey>(GHOSTTY_KEY_F1 + key - Qt::Key_F1);

  switch (key) {
  case Qt::Key_Backspace: return GHOSTTY_KEY_BACKSPACE;
  case Qt::Key_Tab:
  case Qt::Key_Backtab: return GHOSTTY_KEY_TAB;
  case Qt::Key_Return:
  case Qt::Key_Enter: return GHOSTTY_KEY_ENTER;
  case Qt::Key_Escape: return GHOSTTY_KEY_ESCAPE;
  case Qt::Key_Space: return GHOSTTY_KEY_SPACE;
  case Qt::Key_Delete: return GHOSTTY_KEY_DELETE;
  case Qt::Key_End: return GHOSTTY_KEY_END;
  case Qt::Key_Home: return GHOSTTY_KEY_HOME;
  case Qt::Key_Insert: return GHOSTTY_KEY_INSERT;
  case Qt::Key_PageDown: return GHOSTTY_KEY_PAGE_DOWN;
  case Qt::Key_PageUp: return GHOSTTY_KEY_PAGE_UP;
  case Qt::Key_Down: return GHOSTTY_KEY_ARROW_DOWN;
  case Qt::Key_Left: return GHOSTTY_KEY_ARROW_LEFT;
  case Qt::Key_Right: return GHOSTTY_KEY_ARROW_RIGHT;
  case Qt::Key_Up: return GHOSTTY_KEY_ARROW_UP;
  default: return GHOSTTY_KEY_UNIDENTIFIED;
  }
}

GhosttyMods modsForQtModifiers(Qt::KeyboardModifiers modifiers) {
  GhosttyMods mods = 0;
  if (modifiers.testFlag(Qt::ShiftModifier))
    mods |= GHOSTTY_MODS_SHIFT;
  if (modifiers.testFlag(Qt::ControlModifier))
    mods |= GHOSTTY_MODS_CTRL;
  if (modifiers.testFlag(Qt::AltModifier))
    mods |= GHOSTTY_MODS_ALT;
  if (modifiers.testFlag(Qt::MetaModifier))
    mods |= GHOSTTY_MODS_SUPER;
  return mods;
}

QString fromCodepoints(const uint32_t *codepoints, size_t length) {
  QString text;
  for (size_t i = 0; i < length; ++i) {
    uint32_t codepoint = codepoints[i];
    if (codepoint > 0x10ffff)
      continue;
    if (codepoint <= 0xffff) {
      text.append(QChar(static_cast<ushort>(codepoint)));
      continue;
    }

    codepoint -= 0x10000;
    text.append(QChar(static_cast<ushort>(0xd800 + (codepoint >> 10))));
    text.append(QChar(static_cast<ushort>(0xdc00 + (codepoint & 0x3ff))));
  }
  return text;
}

} // namespace

GhosttyTerminalItem::GhosttyTerminalItem(QQuickItem *parent)
    : QQuickPaintedItem(parent) {
  setFlag(ItemIsFocusScope);
  setAcceptedMouseButtons(Qt::AllButtons);
  setOpaquePainting(false);
  animationClock_.start();
  animationTimer_.setSingleShot(true);
  connect(&animationTimer_, &QTimer::timeout,
      this, &GhosttyTerminalItem::tickAnimations);
  connect(this, &QQuickItem::windowChanged, this,
      [this](QQuickWindow *window) {
        if (screenChangedConnection_)
          disconnect(screenChangedConnection_);
        if (!window)
          return;
        screenChangedConnection_ = connect(
            window, &QWindow::screenChanged, this,
            [this] { syncTerminalSize(); });
        syncTerminalSize();
      });
  connect(&runtimeSocket_, &QLocalSocket::connected, this, [this] {
    if (createOnConnect_) {
      QJsonArray command;
      for (const QString &part : sessionCommand_)
        command.append(part);
      QJsonObject request;
      createRequestId_ = ++nextRuntimeRequestId_;
      request.insert(QStringLiteral("id"), createRequestId_);
      request.insert(QStringLiteral("op"), QStringLiteral("create"));
      request.insert(QStringLiteral("name"), sessionName_);
      request.insert(QStringLiteral("cwd"), sessionCwd_);
      request.insert(QStringLiteral("command"), command);
      request.insert(QStringLiteral("rows"), rows_);
      request.insert(QStringLiteral("columns"), columns_);
      sessionPixelWidth_ = boundedPixelExtent(width(), devicePixelRatio());
      sessionPixelHeight_ = boundedPixelExtent(height(), devicePixelRatio());
      request.insert(QStringLiteral("pixel_width"), sessionPixelWidth_);
      request.insert(QStringLiteral("pixel_height"), sessionPixelHeight_);
      if (!writeRuntimeFrame(request))
        setSessionError(QStringLiteral("Could not request terminal session creation"));
      return;
    }
    sendAttachRequest();
  });
  connect(&runtimeSocket_, &QLocalSocket::readyRead,
      this, &GhosttyTerminalItem::handleRuntimeFrames);
  connect(&runtimeSocket_, &QLocalSocket::disconnected, this, [this] {
    setSessionAttached(false);
    if (intentionalDisconnect_) {
      intentionalDisconnect_ = false;
      return;
    }
    if (sessionError_.isEmpty())
      setSessionError(QStringLiteral("Terminal session runtime disconnected"));
  });
  connect(&runtimeSocket_, &QLocalSocket::errorOccurred, this,
      [this](QLocalSocket::LocalSocketError) {
        if (!intentionalDisconnect_)
          setSessionError(runtimeSocket_.errorString());
      });
  connect(this, &GhosttyTerminalItem::inputBytes,
      this, &GhosttyTerminalItem::sendSessionInput);
  updateFontMetrics();

  GhosttyResult result = configureGhosttySystem();
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not install Ghostty PNG decoder (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  result =
      ghostty_terminal_new(nullptr, &terminal_, columns_, rows_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty terminal (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  result = ghostty_build_info(
      GHOSTTY_BUILD_INFO_KITTY_GRAPHICS, &kittyGraphicsSupported_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not query Ghostty Kitty graphics support (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  if (kittyGraphicsSupported_) {
    const bool enableFileImages = true;
    result = ghostty_terminal_set(
        terminal_, GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_MEDIUM_FILE,
        &enableFileImages);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not enable Kitty file image loading (%1)")
                   .arg(static_cast<int>(result)));
      return;
    }

    constexpr uint64_t kittyImageStorageLimit = 320'000'000;
    result = ghostty_terminal_set(
        terminal_, GHOSTTY_TERMINAL_OPT_KITTY_IMAGE_STORAGE_LIMIT,
        &kittyImageStorageLimit);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not set Kitty image storage limit (%1)")
                   .arg(static_cast<int>(result)));
      return;
    }
  }

  result = ghostty_render_state_new(nullptr, &renderState_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty render state (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  result = ghostty_render_state_row_iterator_new(nullptr, &rowIterator_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty row iterator (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  result = ghostty_render_state_row_cells_new(nullptr, &rowCells_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty row cells (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  if (kittyGraphicsSupported_) {
    result = ghostty_render_state_image_iterator_new(nullptr, &imageIterator_);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not create Ghostty image iterator (%1)")
                   .arg(static_cast<int>(result)));
      return;
    }
  }

  result = ghostty_key_encoder_new(nullptr, &keyEncoder_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty key encoder (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  result = ghostty_mouse_encoder_new(nullptr, &mouseEncoder_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty mouse encoder (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  result = ghostty_terminal_set(
      terminal_, GHOSTTY_TERMINAL_OPT_USERDATA, this);
  if (result == GHOSTTY_SUCCESS) {
    result = ghostty_terminal_set(terminal_,
        GHOSTTY_TERMINAL_OPT_WRITE_PTY,
        reinterpret_cast<const void *>(&GhosttyTerminalItem::writePty));
  }
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not configure Ghostty PTY callback (%1)")
                 .arg(static_cast<int>(result)));
    return;
  }

  updateRenderState();
  updateSnapshot();
}

GhosttyTerminalItem::~GhosttyTerminalItem() {
  animationTimer_.stop();
  ghostty_mouse_encoder_free(mouseEncoder_);
  ghostty_key_encoder_free(keyEncoder_);
  ghostty_render_state_image_iterator_free(imageIterator_);
  ghostty_render_state_row_cells_free(rowCells_);
  ghostty_render_state_row_iterator_free(rowIterator_);
  ghostty_render_state_free(renderState_);
  ghostty_terminal_free(terminal_);
}

bool GhosttyTerminalItem::ready() const {
  return terminal_ != nullptr && renderState_ != nullptr
      && rowIterator_ != nullptr && rowCells_ != nullptr
      && keyEncoder_ != nullptr && mouseEncoder_ != nullptr;
}

QString GhosttyTerminalItem::error() const {
  return error_;
}

QString GhosttyTerminalItem::screenText() const {
  return screenText_;
}

int GhosttyTerminalItem::columns() const {
  return columns_;
}

int GhosttyTerminalItem::rows() const {
  return rows_;
}

int GhosttyTerminalItem::cursorColumn() const {
  return cursorColumn_;
}

int GhosttyTerminalItem::cursorRow() const {
  return cursorRow_;
}

bool GhosttyTerminalItem::cursorVisible() const {
  return cursorVisible_;
}

bool GhosttyTerminalItem::kittyGraphicsSupported() const {
  return kittyGraphicsSupported_;
}

QString GhosttyTerminalItem::sessionId() const {
  return sessionId_;
}

bool GhosttyTerminalItem::sessionAttached() const {
  return sessionAttached_;
}

QString GhosttyTerminalItem::sessionError() const {
  return sessionError_;
}

QString GhosttyTerminalItem::fontFamily() const {
  return fontFamily_;
}

int GhosttyTerminalItem::fontPixelSize() const {
  return fontPixelSize_;
}

QColor GhosttyTerminalItem::backgroundColor() const {
  return backgroundColor_;
}

QColor GhosttyTerminalItem::foregroundColor() const {
  return foregroundColor_;
}

QVariantList GhosttyTerminalItem::colorPalette() const {
  return colorPalette_;
}

qreal GhosttyTerminalItem::backgroundOpacity() const {
  return backgroundOpacity_;
}

QVariantMap GhosttyTerminalItem::navigationBindings() const {
  return navigationBindings_;
}

void GhosttyTerminalItem::setNavigationBindings(
    const QVariantMap &bindings) {
  if (navigationBindings_ == bindings)
    return;
  navigationBindings_ = bindings;
  emit navigationBindingsChanged();
}

bool GhosttyTerminalItem::writeBytes(const QByteArray &bytes) {
  if (!ready()) {
    setError(QStringLiteral("Ghostty terminal is not initialized"));
    return false;
  }

  ghostty_terminal_vt_write(
      terminal_, reinterpret_cast<const uint8_t *>(bytes.constData()),
      static_cast<size_t>(bytes.size()));
  if (!updateRenderState() || !updateSnapshot())
    return false;
  setError(QString());
  if (!scheduleAnimationTick())
    return false;
  update();
  return true;
}

bool GhosttyTerminalItem::resize(int columns, int rows) {
  if (!ready()) {
    setError(QStringLiteral("Ghostty terminal is not initialized"));
    return false;
  }
  if (columns <= 0 || columns > std::numeric_limits<uint16_t>::max()
      || rows <= 0 || rows > std::numeric_limits<uint16_t>::max()) {
    setError(QStringLiteral("Terminal dimensions are outside the supported range"));
    return false;
  }
  if (!resizeTerminal(columns, rows))
    return false;

  setError(QString());
  return true;
}

bool GhosttyTerminalItem::attachSession(
    const QString &socketPath, const QString &sessionId, const QString &mode) {
  if (socketPath.isEmpty() || sessionId.isEmpty()
      || (mode != QStringLiteral("control")
          && mode != QStringLiteral("read_only"))) {
    setSessionError(QStringLiteral("Invalid terminal session attachment"));
    return false;
  }

  detachSession();
  runtimeBuffer_.clear();
  createOnConnect_ = false;
  createRequestId_ = 0;
  sessionMode_ = mode;
  if (sessionId_ != sessionId) {
    sessionId_ = sessionId;
    emit sessionChanged();
  }
  setSessionError(QString());
  runtimeSocket_.connectToServer(socketPath);
  return true;
}

bool GhosttyTerminalItem::createSession(
    const QString &socketPath, const QString &name, const QString &cwd,
    const QStringList &command) {
  if (socketPath.isEmpty() || cwd.isEmpty() || command.isEmpty()
      || command.size() > 128 || name.size() > 128
      || std::any_of(command.cbegin(), command.cend(),
          [](const QString &part) {
            return part.isEmpty() || part.size() > 4096;
          })) {
    setSessionError(QStringLiteral("Invalid terminal session creation request"));
    return false;
  }

  detachSession();
  runtimeBuffer_.clear();
  sessionMode_ = QStringLiteral("control");
  sessionName_ = name;
  sessionCwd_ = cwd;
  sessionCommand_ = command;
  createOnConnect_ = true;
  createRequestId_ = 0;
  if (!sessionId_.isEmpty()) {
    sessionId_.clear();
    emit sessionChanged();
  }
  setSessionError(QString());
  runtimeSocket_.connectToServer(socketPath);
  return true;
}

void GhosttyTerminalItem::detachSession() {
  createOnConnect_ = false;
  sessionCommand_.clear();
  if (runtimeSocket_.state() != QLocalSocket::UnconnectedState) {
    intentionalDisconnect_ = true;
    runtimeSocket_.abort();
  }
  setSessionAttached(false);
}

bool GhosttyTerminalItem::sendAttachRequest() {
  QJsonObject request;
  attachRequestId_ = ++nextRuntimeRequestId_;
  request.insert(QStringLiteral("id"), attachRequestId_);
  request.insert(QStringLiteral("op"), QStringLiteral("attach"));
  request.insert(QStringLiteral("session_id"), sessionId_);
  request.insert(QStringLiteral("mode"), sessionMode_);
  if (!writeRuntimeFrame(request)) {
    setSessionError(QStringLiteral("Could not request terminal session attachment"));
    return false;
  }
  return true;
}

void GhosttyTerminalItem::setFontFamily(const QString &fontFamily) {
  if (fontFamily_ == fontFamily)
    return;
  fontFamily_ = fontFamily;
  updateFontMetrics();
  syncTerminalSize();
  emit fontChanged();
  update();
}

void GhosttyTerminalItem::setFontPixelSize(int pixelSize) {
  if (pixelSize <= 0 || pixelSize > 256 || fontPixelSize_ == pixelSize)
    return;
  fontPixelSize_ = pixelSize;
  updateFontMetrics();
  syncTerminalSize();
  emit fontChanged();
  update();
}

void GhosttyTerminalItem::setCursorVisible(bool visible) {
  if (cursorVisible_ == visible)
    return;
  cursorVisible_ = visible;
  emit cursorVisibleChanged();
  update();
}

void GhosttyTerminalItem::setBackgroundColor(const QColor &color) {
  if (backgroundColor_ == color)
    return;
  backgroundColor_ = color;
  applyTerminalTheme();
  emit paletteChanged();
  update();
}

void GhosttyTerminalItem::setForegroundColor(const QColor &color) {
  if (foregroundColor_ == color)
    return;
  foregroundColor_ = color;
  applyTerminalTheme();
  emit paletteChanged();
  update();
}

void GhosttyTerminalItem::setColorPalette(const QVariantList &palette) {
  if (colorPalette_ == palette)
    return;
  colorPalette_ = palette;
  applyTerminalTheme();
  emit paletteChanged();
  update();
}

void GhosttyTerminalItem::setBackgroundOpacity(qreal opacity) {
  opacity = std::clamp(opacity, qreal(0), qreal(1));
  if (backgroundOpacity_ == opacity)
    return;
  backgroundOpacity_ = opacity;
  emit paletteChanged();
  update();
}

void GhosttyTerminalItem::applyTerminalTheme() {
  if (!ready())
    return;
  QByteArray sequences;
  const auto appendOsc = [&sequences](const QByteArray &command,
                                      const QString &color) {
    if (color.isEmpty())
      return;
    sequences.append("\x1b]");
    sequences.append(command);
    sequences.append(';');
    sequences.append(color.toLatin1());
    sequences.append("\x1b\\");
  };
  if (foregroundColor_.isValid())
    appendOsc("10", foregroundColor_.name(QColor::HexRgb));
  if (backgroundColor_.isValid())
    appendOsc("11", backgroundColor_.name(QColor::HexRgb));
  for (int index = 0;
       index < colorPalette_.size() && index < 16;
       ++index) {
    const QString color = colorPalette_.at(index).toString();
    if (color.isEmpty())
      continue;
    appendOsc(QByteArray("4;") + QByteArray::number(index), color);
  }
  writeBytes(sequences);
}

void GhosttyTerminalItem::paint(QPainter *painter) {
  if (!ready())
    return;

  QColor terminalBackground = toColor(colors_.background);
  terminalBackground.setAlpha(
      std::clamp(static_cast<int>(std::lround(backgroundOpacity_ * 255)),
          0, 255));
  painter->fillRect(boundingRect(), terminalBackground);
  painter->setRenderHint(QPainter::TextAntialiasing);
  painter->setRenderHint(QPainter::SmoothPixmapTransform);
  const QRectF viewportRect(0, 0, columns_ * cellWidth_, rows_ * cellHeight_);
  painter->save();
  painter->setClipRect(boundingRect().intersected(viewportRect),
      Qt::IntersectClip);

  if (!paintImages(painter, GHOSTTY_IMAGE_LAYER_BELOW_BACKGROUND)
      || !paintCells(painter, true, false)
      || !paintImages(painter, GHOSTTY_IMAGE_LAYER_BELOW_TEXT)
      || !paintCells(painter, false, true)
      || !paintImages(painter, GHOSTTY_IMAGE_LAYER_ABOVE_TEXT)) {
    painter->restore();
    return;
  }

  if (cursorVisible_ && cursor_.viewport_has_value && cursor_.visible) {
    const QRectF cursorRect(cursor_.viewport_x * cellWidth_,
        cursor_.viewport_y * cellHeight_, cellWidth_, cellHeight_);
    QColor cursorColor = colors_.cursor_has_value
        ? toColor(colors_.cursor) : toColor(colors_.foreground);
    painter->setPen(cursorColor);
    switch (cursor_.visual_style) {
    case GHOSTTY_CURSOR_STYLE_BAR:
      painter->fillRect(QRectF(cursorRect.left(), cursorRect.top(), 2,
                          cursorRect.height()),
          cursorColor);
      break;
    case GHOSTTY_CURSOR_STYLE_UNDERLINE:
      painter->fillRect(QRectF(cursorRect.left(),
                          cursorRect.bottom() - 2, cursorRect.width(), 2),
          cursorColor);
      break;
    case GHOSTTY_CURSOR_STYLE_BLOCK_HOLLOW:
      painter->drawRect(cursorRect.adjusted(0.5, 0.5, -0.5, -0.5));
      break;
    case GHOSTTY_CURSOR_STYLE_BLOCK:
    default:
      cursorColor.setAlpha(160);
      painter->fillRect(cursorRect, cursorColor);
      break;
    }
  }

  painter->restore();
  ghostty_render_state_clean(renderState_);
  setError(QString());
}

bool GhosttyTerminalItem::paintCells(
    QPainter *painter, bool backgrounds, bool text) {
  GhosttyResult result = ghostty_render_state_get(
      renderState_, GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR, &rowIterator_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not read Ghostty render rows (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  while (ghostty_render_state_row_iterator_next(rowIterator_)) {
    int32_t viewportY = 0;
    result = ghostty_render_state_row_get(
        rowIterator_, GHOSTTY_RENDER_STATE_ROW_DATA_VIEWPORT_Y, &viewportY);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not read Ghostty row position (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }

    result = ghostty_render_state_row_get(
        rowIterator_, GHOSTTY_RENDER_STATE_ROW_DATA_CELLS, &rowCells_);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not read Ghostty row cells (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }

    int column = 0;
    while (ghostty_render_state_row_cells_next(rowCells_)) {
      GhosttyStyle style;
      result = ghostty_render_state_row_cells_get(
          rowCells_, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE, &style);
      if (result != GHOSTTY_SUCCESS) {
        setError(QStringLiteral("Could not read Ghostty cell style (%1)")
                     .arg(static_cast<int>(result)));
        return false;
      }

      bool selected = false;
      result = ghostty_render_state_row_cells_get(
          rowCells_, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_SELECTED, &selected);
      if (result != GHOSTTY_SUCCESS) {
        setError(QStringLiteral("Could not read Ghostty cell selection (%1)")
                     .arg(static_cast<int>(result)));
        return false;
      }

      GhosttyColorRgb foreground = colors_.foreground;
      result = ghostty_render_state_row_cells_get(
          rowCells_, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR,
          &foreground);
      if (result != GHOSTTY_SUCCESS && result != GHOSTTY_NO_VALUE) {
        setError(QStringLiteral("Could not read Ghostty cell foreground (%1)")
                     .arg(static_cast<int>(result)));
        return false;
      }

      GhosttyColorRgb background = colors_.background;
      result = ghostty_render_state_row_cells_get(
          rowCells_, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR,
          &background);
      if (result != GHOSTTY_SUCCESS && result != GHOSTTY_NO_VALUE) {
        setError(QStringLiteral("Could not read Ghostty cell background (%1)")
                     .arg(static_cast<int>(result)));
        return false;
      }

      QColor foregroundColor = toColor(foreground);
      QColor backgroundColor = toColor(background);
      if (selected || (style.flags & GHOSTTY_STYLE_FLAG_INVERSE))
        std::swap(foregroundColor, backgroundColor);

      const QRectF cellRect(column * cellWidth_, viewportY * cellHeight_,
          cellWidth_, cellHeight_);
      if (backgrounds
          && backgroundColor != toColor(colors_.background)) {
        painter->fillRect(cellRect, backgroundColor);
      }

      if (text && !(style.flags & GHOSTTY_STYLE_FLAG_INVISIBLE)) {
        uint32_t codepoints[16] = {};
        GhosttyCodepointBuffer graphemes = {
            codepoints, 16, 0,
        };
        result = ghostty_render_state_row_cells_get(
            rowCells_, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_BUF,
            &graphemes);
        std::vector<uint32_t> expandedCodepoints;
        if (result == GHOSTTY_OUT_OF_SPACE) {
          expandedCodepoints.resize(graphemes.len);
          graphemes.ptr = expandedCodepoints.data();
          graphemes.cap = expandedCodepoints.size();
          result = ghostty_render_state_row_cells_get(
              rowCells_, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_BUF,
              &graphemes);
        }
        if (result != GHOSTTY_SUCCESS) {
          setError(QStringLiteral("Could not read Ghostty cell graphemes (%1)")
                       .arg(static_cast<int>(result)));
          return false;
        }

        const uint32_t *cellCodepoints = expandedCodepoints.empty()
            ? codepoints : expandedCodepoints.data();
        const QString cellText = fromCodepoints(cellCodepoints, graphemes.len);
        const bool kittyPlaceholder = graphemes.len > 0
            && cellCodepoints[0] == KittyUnicodePlaceholderCodepoint;
        if (!cellText.isEmpty() && !kittyPlaceholder) {
          QFont cellFont = font_;
          cellFont.setBold(style.flags & GHOSTTY_STYLE_FLAG_BOLD);
          cellFont.setItalic(style.flags & GHOSTTY_STYLE_FLAG_ITALIC);
          painter->setFont(cellFont);
          painter->setPen(foregroundColor);
          painter->drawText(QPointF(column * cellWidth_,
                                viewportY * cellHeight_ + fontAscent_),
              cellText);

          if (GHOSTTY_STYLE_UNDERLINE(style) != GHOSTTY_SGR_UNDERLINE_NONE) {
            painter->setPen(foregroundColor);
            const qreal underlineY = (viewportY + 1) * cellHeight_ - 1;
            painter->drawLine(QPointF(column * cellWidth_, underlineY),
                QPointF((column + 1) * cellWidth_, underlineY));
          }
          if (style.flags & GHOSTTY_STYLE_FLAG_STRIKETHROUGH) {
            painter->setPen(foregroundColor);
            const qreal strikeY = viewportY * cellHeight_ + cellHeight_ / 2;
            painter->drawLine(QPointF(column * cellWidth_, strikeY),
                QPointF((column + 1) * cellWidth_, strikeY));
          }
        }
      }
      ++column;
    }
  }
  return true;
}

bool GhosttyTerminalItem::paintImages(
    QPainter *painter, GhosttyImageLayer layer) {
  if (!kittyGraphicsSupported_)
    return true;

  GhosttyResult result = ghostty_render_state_get(
      renderState_, GHOSTTY_RENDER_STATE_DATA_IMAGE_ITERATOR, &imageIterator_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not read Ghostty image placements (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  struct Placement {
    uint32_t imageId;
    GhosttyImageLayer layer;
    int32_t z;
    int32_t column;
    int32_t row;
    uint32_t offsetX;
    uint32_t offsetY;
    uint32_t pixelWidth;
    uint32_t pixelHeight;
    uint32_t sourceX;
    uint32_t sourceY;
    uint32_t sourceWidth;
    uint32_t sourceHeight;
  };
  std::vector<Placement> placements;

  while (ghostty_render_state_image_iterator_next(imageIterator_)) {
    GhosttyImageProtocol protocol = GHOSTTY_IMAGE_PROTOCOL_KITTY;
    result = ghostty_render_state_image_get(
        imageIterator_, GHOSTTY_RENDER_STATE_IMAGE_DATA_PROTOCOL, &protocol);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not read Ghostty image protocol (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }
    if (protocol != GHOSTTY_IMAGE_PROTOCOL_KITTY)
      continue;

    Placement placement = {};
    placement.layer = GHOSTTY_IMAGE_LAYER_ABOVE_TEXT;
    const auto read = [this](GhosttyRenderStateImageData key, void *value) {
      const GhosttyResult readResult =
          ghostty_render_state_image_get(imageIterator_, key, value);
      if (readResult == GHOSTTY_SUCCESS)
        return true;
      setError(QStringLiteral("Could not read Ghostty image placement (%1)")
                   .arg(static_cast<int>(readResult)));
      return false;
    };
    if (!read(GHOSTTY_RENDER_STATE_IMAGE_DATA_IMAGE_ID, &placement.imageId)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_LAYER, &placement.layer)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_Z, &placement.z)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_COL,
            &placement.column)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_VIEWPORT_ROW, &placement.row)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_X,
            &placement.offsetX)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_CELL_OFFSET_Y,
            &placement.offsetY)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_WIDTH,
            &placement.pixelWidth)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_PIXEL_HEIGHT,
            &placement.pixelHeight)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_X,
            &placement.sourceX)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_Y,
            &placement.sourceY)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_WIDTH,
            &placement.sourceWidth)
        || !read(GHOSTTY_RENDER_STATE_IMAGE_DATA_SOURCE_HEIGHT,
            &placement.sourceHeight)) {
      return false;
    }
    if (placement.layer == layer)
      placements.push_back(placement);
  }

  std::stable_sort(placements.begin(), placements.end(),
      [](const Placement &a, const Placement &b) { return a.z < b.z; });
  if (placements.empty())
    return true;

  GhosttyKittyGraphics graphics = nullptr;
  result = ghostty_terminal_get(
      terminal_, GHOSTTY_TERMINAL_DATA_KITTY_GRAPHICS, &graphics);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not access Ghostty Kitty image storage (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  for (const Placement &placement : placements) {
    const GhosttyKittyGraphicsImage image =
        ghostty_kitty_graphics_image(graphics, placement.imageId);
    if (image == nullptr)
      continue;

    uint32_t width = 0;
    uint32_t height = 0;
    GhosttyKittyImageFormat format = GHOSTTY_KITTY_IMAGE_FORMAT_RGBA;
    GhosttyString pixels = {};
    result = ghostty_kitty_graphics_image_get(
        image, GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_WIDTH, &width);
    if (result == GHOSTTY_SUCCESS) {
      result = ghostty_kitty_graphics_image_get(
          image, GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_HEIGHT, &height);
    }
    if (result == GHOSTTY_SUCCESS) {
      result = ghostty_kitty_graphics_image_get(
          image, GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_FORMAT, &format);
    }
    if (result == GHOSTTY_SUCCESS) {
      result = ghostty_kitty_graphics_image_get(
          image, GHOSTTY_KITTY_GRAPHICS_IMAGE_DATA_PIXELS, &pixels);
    }
    if (result == GHOSTTY_NO_VALUE)
      continue;
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not read Ghostty Kitty image pixels (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }

    size_t bytesPerPixel = 0;
    switch (format) {
    case GHOSTTY_KITTY_IMAGE_FORMAT_RGB: bytesPerPixel = 3; break;
    case GHOSTTY_KITTY_IMAGE_FORMAT_RGBA: bytesPerPixel = 4; break;
    case GHOSTTY_KITTY_IMAGE_FORMAT_GRAY_ALPHA: bytesPerPixel = 2; break;
    case GHOSTTY_KITTY_IMAGE_FORMAT_GRAY: bytesPerPixel = 1; break;
    default:
      setError(QStringLiteral("Unsupported Ghostty Kitty image pixel format"));
      return false;
    }
    if (width == 0 || height == 0
        || width > static_cast<uint32_t>(std::numeric_limits<int>::max())
        || height > static_cast<uint32_t>(std::numeric_limits<int>::max())) {
      setError(QStringLiteral("Ghostty Kitty image dimensions are invalid"));
      return false;
    }
    const size_t rowBytes = static_cast<size_t>(width) * bytesPerPixel;
    if (rowBytes > static_cast<size_t>(std::numeric_limits<int>::max())
        || static_cast<size_t>(height)
            > std::numeric_limits<size_t>::max() / rowBytes
        || rowBytes * static_cast<size_t>(height) != pixels.len) {
      setError(QStringLiteral("Ghostty Kitty image pixel buffer has an invalid size"));
      return false;
    }

    QImage converted;
    QImage imageView;
    switch (format) {
    case GHOSTTY_KITTY_IMAGE_FORMAT_RGB:
      imageView = QImage(reinterpret_cast<const uchar *>(pixels.ptr),
          static_cast<int>(width), static_cast<int>(height),
          static_cast<int>(rowBytes), QImage::Format_RGB888);
      break;
    case GHOSTTY_KITTY_IMAGE_FORMAT_RGBA:
      imageView = QImage(reinterpret_cast<const uchar *>(pixels.ptr),
          static_cast<int>(width), static_cast<int>(height),
          static_cast<int>(rowBytes), QImage::Format_RGBA8888);
      break;
    case GHOSTTY_KITTY_IMAGE_FORMAT_GRAY:
      imageView = QImage(reinterpret_cast<const uchar *>(pixels.ptr),
          static_cast<int>(width), static_cast<int>(height),
          static_cast<int>(rowBytes), QImage::Format_Grayscale8);
      break;
    case GHOSTTY_KITTY_IMAGE_FORMAT_GRAY_ALPHA:
      converted = QImage(static_cast<int>(width), static_cast<int>(height),
          QImage::Format_RGBA8888);
      if (converted.isNull()) {
        setError(QStringLiteral("Could not allocate Ghostty Kitty image"));
        return false;
      }
      for (uint32_t y = 0; y < height; ++y) {
        const uint8_t *source =
            pixels.ptr + static_cast<size_t>(y) * rowBytes;
        uint8_t *destination = converted.scanLine(static_cast<int>(y));
        for (uint32_t x = 0; x < width; ++x) {
          destination[x * 4] = source[x * 2];
          destination[x * 4 + 1] = source[x * 2];
          destination[x * 4 + 2] = source[x * 2];
          destination[x * 4 + 3] = source[x * 2 + 1];
        }
      }
      imageView = converted;
      break;
    default:
      return false;
    }
    if (imageView.isNull()) {
      setError(QStringLiteral("Could not create Ghostty Kitty image view"));
      return false;
    }

    const uint32_t sourceX = std::min(placement.sourceX, width);
    const uint32_t sourceY = std::min(placement.sourceY, height);
    const uint32_t sourceWidth = std::min(
        placement.sourceWidth == 0 ? width : placement.sourceWidth,
        width - sourceX);
    const uint32_t sourceHeight = std::min(
        placement.sourceHeight == 0 ? height : placement.sourceHeight,
        height - sourceY);
    if (sourceWidth == 0 || sourceHeight == 0
        || placement.pixelWidth == 0 || placement.pixelHeight == 0) {
      continue;
    }

    const qreal pixelRatio = devicePixelRatio();
    // The Ghostty placement geometry is in device pixels; QPainter uses Qt's
    // logical coordinates for this item.
    const qreal imagePixelScaleX = cellWidth_
        / std::max<qreal>(1, qRound(cellWidth_ * pixelRatio));
    const qreal imagePixelScaleY = cellHeight_
        / std::max<qreal>(1, qRound(cellHeight_ * pixelRatio));
    const QRectF target(
        placement.column * cellWidth_
            + placement.offsetX * imagePixelScaleX,
        placement.row * cellHeight_
            + placement.offsetY * imagePixelScaleY,
        placement.pixelWidth * imagePixelScaleX,
        placement.pixelHeight * imagePixelScaleY);
    const QRectF source(sourceX, sourceY, sourceWidth, sourceHeight);
    painter->drawImage(target, imageView, source);
  }
  return true;
}

void GhosttyTerminalItem::geometryChange(
    const QRectF &newGeometry, const QRectF &oldGeometry) {
  QQuickPaintedItem::geometryChange(newGeometry, oldGeometry);
  syncTerminalSize();
}

void GhosttyTerminalItem::keyPressEvent(QKeyEvent *event) {
  handleKeyEvent(event);
}

void GhosttyTerminalItem::keyReleaseEvent(QKeyEvent *event) {
  if (event->isAutoRepeat()) {
    event->accept();
    return;
  }
  handleKeyEvent(event);
}

void GhosttyTerminalItem::mousePressEvent(QMouseEvent *event) {
  forceActiveFocus(Qt::MouseFocusReason);
  emit focusRequested();
  event->accept();
}

void GhosttyTerminalItem::wheelEvent(QWheelEvent *event) {
  if (!ready()) {
    event->ignore();
    return;
  }
  const int angle = event->angleDelta().y();
  if (angle == 0) {
    event->accept();
    return;
  }
  wheelAngleRemainder_ += angle;
  const int steps = wheelAngleRemainder_ / 120;
  wheelAngleRemainder_ %= 120;
  if (steps == 0) {
    event->accept();
    return;
  }

  bool mouseTracking = false;
  if (sessionAttached_ && sessionMode_ == QStringLiteral("control")
      && !event->modifiers().testFlag(Qt::ShiftModifier)) {
    const GhosttyResult trackingResult = ghostty_terminal_get(
        terminal_, GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING, &mouseTracking);
    if (trackingResult != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not read Ghostty mouse tracking mode (%1)")
                   .arg(static_cast<int>(trackingResult)));
      event->ignore();
      return;
    }
  }
  if (mouseTracking) {
    if (!sendMouseWheel(event, steps)) {
      event->ignore();
      return;
    }
    event->accept();
    return;
  }

  GhosttyTerminalScrollViewport behavior = {};
  behavior.tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA;
  behavior.value.delta = static_cast<intptr_t>(-steps * 3);
  const GhosttyResult result =
      ghostty_terminal_scroll_viewport(terminal_, behavior);
  if (result == GHOSTTY_SUCCESS) {
    updateRenderState();
    updateSnapshot();
    update();
  } else {
    setError(QStringLiteral("Could not scroll Ghostty terminal (%1)")
                 .arg(static_cast<int>(result)));
  }
  event->accept();
}

bool GhosttyTerminalItem::sendMouseWheel(
    const QWheelEvent *event, int steps) {
  GhosttyResult result =
      ghostty_mouse_encoder_set_from_terminal(mouseEncoder_, terminal_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not sync Ghostty mouse encoder (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  const qreal pixelRatio = devicePixelRatio();
  GhosttyMouseEncoderSize size = GHOSTTY_INIT_SIZED(GhosttyMouseEncoderSize);
  size.screen_width = static_cast<uint32_t>(
      boundedPixelExtent(width(), pixelRatio));
  size.screen_height = static_cast<uint32_t>(
      boundedPixelExtent(height(), pixelRatio));
  size.cell_width = static_cast<uint32_t>(
      std::max(1, qRound(cellWidth_ * pixelRatio)));
  size.cell_height = static_cast<uint32_t>(
      std::max(1, qRound(cellHeight_ * pixelRatio)));
  result = ghostty_mouse_encoder_set(
      mouseEncoder_, GHOSTTY_MOUSE_ENCODER_OPT_SIZE, &size);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not set Ghostty mouse encoder size (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  const int boundedSteps = std::clamp(steps, -64, 64);
  const int eventCount = std::abs(boundedSteps);
  const GhosttyMouseButton button = boundedSteps > 0
      ? GHOSTTY_MOUSE_BUTTON_FOUR : GHOSTTY_MOUSE_BUTTON_FIVE;
  for (int index = 0; index < eventCount; ++index) {
    GhosttyMouseEvent mouseEvent = nullptr;
    result = ghostty_mouse_event_new(nullptr, &mouseEvent);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not create Ghostty mouse event (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }

    const GhosttyMousePosition position = {
        static_cast<float>(event->position().x() * pixelRatio),
        static_cast<float>(event->position().y() * pixelRatio),
    };
    result = ghostty_mouse_event_set_action(
        mouseEvent, GHOSTTY_MOUSE_ACTION_PRESS);
    if (result == GHOSTTY_SUCCESS)
      result = ghostty_mouse_event_set_button(mouseEvent, button);
    if (result == GHOSTTY_SUCCESS)
      result = ghostty_mouse_event_set_mods(
          mouseEvent, modsForQtModifiers(event->modifiers()));
    if (result == GHOSTTY_SUCCESS)
      result = ghostty_mouse_event_set_position(mouseEvent, position);
    if (result != GHOSTTY_SUCCESS) {
      ghostty_mouse_event_free(mouseEvent);
      setError(QStringLiteral("Could not configure Ghostty mouse event (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }

    size_t required = 0;
    result = ghostty_mouse_encoder_encode(
        mouseEncoder_, mouseEvent, nullptr, 0, &required);
    if (result == GHOSTTY_OUT_OF_SPACE)
      result = GHOSTTY_SUCCESS;
    if (result != GHOSTTY_SUCCESS) {
      ghostty_mouse_event_free(mouseEvent);
      setError(QStringLiteral("Could not size Ghostty mouse event (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }
    if (required > static_cast<size_t>(std::numeric_limits<qsizetype>::max())) {
      ghostty_mouse_event_free(mouseEvent);
      setError(QStringLiteral("Encoded Ghostty mouse event exceeds Qt's byte-array limit"));
      return false;
    }

    QByteArray encoded(static_cast<qsizetype>(required), Qt::Uninitialized);
    size_t written = 0;
    result = ghostty_mouse_encoder_encode(
        mouseEncoder_, mouseEvent,
        reinterpret_cast<uint8_t *>(encoded.data()), required, &written);
    ghostty_mouse_event_free(mouseEvent);
    if (result != GHOSTTY_SUCCESS) {
      setError(QStringLiteral("Could not encode Ghostty mouse event (%1)")
                   .arg(static_cast<int>(result)));
      return false;
    }
    if (written > 0) {
      encoded.resize(static_cast<qsizetype>(written));
      emit inputBytes(encoded);
    }
  }

  setError(QString());
  return true;
}

bool GhosttyTerminalItem::updateRenderState() {
  const GhosttyResult result =
      ghostty_render_state_update(renderState_, terminal_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not update Ghostty render state (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  GhosttyRenderStateColors nextColors =
      GHOSTTY_INIT_SIZED(GhosttyRenderStateColors);
  const GhosttyResult colorsResult = ghostty_render_state_get(
      renderState_, GHOSTTY_RENDER_STATE_DATA_COLORS, &nextColors);
  if (colorsResult != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not read Ghostty terminal colors (%1)")
                 .arg(static_cast<int>(colorsResult)));
    return false;
  }

  GhosttyRenderStateCursor nextCursor =
      GHOSTTY_INIT_SIZED(GhosttyRenderStateCursor);
  const GhosttyResult cursorResult = ghostty_render_state_get(
      renderState_, GHOSTTY_RENDER_STATE_DATA_CURSOR, &nextCursor);
  if (cursorResult != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not read Ghostty cursor state (%1)")
                 .arg(static_cast<int>(cursorResult)));
    return false;
  }

  colors_ = nextColors;
  cursor_ = nextCursor;
  const int nextCursorColumn =
      cursor_.viewport_has_value ? cursor_.viewport_x : 0;
  const int nextCursorRow = cursor_.viewport_has_value ? cursor_.viewport_y : 0;
  if (cursorColumn_ != nextCursorColumn || cursorRow_ != nextCursorRow) {
    cursorColumn_ = nextCursorColumn;
    cursorRow_ = nextCursorRow;
    emit cursorChanged();
  }
  return true;
}

bool GhosttyTerminalItem::scheduleAnimationTick() {
  if (!kittyGraphicsSupported_)
    return true;

  GhosttyKittyGraphics graphics = nullptr;
  GhosttyResult result = ghostty_terminal_get(
      terminal_, GHOSTTY_TERMINAL_DATA_KITTY_GRAPHICS, &graphics);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not access Kitty graphics animations (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  uint64_t nextMs = 0;
  const uint64_t nowMs = static_cast<uint64_t>(animationClock_.elapsed());
  result = ghostty_kitty_graphics_animation_tick(graphics, nowMs, &nextMs);
  if (result == GHOSTTY_NO_VALUE) {
    animationTimer_.stop();
    return true;
  }
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not advance Kitty graphics animation (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  if (!updateRenderState())
    return false;
  const uint64_t delayMs = nextMs > nowMs ? nextMs - nowMs : 0;
  animationTimer_.start(static_cast<int>(std::min<uint64_t>(
      delayMs, static_cast<uint64_t>(std::numeric_limits<int>::max()))));
  return true;
}

void GhosttyTerminalItem::tickAnimations() {
  if (!scheduleAnimationTick())
    return;
  update();
}

bool GhosttyTerminalItem::updateSnapshot() {
  GhosttyFormatter formatter = nullptr;
  GhosttyResult result =
      ghostty_formatter_terminal_new(nullptr, &formatter, terminal_);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty formatter (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  uint8_t *buffer = nullptr;
  size_t length = 0;
  result = ghostty_formatter_format_alloc(
      formatter, nullptr, &buffer, &length);
  ghostty_formatter_free(formatter);
  if (result != GHOSTTY_SUCCESS) {
    if (buffer != nullptr)
      ghostty_free(nullptr, buffer, length);
    setError(QStringLiteral("Could not format Ghostty screen (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }
  if (length > static_cast<size_t>(std::numeric_limits<qsizetype>::max())) {
    if (buffer != nullptr)
      ghostty_free(nullptr, buffer, length);
    setError(QStringLiteral("Ghostty screen snapshot exceeds Qt's string limit"));
    return false;
  }

  const char *formatted = buffer == nullptr
      ? "" : reinterpret_cast<const char *>(buffer);
  const QString nextText =
      QString::fromUtf8(formatted, static_cast<qsizetype>(length));
  if (buffer != nullptr)
    ghostty_free(nullptr, buffer, length);
  if (screenText_ != nextText) {
    screenText_ = nextText;
    emit screenChanged();
  }
  return true;
}

bool GhosttyTerminalItem::resizeTerminal(int columns, int rows) {
  const qreal pixelRatio = devicePixelRatio();
  const int cellWidthPixels = std::max(1, qRound(cellWidth_ * pixelRatio));
  const int cellHeightPixels = std::max(1, qRound(cellHeight_ * pixelRatio));
  const GhosttyResult result = ghostty_terminal_resize(
      terminal_, static_cast<uint16_t>(columns), static_cast<uint16_t>(rows),
      cellWidthPixels, cellHeightPixels);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not resize Ghostty terminal (%1)")
                 .arg(static_cast<int>(result)));
    return false;
  }

  const bool changedDimensions = columns_ != columns || rows_ != rows;
  columns_ = columns;
  rows_ = rows;
  cellPixelWidth_ = cellWidthPixels;
  cellPixelHeight_ = cellHeightPixels;
  sessionPixelWidth_ = boundedPixelExtent(width(), pixelRatio);
  sessionPixelHeight_ = boundedPixelExtent(height(), pixelRatio);
  if (changedDimensions)
    emit dimensionsChanged();
  if (!updateRenderState() || !updateSnapshot())
    return false;
  sendSessionResize();
  update();
  return true;
}

bool GhosttyTerminalItem::writeRuntimeFrame(const QJsonObject &message) {
  if (runtimeSocket_.state() != QLocalSocket::ConnectedState) {
    setSessionError(QStringLiteral("Terminal session runtime is not connected"));
    return false;
  }
  QByteArray frame = QJsonDocument(message).toJson(QJsonDocument::Compact);
  frame.append('\n');
  if (runtimeSocket_.write(frame) != frame.size()) {
    setSessionError(runtimeSocket_.errorString());
    return false;
  }
  return true;
}

void GhosttyTerminalItem::handleRuntimeFrames() {
  runtimeBuffer_.append(runtimeSocket_.readAll());
  if (runtimeBuffer_.size() > MaxRuntimeFrameBytes
      && !runtimeBuffer_.contains('\n')) {
    setSessionError(QStringLiteral("Terminal runtime frame exceeded the size limit"));
    runtimeSocket_.abort();
    return;
  }

  while (true) {
    const qsizetype newline = runtimeBuffer_.indexOf('\n');
    if (newline < 0)
      break;
    if (newline > MaxRuntimeFrameBytes) {
      setSessionError(QStringLiteral("Terminal runtime frame exceeded the size limit"));
      runtimeSocket_.abort();
      return;
    }
    const QByteArray line = runtimeBuffer_.left(newline);
    runtimeBuffer_.remove(0, newline + 1);
    QJsonParseError parseError;
    const QJsonDocument document = QJsonDocument::fromJson(line, &parseError);
    if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
      setSessionError(QStringLiteral("Terminal runtime sent an invalid frame"));
      runtimeSocket_.abort();
      return;
    }
    handleRuntimeFrame(document.object());
  }
  if (runtimeBuffer_.size() > MaxRuntimeFrameBytes) {
    setSessionError(QStringLiteral("Terminal runtime frame exceeded the size limit"));
    runtimeSocket_.abort();
  }
}

void GhosttyTerminalItem::handleRuntimeFrame(const QJsonObject &message) {
  const int responseId = message.value(QStringLiteral("id")).toInt();
  if (message.value(QStringLiteral("ok")).isBool()
      && !message.value(QStringLiteral("ok")).toBool()) {
    setSessionError(message.value(QStringLiteral("error")).toString(
        QStringLiteral("Terminal session request failed")));
    if (responseId == createRequestId_) {
      createOnConnect_ = false;
      createRequestId_ = 0;
      sessionCommand_.clear();
    }
    if (responseId == attachRequestId_)
      setSessionAttached(false);
    return;
  }

  if (createOnConnect_ && responseId == createRequestId_) {
    createOnConnect_ = false;
    createRequestId_ = 0;
    sessionCommand_.clear();
    const QString createdSessionId = message
        .value(QStringLiteral("session")).toObject()
        .value(QStringLiteral("id")).toString();
    if (createdSessionId.isEmpty()) {
      setSessionError(QStringLiteral("Runtime created a session without an ID"));
      return;
    }
    if (sessionId_ != createdSessionId) {
      sessionId_ = createdSessionId;
      emit sessionChanged();
    }
    sendAttachRequest();
    return;
  }

  const QString event = message.value(QStringLiteral("event")).toString();
  if (event == QStringLiteral("attached")) {
    if (responseId != attachRequestId_)
      return;
    setSessionError(QString());
    setSessionAttached(true);
    if (sessionMode_ == QStringLiteral("control"))
      sendSessionResize();
    return;
  }
  if (event == QStringLiteral("history")
      || event == QStringLiteral("output")) {
    const QString encoded = message.value(QStringLiteral("data")).toString();
    const QByteArray bytes = QByteArray::fromBase64(encoded.toLatin1());
    if (bytes.toBase64() != encoded.toLatin1()) {
      setSessionError(QStringLiteral("Terminal runtime sent invalid output data"));
      return;
    }
    writeBytes(bytes);
  } else if (event == QStringLiteral("history_unavailable")) {
    setSessionError(message.value(QStringLiteral("reason")).toString(
        QStringLiteral("Terminal session history is unavailable")));
  } else if (event == QStringLiteral("exit")) {
    setSessionAttached(false);
    setSessionError(QStringLiteral("Session process exited with status %1")
                        .arg(message.value(QStringLiteral("returncode")).toInt()));
  }
}

void GhosttyTerminalItem::sendSessionInput(const QByteArray &bytes) {
  if (!sessionAttached_ || sessionMode_ != QStringLiteral("control"))
    return;

  for (qsizetype offset = 0; offset < bytes.size();) {
    const QByteArray chunk = bytes.mid(offset, MaxRuntimeInputBytes);
    offset += chunk.size();
    QJsonObject request;
    request.insert(QStringLiteral("id"), ++nextRuntimeRequestId_);
    request.insert(QStringLiteral("op"), QStringLiteral("input"));
    request.insert(QStringLiteral("session_id"), sessionId_);
    request.insert(QStringLiteral("data"),
        QString::fromLatin1(chunk.toBase64()));
    if (!writeRuntimeFrame(request))
      return;
  }
}

void GhosttyTerminalItem::sendSessionResize() {
  if (!sessionAttached_ || sessionMode_ != QStringLiteral("control"))
    return;
  QJsonObject request;
  request.insert(QStringLiteral("id"), ++nextRuntimeRequestId_);
  request.insert(QStringLiteral("op"), QStringLiteral("resize"));
  request.insert(QStringLiteral("session_id"), sessionId_);
  request.insert(QStringLiteral("rows"), std::clamp(rows_, 1, 500));
  request.insert(QStringLiteral("columns"), std::clamp(columns_, 1, 500));
  request.insert(QStringLiteral("pixel_width"), sessionPixelWidth_);
  request.insert(QStringLiteral("pixel_height"), sessionPixelHeight_);
  writeRuntimeFrame(request);
}

void GhosttyTerminalItem::setSessionError(const QString &message) {
  if (sessionError_ == message)
    return;
  sessionError_ = message;
  emit sessionErrorChanged();
}

void GhosttyTerminalItem::setSessionAttached(bool attached) {
  if (sessionAttached_ == attached)
    return;
  sessionAttached_ = attached;
  emit sessionChanged();
}

void GhosttyTerminalItem::syncTerminalSize() {
  if (!ready())
    return;

  const int columns = std::clamp(
      static_cast<int>(width() / cellWidth_), 1, 2048);
  const int rows = std::clamp(
      static_cast<int>(height() / cellHeight_), 1, 2048);
  const qreal pixelRatio = devicePixelRatio();
  const int cellWidthPixels = std::max(1, qRound(cellWidth_ * pixelRatio));
  const int cellHeightPixels = std::max(1, qRound(cellHeight_ * pixelRatio));
  const int pixelWidth = boundedPixelExtent(width(), pixelRatio);
  const int pixelHeight = boundedPixelExtent(height(), pixelRatio);
  if (columns == columns_ && rows == rows_
      && cellWidthPixels == cellPixelWidth_
      && cellHeightPixels == cellPixelHeight_) {
    if (pixelWidth != sessionPixelWidth_ || pixelHeight != sessionPixelHeight_) {
      sessionPixelWidth_ = pixelWidth;
      sessionPixelHeight_ = pixelHeight;
      sendSessionResize();
    }
    return;
  }
  resizeTerminal(columns, rows);
}

qreal GhosttyTerminalItem::devicePixelRatio() const {
  return window() ? window()->devicePixelRatio() : 1.0;
}

void GhosttyTerminalItem::updateFontMetrics() {
  font_ = QFont(fontFamily_);
  font_.setStyleHint(QFont::Monospace);
  font_.setFixedPitch(true);
  font_.setPixelSize(fontPixelSize_);
  const QFontMetricsF metrics(font_);
  cellWidth_ = std::max<qreal>(1, metrics.horizontalAdvance(QLatin1Char('M')));
  cellHeight_ = std::max<qreal>(1, metrics.height());
  fontAscent_ = metrics.ascent();
}

void GhosttyTerminalItem::handleKeyEvent(QKeyEvent *event) {
  if (!ready()) {
    event->ignore();
    return;
  }

  if (event->type() == QEvent::KeyPress) {
    const char *directions[] = {"left", "down", "up", "right"};
    for (const char *direction : directions) {
      QVariant binding = navigationBindings_.value(
          QString::fromLatin1(direction));
      if (!binding.isValid()) {
        if (strcmp(direction, "left") == 0)
          binding = QStringLiteral("CTRL+H");
        else if (strcmp(direction, "down") == 0)
          binding = QStringLiteral("CTRL+J");
        else if (strcmp(direction, "up") == 0)
          binding = QStringLiteral("CTRL+K");
        else
          binding = QStringLiteral("CTRL+L");
      }
      if (navigationBindingMatches(event, binding)) {
        emit navigationRequested(QString::fromLatin1(direction));
        event->accept();
        return;
      }
    }
  }

  const GhosttyKey key = keyForQtKey(event->key());
  QByteArray text;
  if (event->type() == QEvent::KeyPress
      && !event->modifiers().testFlag(Qt::ControlModifier)) {
    text = event->text().toUtf8();
    if (text.size() == 1
        && static_cast<unsigned char>(text.at(0)) < 0x20) {
      text.clear();
    }
  }
  if (key == GHOSTTY_KEY_UNIDENTIFIED && text.isEmpty()) {
    event->ignore();
    return;
  }

  GhosttyKeyEvent keyEvent = nullptr;
  GhosttyResult result = ghostty_key_event_new(nullptr, &keyEvent);
  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not create Ghostty key event (%1)")
                 .arg(static_cast<int>(result)));
    event->ignore();
    return;
  }

  const GhosttyKeyAction action = event->type() == QEvent::KeyRelease
      ? GHOSTTY_KEY_ACTION_RELEASE
      : (event->isAutoRepeat() ? GHOSTTY_KEY_ACTION_REPEAT
                               : GHOSTTY_KEY_ACTION_PRESS);
  result = ghostty_key_event_set_action(keyEvent, action);
  if (result == GHOSTTY_SUCCESS)
    result = ghostty_key_event_set_key(keyEvent, key);
  if (result == GHOSTTY_SUCCESS) {
    result = ghostty_key_event_set_mods(
        keyEvent, modsForQtModifiers(event->modifiers()));
  }
  if (result == GHOSTTY_SUCCESS) {
    const GhosttyString utf8 = {
        reinterpret_cast<const uint8_t *>(text.constData()),
        static_cast<size_t>(text.size()),
    };
    result = ghostty_key_event_set_utf8(keyEvent, utf8);
  }
  if (result == GHOSTTY_SUCCESS)
    result = ghostty_key_encoder_set_from_terminal(keyEncoder_, terminal_);

  size_t required = 0;
  if (result == GHOSTTY_SUCCESS) {
    result = ghostty_key_encoder_encode(
        keyEncoder_, keyEvent, nullptr, 0, &required);
    if (result == GHOSTTY_OUT_OF_SPACE)
      result = GHOSTTY_SUCCESS;
  }

  if (result != GHOSTTY_SUCCESS) {
    ghostty_key_event_free(keyEvent);
    setError(QStringLiteral("Could not encode Ghostty key event (%1)")
                 .arg(static_cast<int>(result)));
    event->ignore();
    return;
  }

  if (required > static_cast<size_t>(std::numeric_limits<qsizetype>::max())) {
    ghostty_key_event_free(keyEvent);
    setError(QStringLiteral("Encoded Ghostty key event exceeds Qt's byte-array limit"));
    event->ignore();
    return;
  }

  QByteArray encoded(static_cast<qsizetype>(required), Qt::Uninitialized);
  size_t written = 0;
  if (required > 0) {
    result = ghostty_key_encoder_encode(
        keyEncoder_, keyEvent,
        reinterpret_cast<uint8_t *>(encoded.data()), required, &written);
  }
  ghostty_key_event_free(keyEvent);

  if (result != GHOSTTY_SUCCESS) {
    setError(QStringLiteral("Could not encode Ghostty key event (%1)")
                 .arg(static_cast<int>(result)));
    event->ignore();
    return;
  }

  setError(QString());
  if (written > 0) {
    encoded.resize(static_cast<qsizetype>(written));
    emit inputBytes(encoded);
  }
  event->accept();
}

void GhosttyTerminalItem::setError(const QString &message) {
  if (error_ == message)
    return;
  error_ = message;
  emit errorChanged();
  if (!error_.isEmpty())
    qWarning().noquote() << "GhosttyTerminal:" << error_;
}

void GhosttyTerminalItem::writePty(GhosttyTerminal terminal, void *userdata,
    const uint8_t *data, size_t length) {
  Q_UNUSED(terminal);
  auto *self = static_cast<GhosttyTerminalItem *>(userdata);
  if (self == nullptr || data == nullptr || length == 0)
    return;
  if (length > static_cast<size_t>(std::numeric_limits<qsizetype>::max())) {
    self->setError(QStringLiteral("Ghostty PTY response exceeds Qt's byte-array limit"));
    return;
  }

  emit self->inputBytes(QByteArray(reinterpret_cast<const char *>(data),
      static_cast<qsizetype>(length)));
}

void GhosttyTerminalPlugin::registerTypes(const char *uri) {
  const GhosttyResult result = configureGhosttySystem();
  if (result != GHOSTTY_SUCCESS) {
    qCritical() << "Could not install Ghostty PNG decoder:"
                << static_cast<int>(result);
  }
  qmlRegisterType<GhosttyTerminalItem>(uri, 1, 0, "GhosttyTerminal");
}
