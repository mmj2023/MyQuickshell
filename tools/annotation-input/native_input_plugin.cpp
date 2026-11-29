#include "native_input_plugin.hpp"

#include <QDebug>
#include <QtQml>

#ifdef MYQUICKSHELL_HAVE_WAYLAND_FRAME_CALLBACK
#include <qpa/qplatformnativeinterface.h>
#include <wayland-client.h>
#endif

bool NativeInputController::setTransparentForInput(
    QQuickWindow *window, bool enabled) {
  if (window == nullptr) {
    qWarning() << "NativeInputController: cannot change input transparency "
                  "without a window";
    return false;
  }

  window->setFlag(Qt::WindowTransparentForInput, enabled);
  const bool applied =
      window->flags().testFlag(Qt::WindowTransparentForInput) == enabled;
  if (!applied)
    qWarning() << "NativeInputController: could not update window input region";
  return applied;
}

NativeInputController::~NativeInputController() {
  cancelWaylandFrameCallback();
}

bool NativeInputController::supportsWaylandFrameCallbacks() const {
#ifdef MYQUICKSHELL_HAVE_WAYLAND_FRAME_CALLBACK
  return true;
#else
  return false;
#endif
}

bool NativeInputController::requestWaylandFrameCallback(
    QQuickWindow *window) {
#ifdef MYQUICKSHELL_HAVE_WAYLAND_FRAME_CALLBACK
  if (window == nullptr) {
    qWarning() << "NativeInputController: cannot wait for a frame without a "
                  "window";
    return false;
  }
  if (frameCallback_ != nullptr) {
    qWarning() << "NativeInputController: a Wayland frame callback is already "
                  "pending";
    return false;
  }

  auto *nativeInterface = QGuiApplication::platformNativeInterface();
  auto *surface = nativeInterface == nullptr
      ? nullptr
      : static_cast<wl_surface *>(
            nativeInterface->nativeResourceForWindow("surface", window));
  if (surface == nullptr) {
    qWarning() << "NativeInputController: Wayland surface is unavailable";
    return false;
  }

  auto *callback = wl_surface_frame(surface);
  if (callback == nullptr) {
    qWarning() << "NativeInputController: could not request a Wayland frame "
                  "callback";
    return false;
  }

  static const wl_callback_listener listener = {
      &NativeInputController::onWaylandFramePresented};
  if (wl_callback_add_listener(callback, &listener, this) < 0) {
    wl_callback_destroy(callback);
    qWarning() << "NativeInputController: could not listen for the Wayland "
                  "frame callback";
    return false;
  }

  frameCallback_ = callback;
  return true;
#else
  Q_UNUSED(window);
  qWarning() << "NativeInputController: Wayland frame callbacks are "
                "unavailable in this build";
  return false;
#endif
}

void NativeInputController::cancelWaylandFrameCallback() {
#ifdef MYQUICKSHELL_HAVE_WAYLAND_FRAME_CALLBACK
  if (frameCallback_ == nullptr)
    return;
  wl_callback_destroy(frameCallback_);
  frameCallback_ = nullptr;
#endif
}

void NativeInputController::onWaylandFramePresented(
    void *data, wl_callback *callback, std::uint32_t time) {
#ifdef MYQUICKSHELL_HAVE_WAYLAND_FRAME_CALLBACK
  Q_UNUSED(time);
  auto *controller = static_cast<NativeInputController *>(data);
  if (controller->frameCallback_ != callback) {
    wl_callback_destroy(callback);
    return;
  }

  controller->frameCallback_ = nullptr;
  wl_callback_destroy(callback);
  emit controller->waylandFramePresented();
#else
  Q_UNUSED(data);
  Q_UNUSED(callback);
  Q_UNUSED(time);
#endif
}

void NativeInputPlugin::registerTypes(const char *uri) {
  qmlRegisterType<NativeInputController>(
      uri, 1, 0, "NativeInputController");
}
