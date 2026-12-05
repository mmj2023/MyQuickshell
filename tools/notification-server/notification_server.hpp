#pragma once

#include <QAbstractListModel>
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusServiceWatcher>
#include <QObject>
#include <QQmlExtensionPlugin>
#include <QVariantMap>

class NotificationPidServer;

class NotificationPidAction final : public QObject {
  Q_OBJECT
  Q_PROPERTY(QString identifier READ identifier CONSTANT)
  Q_PROPERTY(QString text READ text NOTIFY textChanged)

public:
  NotificationPidAction(NotificationPidServer *server, QObject *notification,
                        QString identifier, QString text);
  QString identifier() const;
  QString text() const;
  Q_INVOKABLE void invoke();

signals:
  void textChanged();

private:
  NotificationPidServer *server_;
  QObject *notification_;
  QString identifier_;
  QString text_;
};

class NotificationPidNotification final : public QObject {
  Q_OBJECT
  Q_PROPERTY(quint32 id READ id CONSTANT)
  Q_PROPERTY(bool tracked READ tracked WRITE setTracked NOTIFY trackedChanged)
  Q_PROPERTY(bool lastGeneration READ lastGeneration CONSTANT)
  Q_PROPERTY(qreal expireTimeout READ expireTimeout NOTIFY propertiesChanged)
  Q_PROPERTY(QString appName READ appName NOTIFY propertiesChanged)
  Q_PROPERTY(quint32 senderPid READ senderPid NOTIFY propertiesChanged)
  Q_PROPERTY(QString appIcon READ appIcon NOTIFY propertiesChanged)
  Q_PROPERTY(QString summary READ summary NOTIFY propertiesChanged)
  Q_PROPERTY(QString body READ body NOTIFY propertiesChanged)
  Q_PROPERTY(quint8 urgency READ urgency NOTIFY propertiesChanged)
  Q_PROPERTY(QVariantList actions READ actions NOTIFY actionsChanged)
  Q_PROPERTY(bool hasActionIcons READ hasActionIcons NOTIFY propertiesChanged)
  Q_PROPERTY(bool resident READ resident NOTIFY propertiesChanged)
  Q_PROPERTY(bool transient READ transient NOTIFY propertiesChanged)
  Q_PROPERTY(QString desktopEntry READ desktopEntry NOTIFY propertiesChanged)
  Q_PROPERTY(QString image READ image NOTIFY propertiesChanged)
  Q_PROPERTY(bool hasInlineReply READ hasInlineReply NOTIFY propertiesChanged)
  Q_PROPERTY(QString inlineReplyPlaceholder READ inlineReplyPlaceholder NOTIFY
                 propertiesChanged)
  Q_PROPERTY(QVariantMap hints READ hints NOTIFY propertiesChanged)

public:
  NotificationPidNotification(NotificationPidServer *server, quint32 id);
  quint32 id() const;
  bool tracked() const;
  void setTracked(bool tracked);
  bool lastGeneration() const;
  void setLastGeneration();
  qreal expireTimeout() const;
  QString appName() const;
  quint32 senderPid() const;
  QString appIcon() const;
  QString summary() const;
  QString body() const;
  quint8 urgency() const;
  QVariantList actions() const;
  bool hasActionIcons() const;
  bool resident() const;
  bool transient() const;
  QString desktopEntry() const;
  QString image() const;
  bool hasInlineReply() const;
  QString inlineReplyPlaceholder() const;
  QVariantMap hints() const;
  void update(const QString &appName, quint32 senderPid, const QString &appIcon,
              const QString &summary, const QString &body,
              const QStringList &actions, QVariantMap hints,
              qint32 expireTimeout);
  Q_INVOKABLE void dismiss();
  Q_INVOKABLE void expire();
  Q_INVOKABLE void sendInlineReply(const QString &replyText);

signals:
  void trackedChanged();
  void actionsChanged();
  void propertiesChanged();
  void closed(quint32 reason);

private:
  friend class NotificationPidServer;
  void close(quint32 reason);

  NotificationPidServer *server_;
  quint32 id_;
  bool tracked_ = false;
  bool lastGeneration_ = false;
  qreal expireTimeout_ = -1;
  QString appName_;
  quint32 senderPid_ = 0;
  QString appIcon_;
  QString summary_;
  QString body_;
  quint8 urgency_ = 1;
  QVariantList actions_;
  QList<NotificationPidAction *> actionObjects_;
  bool hasActionIcons_ = false;
  bool resident_ = false;
  bool transient_ = false;
  QString desktopEntry_;
  QString image_;
  bool hasInlineReply_ = false;
  QString inlineReplyPlaceholder_;
  QVariantMap hints_;
};

class NotificationPidList final : public QAbstractListModel {
  Q_OBJECT
  Q_PROPERTY(int count READ count NOTIFY countChanged)

public:
  explicit NotificationPidList(QObject *parent = nullptr);
  int rowCount(const QModelIndex &parent = QModelIndex()) const override;
  QVariant data(const QModelIndex &index, int role) const override;
  int count() const;
  Q_INVOKABLE QObject *get(int index) const;
  void append(NotificationPidNotification *notification);
  void remove(NotificationPidNotification *notification);

signals:
  void countChanged();

private:
  QList<NotificationPidNotification *> notifications_;
};

class NotificationPidServer final : public QObject, protected QDBusContext {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
  Q_PROPERTY(bool available READ available NOTIFY availableChanged)
  Q_PROPERTY(NotificationPidList *trackedNotifications READ trackedNotifications
                 CONSTANT)
  Q_PROPERTY(bool inlineReplySupported READ inlineReplySupported CONSTANT)

public:
  explicit NotificationPidServer(QObject *parent = nullptr);
  ~NotificationPidServer() override;
  bool available() const;
  NotificationPidList *trackedNotifications();
  bool inlineReplySupported() const;
  Q_INVOKABLE void disable();
  Q_INVOKABLE void markExistingNotificationsAsPreviousGeneration();
  void invokeAction(quint32 id, const QString &identifier);
  void sendReply(quint32 id, const QString &replyText);
  void closeNotification(NotificationPidNotification *notification,
                         quint32 reason);
  quint32 allocateNotificationId();

signals:
  void notification(NotificationPidNotification *notification);
  void availableChanged();

public slots:
  uint Notify(const QString &appName, uint replacesId, const QString &appIcon,
              const QString &summary, const QString &body,
              const QStringList &actions, const QVariantMap &hints,
              int expireTimeout);
  void CloseNotification(uint id);
  QStringList GetCapabilities() const;
  QString GetServerInformation(QString &vendor, QString &version,
                               QString &specVersion) const;

private:
  void tryRegister();
  void setAvailable(bool available);
  void emitDbusSignal(const QString &name, const QVariantList &arguments);
  NotificationPidNotification *findNotification(uint id) const;

  QDBusConnection connection_;
  QDBusServiceWatcher serviceWatcher_;
  NotificationPidList trackedNotifications_;
  QList<NotificationPidNotification *> notifications_;
  quint32 nextId_ = 1;
  bool available_ = false;
  bool enabled_ = true;
  bool objectRegistered_ = false;
  bool ownsService_ = false;
};

class NotificationPidPlugin final : public QQmlExtensionPlugin {
  Q_OBJECT
  Q_PLUGIN_METADATA(IID "org.qt-project.Qt.QQmlExtensionInterface")

public:
  void registerTypes(const char *uri) override;
};

class NotificationPidAccess : public QObject {
  Q_OBJECT
  Q_PROPERTY(QObject *server READ server CONSTANT)

public:
  using QObject::QObject;
  QObject *server() const;
};
