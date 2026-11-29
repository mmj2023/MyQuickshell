#pragma once

#include <QObject>
#include <QQmlExtensionPlugin>
#include <QQuickWindow>

#include <cstdint>

struct wl_callback;

class NativeInputController : public QObject {
  Q_OBJECT

public:
  using QObject::QObject;
  ~NativeInputController() override;

  Q_INVOKABLE bool setTransparentForInput(QQuickWindow *window, bool enabled);
  Q_INVOKABLE bool supportsWaylandFrameCallbacks() const;
  Q_INVOKABLE bool requestWaylandFrameCallback(QQuickWindow *window);
  Q_INVOKABLE void cancelWaylandFrameCallback();

signals:
  void waylandFramePresented();

private:
  static void onWaylandFramePresented(void *data, wl_callback *callback,
                                      std::uint32_t time);
  wl_callback *frameCallback_ = nullptr;
};

class NativeInputPlugin final : public QQmlExtensionPlugin {
  Q_OBJECT
  Q_PLUGIN_METADATA(IID "org.qt-project.Qt.QQmlExtensionInterface")

public:
  void registerTypes(const char *uri) override;
};
