#include "notification_server.hpp"

#include <QBuffer>
#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusMetaType>
#include <QDBusReply>
#include <QImage>
#include <QLoggingCategory>
#include <QtQml>

#include <limits>

namespace {

constexpr auto kService = "org.freedesktop.Notifications";
constexpr auto kObjectPath = "/org/freedesktop/Notifications";
constexpr auto kInterface = "org.freedesktop.Notifications";

Q_LOGGING_CATEGORY(logNotificationPid, "myquickshell.notification-server")

struct DBusNotificationImage {
  qint32 width = 0;
  qint32 height = 0;
  qint32 rowStride = 0;
  bool hasAlpha = false;
  qint32 bitsPerSample = 0;
  qint32 channels = 0;
  QByteArray data;
};

const QDBusArgument &operator>>(const QDBusArgument &argument,
                                DBusNotificationImage &image) {
  argument.beginStructure();
  argument >> image.width >> image.height >> image.rowStride >>
      image.hasAlpha >> image.bitsPerSample >> image.channels >> image.data;
  argument.endStructure();
  return argument;
}

const QDBusArgument &operator<<(QDBusArgument &argument,
                                const DBusNotificationImage &image) {
  argument.beginStructure();
  argument << image.width << image.height << image.rowStride << image.hasAlpha
           << image.bitsPerSample << image.channels << image.data;
  argument.endStructure();
  return argument;
}

QImage decodeImage(const QVariant &value) {
  if (!value.canConvert<QDBusArgument>())
    return {};
  const QDBusArgument argument = value.value<QDBusArgument>();
  DBusNotificationImage image;
  argument >> image;
  const int channels = image.hasAlpha ? 4 : 3;
  const qint64 minimumRowStride = static_cast<qint64>(image.width) * channels;
  const qint64 requiredBytes =
      static_cast<qint64>(image.rowStride) * image.height;
  if (image.width <= 0 || image.height <= 0 || image.bitsPerSample != 8 ||
      image.width > 16384 || image.height > 16384 ||
      image.channels != channels || image.rowStride < minimumRowStride ||
      requiredBytes > image.data.size() || requiredBytes > 64 * 1024 * 1024)
    return {};
  const auto format =
      image.hasAlpha ? QImage::Format_RGBA8888 : QImage::Format_RGB888;
  return QImage(reinterpret_cast<const uchar *>(image.data.constData()),
                image.width, image.height, image.rowStride, format)
      .copy();
}

QString dataUrl(const QImage &image) {
  if (image.isNull())
    return {};
  QByteArray bytes;
  QBuffer buffer(&bytes);
  if (!buffer.open(QIODevice::WriteOnly) || !image.save(&buffer, "PNG"))
    return {};
  return QStringLiteral("data:image/png;base64,") +
         QString::fromLatin1(bytes.toBase64());
}

} // namespace

Q_DECLARE_METATYPE(DBusNotificationImage)

NotificationPidAction::NotificationPidAction(NotificationPidServer *server,
                                             QObject *notification,
                                             QString identifier, QString text)
    : QObject(notification), server_(server), notification_(notification),
      identifier_(std::move(identifier)), text_(std::move(text)) {}

QString NotificationPidAction::identifier() const { return identifier_; }
QString NotificationPidAction::text() const { return text_; }

void NotificationPidAction::invoke() {
  auto *notification =
      qobject_cast<NotificationPidNotification *>(notification_);
  if (!notification || !notification->tracked())
    return;
  server_->invokeAction(notification->id(), identifier_);
  if (!notification->resident())
    notification->dismiss();
}

NotificationPidNotification::NotificationPidNotification(
    NotificationPidServer *server, quint32 id)
    : QObject(server), server_(server), id_(id) {}

quint32 NotificationPidNotification::id() const { return id_; }
bool NotificationPidNotification::tracked() const { return tracked_; }
bool NotificationPidNotification::lastGeneration() const {
  return lastGeneration_;
}
void NotificationPidNotification::setLastGeneration() {
  lastGeneration_ = true;
}
qreal NotificationPidNotification::expireTimeout() const {
  return expireTimeout_;
}
QString NotificationPidNotification::appName() const { return appName_; }
quint32 NotificationPidNotification::senderPid() const { return senderPid_; }
QString NotificationPidNotification::appIcon() const { return appIcon_; }
QString NotificationPidNotification::summary() const { return summary_; }
QString NotificationPidNotification::body() const { return body_; }
quint8 NotificationPidNotification::urgency() const { return urgency_; }
QVariantList NotificationPidNotification::actions() const { return actions_; }
bool NotificationPidNotification::hasActionIcons() const {
  return hasActionIcons_;
}
bool NotificationPidNotification::resident() const { return resident_; }
bool NotificationPidNotification::transient() const { return transient_; }
QString NotificationPidNotification::desktopEntry() const {
  return desktopEntry_;
}
QString NotificationPidNotification::image() const { return image_; }
bool NotificationPidNotification::hasInlineReply() const {
  return hasInlineReply_;
}
QString NotificationPidNotification::inlineReplyPlaceholder() const {
  return inlineReplyPlaceholder_;
}
QVariantMap NotificationPidNotification::hints() const { return hints_; }

void NotificationPidNotification::setTracked(bool tracked) {
  if (tracked)
    tracked_ = true;
  else
    dismiss();
  emit trackedChanged();
}

void NotificationPidNotification::update(
    const QString &appName, quint32 senderPid, const QString &appIcon,
    const QString &summary, const QString &body, const QStringList &actions,
    QVariantMap hints, qint32 expireTimeout) {
  appName_ = appName;
  senderPid_ = senderPid;
  appIcon_ = appIcon;
  summary_ = summary;
  body_ = body;
  expireTimeout_ = expireTimeout;
  urgency_ = static_cast<quint8>(
      qBound(0U, hints.value(QStringLiteral("urgency")).toUInt(), 2U));
  hasActionIcons_ = hints.value(QStringLiteral("action-icons")).toBool();
  resident_ = hints.value(QStringLiteral("resident")).toBool();
  transient_ = hints.value(QStringLiteral("transient")).toBool();
  desktopEntry_ = hints.value(QStringLiteral("desktop-entry")).toString();
  hasInlineReply_ = false;
  inlineReplyPlaceholder_.clear();
  hints_ = hints;

  QString imageDataKey;
  const QStringList imageDataKeys = {QStringLiteral("image-data"),
                                     QStringLiteral("image_data")};
  for (const auto &key : imageDataKeys) {
    if (hints_.contains(key)) {
      imageDataKey = key;
      break;
    }
  }
  image_.clear();
  if (!imageDataKey.isEmpty()) {
    image_ = dataUrl(decodeImage(hints_.value(imageDataKey)));
  }
  for (const auto &key : imageDataKeys)
    hints_.remove(key);
  if (image_.isEmpty()) {
    QString imagePathKey;
    for (const auto &key :
         {QStringLiteral("image-path"), QStringLiteral("image_path")}) {
      if (hints_.contains(key)) {
        imagePathKey = key;
        break;
      }
    }
    if (!imagePathKey.isEmpty()) {
      const QString path = hints_.value(imagePathKey).toString();
      if (!path.isEmpty()) {
        image_ = path.startsWith(QStringLiteral("file:")) ||
                         path.startsWith(QLatin1Char('/'))
                     ? path
                     : QStringLiteral("image://icon/") + path;
      }
    }
  }

  if (image_.isEmpty() && hints_.contains(QStringLiteral("icon_data")))
    image_ = dataUrl(decodeImage(hints_.value(QStringLiteral("icon_data"))));

  for (const auto &key :
       {QStringLiteral("image-data"), QStringLiteral("image_data"),
        QStringLiteral("image-path"), QStringLiteral("image_path"),
        QStringLiteral("icon_data")})
    hints_.remove(key);

  for (auto *action : actionObjects_)
    delete action;
  actions_.clear();
  actionObjects_.clear();
  if (actions.size() % 2 == 0) {
    for (qsizetype index = 0; index < actions.size(); index += 2) {
      const QString identifier = actions.at(index);
      const QString text = actions.at(index + 1);
      if (identifier == QStringLiteral("inline-reply")) {
        hasInlineReply_ = true;
        inlineReplyPlaceholder_ = text;
        continue;
      }
      auto *action = new NotificationPidAction(server_, this, identifier, text);
      actionObjects_.append(action);
      actions_.append(QVariant::fromValue(static_cast<QObject *>(action)));
    }
  } else {
    qCWarning(logNotificationPid)
        << "Notification action list has an odd number of entries";
  }
  emit propertiesChanged();
  emit actionsChanged();
}

void NotificationPidNotification::dismiss() { close(2); }
void NotificationPidNotification::expire() { close(1); }

void NotificationPidNotification::sendInlineReply(const QString &replyText) {
  if (!tracked_ || !hasInlineReply_)
    return;
  server_->sendReply(id_, replyText);
  if (!resident_)
    dismiss();
}

void NotificationPidNotification::close(quint32 reason) {
  if (!tracked_)
    return;
  tracked_ = false;
  emit trackedChanged();
  emit closed(reason);
  server_->closeNotification(this, reason);
}

NotificationPidList::NotificationPidList(QObject *parent)
    : QAbstractListModel(parent) {}

int NotificationPidList::rowCount(const QModelIndex &parent) const {
  return parent.isValid() ? 0 : notifications_.size();
}

QVariant NotificationPidList::data(const QModelIndex &index, int role) const {
  if (role != Qt::DisplayRole || !index.isValid() || index.row() < 0 ||
      index.row() >= notifications_.size())
    return {};
  return QVariant::fromValue(
      static_cast<QObject *>(notifications_.at(index.row())));
}

int NotificationPidList::count() const { return notifications_.size(); }

QObject *NotificationPidList::get(int index) const {
  return index >= 0 && index < notifications_.size() ? notifications_.at(index)
                                                     : nullptr;
}

void NotificationPidList::append(NotificationPidNotification *notification) {
  const int index = notifications_.size();
  beginInsertRows({}, index, index);
  notifications_.append(notification);
  endInsertRows();
  emit countChanged();
}

void NotificationPidList::remove(NotificationPidNotification *notification) {
  const int index = notifications_.indexOf(notification);
  if (index < 0)
    return;
  beginRemoveRows({}, index, index);
  notifications_.removeAt(index);
  endRemoveRows();
  emit countChanged();
}

NotificationPidServer::NotificationPidServer(QObject *parent)
    : QObject(parent), connection_(QDBusConnection::sessionBus()),
      serviceWatcher_(kService, QDBusConnection::sessionBus(),
                      QDBusServiceWatcher::WatchForUnregistration, this),
      trackedNotifications_(this) {
  qDBusRegisterMetaType<DBusNotificationImage>();
  connect(&serviceWatcher_, &QDBusServiceWatcher::serviceUnregistered, this,
          [this](const QString &) { tryRegister(); });
  if (!connection_.isConnected()) {
    qCWarning(logNotificationPid) << "Cannot connect to the session bus; using "
                                     "native Quickshell notifications";
    return;
  }
  tryRegister();
}

NotificationPidServer::~NotificationPidServer() {
  if (ownsService_)
    connection_.unregisterService(kService);
  if (objectRegistered_)
    connection_.unregisterObject(kObjectPath);
}

bool NotificationPidServer::available() const { return available_; }

NotificationPidList *NotificationPidServer::trackedNotifications() {
  return &trackedNotifications_;
}

bool NotificationPidServer::inlineReplySupported() const { return true; }

void NotificationPidServer::disable() {
  enabled_ = false;
  if (ownsService_) {
    connection_.unregisterService(kService);
    ownsService_ = false;
  }
  if (objectRegistered_) {
    connection_.unregisterObject(kObjectPath);
    objectRegistered_ = false;
  }
  setAvailable(false);
}

void NotificationPidServer::markExistingNotificationsAsPreviousGeneration() {
  for (auto *notification : notifications_)
    notification->setLastGeneration();
}

void NotificationPidServer::tryRegister() {
  if (!enabled_ || !connection_.isConnected())
    return;
  if (!objectRegistered_) {
    objectRegistered_ = connection_.registerObject(
        kObjectPath, this, QDBusConnection::ExportAllSlots);
    if (!objectRegistered_) {
      qCWarning(logNotificationPid)
          << "Could not register notification D-Bus object:"
          << connection_.lastError().message();
      setAvailable(false);
      return;
    }
  }
  ownsService_ = connection_.registerService(kService);
  if (!ownsService_) {
    qCWarning(logNotificationPid)
        << "Notification service is already owned; falling back to Quickshell";
    connection_.unregisterObject(kObjectPath);
    objectRegistered_ = false;
  }
  setAvailable(ownsService_);
}

void NotificationPidServer::setAvailable(bool available) {
  if (available_ == available)
    return;
  available_ = available;
  emit availableChanged();
}

void NotificationPidServer::emitDbusSignal(const QString &name,
                                           const QVariantList &arguments) {
  QDBusMessage message =
      QDBusMessage::createSignal(kObjectPath, kInterface, name);
  message.setArguments(arguments);
  if (!connection_.send(message))
    qCWarning(logNotificationPid) << "Could not send" << name << "signal";
}

NotificationPidNotification *
NotificationPidServer::findNotification(uint id) const {
  for (auto *notification : notifications_) {
    if (notification->id() == id)
      return notification;
  }
  return nullptr;
}

quint32 NotificationPidServer::allocateNotificationId() {
  for (quint64 attempts = 0; attempts < std::numeric_limits<quint32>::max();
       ++attempts) {
    quint32 candidate = nextId_++;
    if (candidate == 0) {
      candidate = nextId_++;
    }
    if (nextId_ == 0)
      nextId_ = 1;
    if (!findNotification(candidate))
      return candidate;
  }
  return 0;
}

uint NotificationPidServer::Notify(const QString &appName, uint replacesId,
                                   const QString &appIcon,
                                   const QString &summary, const QString &body,
                                   const QStringList &actions,
                                   const QVariantMap &hints,
                                   int expireTimeout) {
  if (actions.size() % 2 != 0) {
    sendErrorReply(QDBusError::InvalidArgs,
                   QStringLiteral("Actions must be identifier/label pairs"));
    return 0;
  }

  quint32 senderPid = 0;
  if (calledFromDBus()) {
    const QString sender = message().service();
    const auto *busInterface = connection_.interface();
    if (busInterface && !sender.isEmpty()) {
      const QDBusReply<uint> reply = busInterface->servicePid(sender);
      if (reply.isValid())
        senderPid = reply.value();
      else
        qCWarning(logNotificationPid)
            << "Could not resolve notification sender PID:"
            << reply.error().message();
    }
  }

  NotificationPidNotification *notification =
      replacesId == 0 ? nullptr : findNotification(replacesId);
  const bool isNew = notification == nullptr;
  if (isNew) {
    const quint32 id = allocateNotificationId();
    if (id == 0) {
      sendErrorReply(QDBusError::LimitsExceeded,
                     QStringLiteral("No notification IDs are available"));
      return 0;
    }
    notification = new NotificationPidNotification(this, id);
  }

  notification->update(appName, senderPid, appIcon, summary, body, actions,
                       hints, expireTimeout);
  if (isNew) {
    emit this->notification(notification);
    if (notification->tracked()) {
      notifications_.append(notification);
      trackedNotifications_.append(notification);
    } else {
      emitDbusSignal(QStringLiteral("NotificationClosed"),
                     {notification->id(), 2U});
      notification->deleteLater();
    }
  }
  return notification->id();
}

void NotificationPidServer::CloseNotification(uint id) {
  auto *notification = findNotification(id);
  if (!notification) {
    sendErrorReply(QDBusError::InvalidArgs,
                   QStringLiteral("Unknown notification ID"));
    return;
  }
  notification->close(3);
}

QStringList NotificationPidServer::GetCapabilities() const {
  return {QStringLiteral("persistence"),
          QStringLiteral("body"),
          QStringLiteral("body-markup"),
          QStringLiteral("body-hyperlinks"),
          QStringLiteral("body-images"),
          QStringLiteral("actions"),
          QStringLiteral("action-icons"),
          QStringLiteral("icon-static"),
          QStringLiteral("sound"),
          QStringLiteral("x-myquickshell-inline-reply")};
}

QString
NotificationPidServer::GetServerInformation(QString &vendor, QString &version,
                                            QString &specVersion) const {
  vendor = QStringLiteral("MyQuickshell");
  version = QCoreApplication::applicationVersion();
  if (version.isEmpty())
    version = QStringLiteral("1.0");
  specVersion = QStringLiteral("1.3");
  return QStringLiteral("MyQuickshell");
}

void NotificationPidServer::invokeAction(quint32 id,
                                         const QString &identifier) {
  emitDbusSignal(QStringLiteral("ActionInvoked"), {id, identifier});
}

void NotificationPidServer::sendReply(quint32 id, const QString &replyText) {
  emitDbusSignal(QStringLiteral("ActionInvoked"),
                 {id, QStringLiteral("inline-reply")});
  emitDbusSignal(QStringLiteral("NotificationReplied"), {id, replyText});
}

void NotificationPidServer::closeNotification(
    NotificationPidNotification *notification, quint32 reason) {
  if (!notification || !notifications_.removeOne(notification))
    return;
  trackedNotifications_.remove(notification);
  emitDbusSignal(QStringLiteral("NotificationClosed"),
                 {notification->id(), reason});
  notification->deleteLater();
}

void NotificationPidPlugin::registerTypes(const char *uri) {
  qmlRegisterType<NotificationPidAccess>(uri, 1, 0, "NotificationPidAccess");
}

QObject *NotificationPidAccess::server() const {
  // Keep the backend alive across QML generation reloads.
  static auto *server = new NotificationPidServer;
  QQmlEngine::setObjectOwnership(server, QQmlEngine::CppOwnership);
  return server;
}
