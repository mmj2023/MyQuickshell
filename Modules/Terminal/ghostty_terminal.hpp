#pragma once

#include <QByteArray>
#include <QColor>
#include <QElapsedTimer>
#include <QFont>
#include <QLocalSocket>
#include <QQmlExtensionPlugin>
#include <QJsonObject>
#include <QVariantMap>
#include <QQuickPaintedItem>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QWheelEvent>

#include <ghostty/vt.h>

class GhosttyTerminalItem : public QQuickPaintedItem {
  Q_OBJECT
  Q_PROPERTY(bool ready READ ready CONSTANT)
  Q_PROPERTY(QString error READ error NOTIFY errorChanged)
  Q_PROPERTY(QString screenText READ screenText NOTIFY screenChanged)
  Q_PROPERTY(int columns READ columns NOTIFY dimensionsChanged)
  Q_PROPERTY(int rows READ rows NOTIFY dimensionsChanged)
  Q_PROPERTY(int cursorColumn READ cursorColumn NOTIFY cursorChanged)
  Q_PROPERTY(int cursorRow READ cursorRow NOTIFY cursorChanged)
  Q_PROPERTY(bool cursorVisible READ cursorVisible WRITE setCursorVisible NOTIFY cursorVisibleChanged)
  Q_PROPERTY(bool kittyGraphicsSupported READ kittyGraphicsSupported CONSTANT)
  Q_PROPERTY(QString sessionId READ sessionId NOTIFY sessionChanged)
  Q_PROPERTY(bool sessionAttached READ sessionAttached NOTIFY sessionChanged)
  Q_PROPERTY(QString sessionError READ sessionError NOTIFY sessionErrorChanged)
  Q_PROPERTY(QString fontFamily READ fontFamily WRITE setFontFamily NOTIFY fontChanged)
  Q_PROPERTY(int fontPixelSize READ fontPixelSize WRITE setFontPixelSize NOTIFY fontChanged)
  Q_PROPERTY(QColor backgroundColor READ backgroundColor WRITE setBackgroundColor NOTIFY paletteChanged)
  Q_PROPERTY(QColor foregroundColor READ foregroundColor WRITE setForegroundColor NOTIFY paletteChanged)
  Q_PROPERTY(QVariantList colorPalette READ colorPalette WRITE setColorPalette NOTIFY paletteChanged)
  Q_PROPERTY(qreal backgroundOpacity READ backgroundOpacity WRITE setBackgroundOpacity NOTIFY paletteChanged)
  Q_PROPERTY(QVariantMap navigationBindings READ navigationBindings WRITE setNavigationBindings NOTIFY navigationBindingsChanged)

public:
  explicit GhosttyTerminalItem(QQuickItem *parent = nullptr);
  ~GhosttyTerminalItem() override;

  bool ready() const;
  QString error() const;
  QString screenText() const;
  int columns() const;
  int rows() const;
  int cursorColumn() const;
  int cursorRow() const;
  bool cursorVisible() const;
  bool kittyGraphicsSupported() const;
  QString sessionId() const;
  bool sessionAttached() const;
  QString sessionError() const;
  QString fontFamily() const;
  int fontPixelSize() const;
  QColor backgroundColor() const;
  QColor foregroundColor() const;
  QVariantList colorPalette() const;
  qreal backgroundOpacity() const;
  QVariantMap navigationBindings() const;

  void paint(QPainter *painter) override;
  Q_INVOKABLE bool writeBytes(const QByteArray &bytes);
  Q_INVOKABLE bool resize(int columns, int rows);
  Q_INVOKABLE bool attachSession(
      const QString &socketPath, const QString &sessionId,
      const QString &mode = QStringLiteral("control"));
  Q_INVOKABLE bool createSession(
      const QString &socketPath, const QString &name, const QString &cwd,
      const QStringList &command);
  Q_INVOKABLE void detachSession();

public slots:
  void setFontFamily(const QString &fontFamily);
  void setFontPixelSize(int pixelSize);
  void setCursorVisible(bool visible);
  void setBackgroundColor(const QColor &color);
  void setForegroundColor(const QColor &color);
  void setColorPalette(const QVariantList &palette);
  void setBackgroundOpacity(qreal opacity);
  void setNavigationBindings(const QVariantMap &bindings);

signals:
  void errorChanged();
  void screenChanged();
  void dimensionsChanged();
  void cursorChanged();
  void cursorVisibleChanged();
  void sessionChanged();
  void sessionErrorChanged();
  void fontChanged();
  void paletteChanged();
  void navigationBindingsChanged();
  void navigationRequested(const QString &direction);
  void focusRequested();
  void inputBytes(const QByteArray &bytes);

protected:
  void geometryChange(const QRectF &newGeometry,
      const QRectF &oldGeometry) override;
  void keyPressEvent(QKeyEvent *event) override;
  void keyReleaseEvent(QKeyEvent *event) override;
  void mousePressEvent(QMouseEvent *event) override;
  void wheelEvent(QWheelEvent *event) override;

private:
  bool updateSnapshot();
  bool updateRenderState();
  bool paintCells(QPainter *painter, bool backgrounds, bool text);
  bool paintImages(QPainter *painter, GhosttyImageLayer layer);
  bool resizeTerminal(int columns, int rows);
  bool sendMouseWheel(const QWheelEvent *event, int steps);
  void applyTerminalTheme();
  bool scheduleAnimationTick();
  bool sendAttachRequest();
  bool writeRuntimeFrame(const QJsonObject &message);
  void handleRuntimeFrames();
  void handleRuntimeFrame(const QJsonObject &message);
  void sendSessionInput(const QByteArray &bytes);
  void sendSessionResize();
  void setSessionError(const QString &message);
  void setSessionAttached(bool attached);
  void tickAnimations();
  void syncTerminalSize();
  void updateFontMetrics();
  qreal devicePixelRatio() const;
  void handleKeyEvent(QKeyEvent *event);
  void setError(const QString &message);
  static void writePty(GhosttyTerminal terminal, void *userdata,
      const uint8_t *data, size_t length);

  GhosttyTerminal terminal_ = nullptr;
  GhosttyRenderState renderState_ = nullptr;
  GhosttyRenderStateRowIterator rowIterator_ = nullptr;
  GhosttyRenderStateRowCells rowCells_ = nullptr;
  GhosttyRenderStateImageIterator imageIterator_ = nullptr;
  GhosttyKeyEncoder keyEncoder_ = nullptr;
  GhosttyMouseEncoder mouseEncoder_ = nullptr;
  QLocalSocket runtimeSocket_;
  QByteArray runtimeBuffer_;
  GhosttyRenderStateColors colors_{};
  GhosttyRenderStateCursor cursor_{};
  QElapsedTimer animationClock_;
  QTimer animationTimer_;
  QString error_;
  QString screenText_;
  QString sessionId_;
  QString sessionError_;
  QString sessionMode_;
  QString sessionName_;
  QString sessionCwd_;
  QStringList sessionCommand_;
  QString fontFamily_ = QStringLiteral("monospace");
  QFont font_;
  qreal cellWidth_ = 8.0;
  qreal cellHeight_ = 16.0;
  qreal fontAscent_ = 12.0;
  int fontPixelSize_ = 14;
  int columns_ = 80;
  int rows_ = 24;
  int cellPixelWidth_ = 8;
  int cellPixelHeight_ = 16;
  int sessionPixelWidth_ = 1;
  int sessionPixelHeight_ = 1;
  int wheelAngleRemainder_ = 0;
  int cursorColumn_ = 0;
  int cursorRow_ = 0;
  bool cursorVisible_ = true;
  QColor backgroundColor_;
  QColor foregroundColor_;
  QVariantList colorPalette_;
  qreal backgroundOpacity_ = 1.0;
  QVariantMap navigationBindings_;
  int nextRuntimeRequestId_ = 0;
  int createRequestId_ = 0;
  int attachRequestId_ = 0;
  QMetaObject::Connection screenChangedConnection_;
  bool createOnConnect_ = false;
  bool sessionAttached_ = false;
  bool intentionalDisconnect_ = false;
  bool kittyGraphicsSupported_ = false;
};

class GhosttyTerminalPlugin final : public QQmlExtensionPlugin {
  Q_OBJECT
  Q_PLUGIN_METADATA(IID "org.qt-project.Qt.QQmlExtensionInterface")

public:
  void registerTypes(const char *uri) override;
};
