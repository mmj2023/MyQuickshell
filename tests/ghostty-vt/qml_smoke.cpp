#define _XOPEN_SOURCE 600

#include <QByteArray>
#include <QCoreApplication>
#include <QDebug>
#include <QDir>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QFont>
#include <QFontMetricsF>
#include <QGuiApplication>
#include <QImage>
#include <QKeyEvent>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QMetaObject>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickItem>
#include <QQuickWindow>
#include <QProcess>
#include <QTemporaryDir>
#include <QTimer>
#include <QThread>
#include <QVariant>
#include <QWheelEvent>

#include <ghostty/vt/terminal.h>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <limits>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

struct ClipboardCapture {
  QByteArray ptyOutput;
  QByteArray writtenMime;
  QByteArray writtenData;
  int writeCount = 0;
  int readCount = 0;
  GhosttyClipboardLocation readLocation =
      GHOSTTY_CLIPBOARD_LOCATION_STANDARD;
};

static void capturePtyOutput(
    GhosttyTerminal, void *userdata, const uint8_t *data, size_t length) {
  auto *capture = static_cast<ClipboardCapture *>(userdata);
  capture->ptyOutput.append(
      reinterpret_cast<const char *>(data), static_cast<qsizetype>(length));
}

static void captureClipboardWrite(
    GhosttyTerminal, void *userdata, const GhosttyClipboardWrite *write) {
  auto *capture = static_cast<ClipboardCapture *>(userdata);
  ++capture->writeCount;
  capture->writtenMime.clear();
  capture->writtenData.clear();
  if (write->contents_len > 0) {
    capture->writtenMime = QByteArray(
        reinterpret_cast<const char *>(write->contents[0].mime.ptr),
        static_cast<qsizetype>(write->contents[0].mime.len));
    capture->writtenData = QByteArray(
        reinterpret_cast<const char *>(write->contents[0].data.ptr),
        static_cast<qsizetype>(write->contents[0].data.len));
  }
  GhosttyClipboardWriteReply reply =
      GHOSTTY_INIT_SIZED(GhosttyClipboardWriteReply);
  reply.result = GHOSTTY_CLIPBOARD_WRITE_RESULT_SUCCESS;
  write->reply(write, &reply);
}

static void captureClipboardRead(
    GhosttyTerminal, void *userdata, const GhosttyClipboardRead *read) {
  auto *capture = static_cast<ClipboardCapture *>(userdata);
  ++capture->readCount;
  capture->readLocation = read->location;

  static constexpr char mime[] = "text/plain";
  static constexpr char data[] = "synthetic clipboard";
  GhosttyClipboardContent content = {};
  content.mime.ptr = reinterpret_cast<const uint8_t *>(mime);
  content.mime.len = sizeof(mime) - 1;
  content.data.ptr = reinterpret_cast<const uint8_t *>(data);
  content.data.len = sizeof(data) - 1;

  GhosttyClipboardReadReply reply =
      GHOSTTY_INIT_SIZED(GhosttyClipboardReadReply);
  reply.result = GHOSTTY_CLIPBOARD_READ_RESULT_SUCCESS;
  reply.contents = &content;
  reply.contents_len = 1;
  read->reply(read, &reply);
}

static bool testClipboardCallbacks() {
  ClipboardCapture capture;
  GhosttyTerminal terminal = nullptr;
  if (ghostty_terminal_new(nullptr, &terminal, 80, 24) != GHOSTTY_SUCCESS)
    return false;
  const auto setCallback = [terminal](
                               GhosttyTerminalOption option,
                               const void *callback) {
    return ghostty_terminal_set(terminal, option, callback) == GHOSTTY_SUCCESS;
  };
  const GhosttyTerminalClipboardWriteFn writeCallback =
      &captureClipboardWrite;
  const GhosttyTerminalClipboardReadFn readCallback = &captureClipboardRead;
  const GhosttyTerminalWritePtyFn ptyCallback = &capturePtyOutput;
  if (ghostty_terminal_set(
          terminal, GHOSTTY_TERMINAL_OPT_USERDATA, &capture) != GHOSTTY_SUCCESS
      || !setCallback(GHOSTTY_TERMINAL_OPT_WRITE_PTY,
          reinterpret_cast<const void *>(ptyCallback))
      || !setCallback(GHOSTTY_TERMINAL_OPT_CLIPBOARD_WRITE,
          reinterpret_cast<const void *>(writeCallback))
      || !setCallback(GHOSTTY_TERMINAL_OPT_CLIPBOARD_READ,
          reinterpret_cast<const void *>(readCallback))) {
    ghostty_terminal_free(terminal);
    return false;
  }

  const QByteArray osc52Write(
      "\x1b]52;c;c2VjcmV0\x1b\\");
  ghostty_terminal_vt_write(
      terminal, reinterpret_cast<const uint8_t *>(osc52Write.constData()),
      static_cast<size_t>(osc52Write.size()));
  if (capture.writeCount != 1
      || capture.writtenMime != QByteArrayLiteral("text/plain")
      || capture.writtenData != QByteArrayLiteral("secret")) {
    ghostty_terminal_free(terminal);
    return false;
  }

  capture.ptyOutput.clear();
  const QByteArray osc52Read("\x1b]52;c;?\x1b\\");
  ghostty_terminal_vt_write(
      terminal, reinterpret_cast<const uint8_t *>(osc52Read.constData()),
      static_cast<size_t>(osc52Read.size()));
  if (capture.readCount != 1
      || capture.readLocation != GHOSTTY_CLIPBOARD_LOCATION_STANDARD
      || !capture.ptyOutput.contains("c3ludGhldGljIGNsaXBib2FyZA==")) {
    ghostty_terminal_free(terminal);
    return false;
  }

  capture.ptyOutput.clear();
  const QByteArray kittyWrite(
      "\x1b]5522;type=write:id=c1\x1b\\"
      "\x1b]5522;type=wdata:mime=dGV4dC9wbGFpbg==;a2l0dHktd3JpdGU=\x1b\\"
      "\x1b]5522;type=wdata\x1b\\");
  ghostty_terminal_vt_write(
      terminal, reinterpret_cast<const uint8_t *>(kittyWrite.constData()),
      static_cast<size_t>(kittyWrite.size()));
  const bool kittyWritePassed =
      capture.writeCount == 2
      && capture.writtenMime == QByteArrayLiteral("text/plain")
      && capture.writtenData == QByteArrayLiteral("kitty-write")
      && capture.ptyOutput.contains("status=DONE:id=c1");

  capture.ptyOutput.clear();
  const QByteArray kittyRead(
      "\x1b]5522;type=read:id=r1;dGV4dC9wbGFpbg==\x1b\\");
  ghostty_terminal_vt_write(
      terminal, reinterpret_cast<const uint8_t *>(kittyRead.constData()),
      static_cast<size_t>(kittyRead.size()));
  const bool kittyReadPassed =
      capture.readCount == 2
      && capture.ptyOutput.contains("status=OK:id=r1")
      && capture.ptyOutput.contains("c3ludGhldGljIGNsaXBib2FyZA==");

  ghostty_terminal_free(terminal);
  return kittyWritePassed && kittyReadPassed;
}

class InputCapture : public QObject {
  Q_OBJECT

public:
  QByteArray bytes;
  int ptyFd = -1;
  bool writeFailed = false;

public slots:
  void append(const QByteArray &value) {
    bytes.append(value);
    if (ptyFd < 0)
      return;

    qsizetype offset = 0;
    while (offset < value.size()) {
      const ssize_t written = ::write(ptyFd, value.constData() + offset,
          static_cast<size_t>(value.size() - offset));
      if (written > 0) {
        offset += static_cast<qsizetype>(written);
      } else if (written < 0 && errno == EINTR) {
        continue;
      } else {
        writeFailed = true;
        return;
      }
    }
  }
};

static QJsonObject requestRuntime(
    const QString &socketPath, const QJsonObject &request) {
  QLocalSocket socket;
  socket.connectToServer(socketPath);
  if (!socket.waitForConnected(3000))
    return {};

  QByteArray frame = QJsonDocument(request).toJson(QJsonDocument::Compact);
  frame.append('\n');
  if (socket.write(frame) != frame.size()
      || !socket.waitForBytesWritten(3000)) {
    return {};
  }

  QByteArray response;
  while (!response.contains('\n')) {
    if (!socket.waitForReadyRead(3000))
      return {};
    response.append(socket.readAll());
  }
  const qsizetype newline = response.indexOf('\n');
  return QJsonDocument::fromJson(response.left(newline)).object();
}

class TestPty {
public:
  ~TestPty() {
    if (masterFd_ >= 0)
      close(masterFd_);
    if (childPid_ > 0) {
      int status = 0;
      if (waitpid(childPid_, &status, WNOHANG) == 0) {
        kill(childPid_, SIGTERM);
        waitpid(childPid_, &status, 0);
      }
    }
  }

  bool start() {
    masterFd_ = posix_openpt(O_RDWR | O_NOCTTY);
    if (masterFd_ < 0 || grantpt(masterFd_) != 0
        || unlockpt(masterFd_) != 0) {
      return false;
    }

    char slaveName[128] = {};
    if (ptsname_r(masterFd_, slaveName, sizeof(slaveName)) != 0)
      return false;

    childPid_ = fork();
    if (childPid_ < 0)
      return false;
    if (childPid_ == 0) {
      close(masterFd_);
      if (setsid() < 0)
        _exit(126);
      const int slaveFd = open(slaveName, O_RDWR);
      if (slaveFd < 0 || ioctl(slaveFd, TIOCSCTTY, 0) != 0)
        _exit(126);
      struct winsize size = {};
      size.ws_col = 60;
      size.ws_row = 20;
      ioctl(slaveFd, TIOCSWINSZ, &size);
      for (int target = STDIN_FILENO; target <= STDERR_FILENO; ++target) {
        if (dup2(slaveFd, target) < 0)
          _exit(126);
      }
      if (slaveFd > STDERR_FILENO)
        close(slaveFd);
      execl("/bin/sh", "sh", "-c",
          "IFS= read -r line; printf 'received:%s\\r\\n' \"$line\"",
          static_cast<char *>(nullptr));
      _exit(127);
    }

    const int flags = fcntl(masterFd_, F_GETFL);
    if (flags < 0 || fcntl(masterFd_, F_SETFL, flags | O_NONBLOCK) < 0)
      return false;
    return true;
  }

  int inputFd() const {
    return masterFd_;
  }

  bool readUntil(const QByteArray &expected, QByteArray *output) {
    QElapsedTimer elapsed;
    elapsed.start();
    while (elapsed.elapsed() < 5000) {
      pollfd descriptor = {masterFd_, POLLIN | POLLHUP, 0};
      const int ready = poll(&descriptor, 1, 100);
      if (ready < 0 && errno != EINTR)
        return false;
      if (ready > 0 && (descriptor.revents & (POLLIN | POLLHUP))) {
        char buffer[4096];
        for (;;) {
          const ssize_t count = read(masterFd_, buffer, sizeof(buffer));
          if (count > 0) {
            output->append(buffer, static_cast<qsizetype>(count));
            if (output->contains(expected))
              return true;
          } else if (count < 0 && errno == EINTR) {
            continue;
          } else if (count < 0
              && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EIO)) {
            break;
          } else if (count == 0) {
            return output->contains(expected);
          } else {
            return false;
          }
        }
      }
    }
    return false;
  }

  bool waitForExit() {
    QElapsedTimer elapsed;
    elapsed.start();
    while (elapsed.elapsed() < 2000) {
      int status = 0;
      const pid_t result = waitpid(childPid_, &status, WNOHANG);
      if (result == childPid_) {
        childPid_ = -1;
        return WIFEXITED(status) && WEXITSTATUS(status) == 0;
      }
      if (result < 0 && errno != EINTR)
        return false;
      poll(nullptr, 0, 10);
    }
    return false;
  }

private:
  int masterFd_ = -1;
  pid_t childPid_ = -1;
};

int main(int argc, char **argv) {
  QGuiApplication app(argc, argv);
  if (argc != 3) {
    std::fprintf(stderr,
        "Expected the QML import directory and session runtime path\n");
    return 2;
  }

  QQmlEngine engine;
  engine.addImportPath(QString::fromLocal8Bit(argv[1]));
  QQmlComponent component(&engine);
  component.setData(
      "import QtQuick\n"
      "import MyQuickshell.GhosttyTerminal 1.0\n"
      "GhosttyTerminal { objectName: \"terminal\"; width: 640; height: 320 }\n",
      QUrl(QStringLiteral("inmemory:ghostty-smoke.qml")));
  if (component.isLoading()) {
    QEventLoop loop;
    QObject::connect(&component, &QQmlComponent::statusChanged, &loop,
        [&component, &loop] {
          if (!component.isLoading())
            loop.quit();
        });
    QTimer::singleShot(10000, &loop, &QEventLoop::quit);
    loop.exec();
  }
  if (component.isError()) {
    std::fprintf(stderr, "QML component compilation failed: %s\n",
        qPrintable(component.errorString()));
    return 1;
  }

  QObject *terminal = component.create();
  if (terminal == nullptr) {
    std::fprintf(stderr,
        "QML component creation failed (status=%d): %s\n",
        static_cast<int>(component.status()),
        qPrintable(component.errorString()));
    return 1;
  }

  const auto fail = [terminal](const QString &message) {
    std::fprintf(stderr, "%s\n", qPrintable(message));
    delete terminal;
    return 1;
  };

  auto *terminalItem = qobject_cast<QQuickItem *>(terminal);
  if (terminalItem == nullptr)
    return fail(QStringLiteral("QML GhosttyTerminal is not a Qt Quick item"));
  if (!testClipboardCallbacks()) {
    return fail(QStringLiteral("libghostty-vt clipboard callback integration test failed"));
  }
  if (!terminal->property("ready").toBool())
    return fail(QStringLiteral("QML GhosttyTerminal did not initialize"));
  if (!terminal->property("kittyGraphicsSupported").toBool())
    return fail(QStringLiteral("Pinned libghostty-vt build lacks Kitty graphics support"));
  if (!terminal->property("error").toString().isEmpty())
    return fail(terminal->property("error").toString());

  QQuickWindow window;
  window.setGeometry(0, 0, 640, 320);
  window.setColor(QColor(16, 16, 16));
  terminalItem->setParentItem(window.contentItem());
  window.show();
  terminalItem->forceActiveFocus(Qt::OtherFocusReason);
  app.processEvents();

  const int initialColumns = terminal->property("columns").toInt();
  const int initialRows = terminal->property("rows").toInt();
  terminalItem->setWidth(320);
  terminalItem->setHeight(160);
  app.processEvents();
  if (terminal->property("columns").toInt() >= initialColumns
      || terminal->property("rows").toInt() >= initialRows) {
    return fail(QStringLiteral("Terminal grid did not follow Qt Quick geometry"));
  }
  terminalItem->setWidth(640);
  terminalItem->setHeight(320);
  app.processEvents();

  InputCapture inputCapture;
  if (!QObject::connect(terminal, SIGNAL(inputBytes(QByteArray)),
          &inputCapture, SLOT(append(QByteArray)))) {
    return fail(QStringLiteral("Could not observe terminal keyboard input"));
  }

  bool wrote = false;
  const bool invokedFirstWrite = QMetaObject::invokeMethod(
      terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
      Q_ARG(QByteArray, QByteArray("Hello, \x1b[1;")));
  if (!invokedFirstWrite || !wrote)
    return fail(QStringLiteral("QML could not feed the first VT stream chunk"));

  const bool invokedSecondWrite = QMetaObject::invokeMethod(
      terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
      Q_ARG(QByteArray, QByteArray("32mworld\x1b[0m!")));
  if (!invokedSecondWrite || !wrote)
    return fail(QStringLiteral("QML could not complete a split VT sequence"));

  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, QByteArray("\xe2\x82", 2))) || !wrote) {
    return fail(QStringLiteral("QML could not feed a partial UTF-8 character"));
  }
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, QByteArray("\xac", 1))) || !wrote) {
    return fail(QStringLiteral("QML could not complete a split UTF-8 character"));
  }

  const QString screenText = terminal->property("screenText").toString();
  if (!screenText.contains(QStringLiteral("Hello, world!€")))
    return fail(QStringLiteral("Ghostty screen formatter returned unexpected text: ")
                + screenText);
  if (terminal->property("cursorColumn").toInt() != 14)
    return fail(QStringLiteral("Ghostty render state returned an unexpected cursor column"));
  if (!terminal->property("cursorVisible").toBool())
    return fail(QStringLiteral("Ghostty terminal cursor should be visible by default"));

  QFont cursorFont(terminal->property("fontFamily").toString());
  cursorFont.setStyleHint(QFont::Monospace);
  cursorFont.setFixedPitch(true);
  cursorFont.setPixelSize(terminal->property("fontPixelSize").toInt());
  const QFontMetricsF cursorMetrics(cursorFont);
  const QImage cursorVisibleFrame = window.grabWindow();
  terminal->setProperty("cursorVisible", false);
  app.processEvents();
  const QImage cursorHiddenFrame = window.grabWindow();
  const int cursorLeft = static_cast<int>(std::floor(
      terminal->property("cursorColumn").toInt()
      * cursorMetrics.horizontalAdvance(QLatin1Char('M'))));
  const int cursorTop = static_cast<int>(std::floor(
      terminal->property("cursorRow").toInt() * cursorMetrics.height()));
  const int cursorRight = std::min(cursorHiddenFrame.width(),
      cursorLeft + static_cast<int>(std::ceil(
          cursorMetrics.horizontalAdvance(QLatin1Char('M')))));
  const int cursorBottom = std::min(cursorHiddenFrame.height(),
      cursorTop + static_cast<int>(std::ceil(cursorMetrics.height())));
  bool cursorCellChanged = false;
  for (int y = cursorTop; y < cursorBottom && !cursorCellChanged; ++y) {
    for (int x = cursorLeft; x < cursorRight; ++x) {
      if (cursorVisibleFrame.pixelColor(x, y)
          != cursorHiddenFrame.pixelColor(x, y)) {
        cursorCellChanged = true;
        break;
      }
    }
  }
  if (!cursorCellChanged)
    return fail(QStringLiteral("Ghostty cursor visibility override did not hide the cursor"));
  terminal->setProperty("cursorVisible", true);
  app.processEvents();

  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, QByteArray("\x1b[5n", 4))) || !wrote) {
    return fail(QStringLiteral("Could not test Ghostty terminal status replies"));
  }
  if (inputCapture.bytes != QByteArray("\x1b[0n", 4))
    return fail(QStringLiteral("Ghostty terminal did not return status replies to its PTY host"));
  inputCapture.bytes.clear();

  bool resized = true;
  const bool invokedInvalidResize = QMetaObject::invokeMethod(
      terminal, "resize", Qt::DirectConnection, Q_RETURN_ARG(bool, resized),
      Q_ARG(int, 0), Q_ARG(int, 20));
  if (!invokedInvalidResize || resized
      || terminal->property("error").toString().isEmpty()) {
    return fail(QStringLiteral("Ghostty terminal did not reject invalid dimensions"));
  }

  resized = false;
  const bool invokedResize = QMetaObject::invokeMethod(
      terminal, "resize", Qt::DirectConnection, Q_RETURN_ARG(bool, resized),
      Q_ARG(int, 60), Q_ARG(int, 20));
  if (!invokedResize || !resized)
    return fail(QStringLiteral("QML could not resize the Ghostty terminal"));
  if (!terminal->property("error").toString().isEmpty())
    return fail(QStringLiteral("Ghostty terminal did not clear the recovered resize error"));
  if (terminal->property("columns").toInt() != 60
      || terminal->property("rows").toInt() != 20) {
    return fail(QStringLiteral("Ghostty terminal dimensions did not update"));
  }
  if (!terminal->property("screenText").toString().contains(
          QStringLiteral("Hello, world!€"))) {
    return fail(QStringLiteral("Ghostty terminal lost its screen while resizing"));
  }

  QKeyEvent characterPress(
      QEvent::KeyPress, Qt::Key_A, Qt::NoModifier, QStringLiteral("a"));
  QCoreApplication::sendEvent(terminalItem, &characterPress);
  if (!characterPress.isAccepted() || inputCapture.bytes != QByteArray("a"))
    return fail(QStringLiteral("Ghostty key encoder did not forward character input"));

  QKeyEvent arrowPress(QEvent::KeyPress, Qt::Key_Up, Qt::NoModifier);
  QCoreApplication::sendEvent(terminalItem, &arrowPress);
  if (!arrowPress.isAccepted()
      || inputCapture.bytes != QByteArray("a\x1b[A", 4)) {
    return fail(QStringLiteral("Ghostty key encoder did not encode cursor keys"));
  }
  QWheelEvent wheelPress(
      QPointF(100, 100), QPointF(100, 100),
      QPoint(), QPoint(0, 120),
      Qt::NoButton, Qt::NoModifier, Qt::ScrollUpdate, false);
  QCoreApplication::sendEvent(terminalItem, &wheelPress);
  if (!wheelPress.isAccepted())
    return fail(QStringLiteral("Ghostty terminal did not accept wheel scrolling"));

  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, QByteArray("\x1b[>5u"))) || !wrote) {
    return fail(QStringLiteral("Could not enable Kitty keyboard protocol mode"));
  }
  inputCapture.bytes.clear();
  QKeyEvent kittyTabPress(
      QEvent::KeyPress, Qt::Key_Backtab, Qt::ShiftModifier, QString());
  QCoreApplication::sendEvent(terminalItem, &kittyTabPress);
  if (!kittyTabPress.isAccepted()
      || inputCapture.bytes != QByteArray("\x1b[9;2u", 6)) {
    return fail(QStringLiteral("Ghostty key encoder did not follow Kitty keyboard mode"));
  }

  TestPty pty;
  if (!pty.start())
    return fail(QStringLiteral("Could not start the test PTY process"));
  inputCapture.bytes.clear();
  inputCapture.ptyFd = pty.inputFd();
  inputCapture.writeFailed = false;

  const QList<QPair<int, QString>> testText = {
      {Qt::Key_H, QStringLiteral("h")},
      {Qt::Key_E, QStringLiteral("e")},
      {Qt::Key_L, QStringLiteral("l")},
      {Qt::Key_L, QStringLiteral("l")},
      {Qt::Key_O, QStringLiteral("o")},
  };
  for (const auto &[key, text] : testText) {
    QKeyEvent event(QEvent::KeyPress, key, Qt::NoModifier, text);
    QCoreApplication::sendEvent(terminalItem, &event);
    if (!event.isAccepted())
      return fail(QStringLiteral("Ghostty terminal rejected PTY test input"));
  }
  QKeyEvent enterPress(
      QEvent::KeyPress, Qt::Key_Return, Qt::NoModifier, QStringLiteral("\r"));
  QCoreApplication::sendEvent(terminalItem, &enterPress);
  if (!enterPress.isAccepted() || inputCapture.writeFailed)
    return fail(QStringLiteral("Could not send keyboard input to the test PTY"));

  QByteArray ptyOutput;
  if (!pty.readUntil(QByteArrayLiteral("received:hello"), &ptyOutput))
    return fail(QStringLiteral("PTY command did not receive and echo terminal input"));
  if (!pty.waitForExit())
    return fail(QStringLiteral("PTY test command did not exit successfully"));
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, ptyOutput)) || !wrote) {
    return fail(QStringLiteral("Could not feed PTY output into Ghostty"));
  }
  if (!terminal->property("screenText").toString().contains(
          QStringLiteral("received:hello"))) {
    return fail(QStringLiteral("Ghostty terminal did not render PTY command output"));
  }

  const QByteArray kittyImage(
      "\x1b_Ga=T,f=32,s=1,v=1,i=7,c=1,r=1,q=2;/wAA/w==\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyImage)) || !wrote) {
    return fail(QStringLiteral("Ghostty could not parse Kitty graphics input"));
  }

  app.processEvents();
  const QImage rendered = window.grabWindow();
  if (rendered.isNull())
    return fail(QStringLiteral("Qt Quick could not capture the Ghostty terminal surface"));
  int brightPixels = 0;
  for (int y = 0; y < rendered.height(); ++y) {
    for (int x = 0; x < rendered.width(); ++x) {
      if (qGray(rendered.pixel(x, y)) > 96)
        ++brightPixels;
    }
  }
  if (brightPixels < 10)
    return fail(QStringLiteral("Ghostty terminal surface did not paint its text"));
  int redPixels = 0;
  for (int y = 0; y < rendered.height(); ++y) {
    for (int x = 0; x < rendered.width(); ++x) {
      const QColor pixel = rendered.pixelColor(x, y);
      if (pixel.red() > 200 && pixel.green() < 60 && pixel.blue() < 60)
        ++redPixels;
    }
  }
  if (redPixels == 0)
    return fail(QStringLiteral("Ghostty parsed Kitty graphics but did not render the image"));

  const QByteArray kittyCompressedImage(
      "\x1b[2;2H"
      "\x1b_Ga=T,f=24,o=z,s=1,v=1,i=8,c=1,r=1,q=2;"
      "eJxj+M8AAAIBAQA=\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyCompressedImage)) || !wrote) {
    return fail(QStringLiteral("Ghostty could not parse zlib-compressed Kitty graphics"));
  }

  app.processEvents();
  const QImage compressedRendered = window.grabWindow();
  int greenPixels = 0;
  for (int y = 0; y < compressedRendered.height(); ++y) {
    for (int x = 0; x < compressedRendered.width(); ++x) {
      const QColor pixel = compressedRendered.pixelColor(x, y);
      if (pixel.green() > 200 && pixel.red() < 60 && pixel.blue() < 60)
        ++greenPixels;
    }
  }
  if (greenPixels == 0)
    return fail(QStringLiteral("Ghostty parsed zlib-compressed Kitty graphics but did not render it"));

  const QByteArray kittyPngImage(
      "\x1b[3;2H"
      "\x1b_Ga=T,f=100,s=1,v=1,i=9,c=1,r=1,q=2;"
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGNgYPj/HwADAgH/5ncLrgAAAABJRU5ErkJggg=="
      "\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyPngImage)) || !wrote) {
    return fail(QStringLiteral("Ghostty could not parse PNG-formatted Kitty graphics"));
  }

  app.processEvents();
  const QImage pngRendered = window.grabWindow();
  int bluePixels = 0;
  for (int y = 0; y < pngRendered.height(); ++y) {
    for (int x = 0; x < pngRendered.width(); ++x) {
      const QColor pixel = pngRendered.pixelColor(x, y);
      if (pixel.blue() > 200 && pixel.red() < 60 && pixel.green() < 60)
        ++bluePixels;
    }
  }
  if (bluePixels == 0)
    return fail(QStringLiteral("Ghostty parsed PNG-formatted Kitty graphics but did not render it"));

  QTemporaryDir kittyFileDirectory;
  if (!kittyFileDirectory.isValid())
    return fail(QStringLiteral("Could not create Kitty image test directory"));
  QImage fileImage(2, 2, QImage::Format_RGBA8888);
  fileImage.fill(QColor(255, 255, 0));
  QFile fileImagePath(
      kittyFileDirectory.filePath(QStringLiteral("file-image.png")));
  if (!fileImagePath.open(QIODevice::WriteOnly)
      || !fileImage.save(&fileImagePath, "PNG")) {
    return fail(QStringLiteral("Could not create Kitty file-medium test image"));
  }
  fileImagePath.close();
  QByteArray kittyFileImage(
      "\x1b[5;2H"
      "\x1b_Ga=T,t=f,f=100,i=11,c=1,r=1,q=2;");
  kittyFileImage.append(fileImagePath.fileName().toUtf8().toBase64());
  kittyFileImage.append("\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyFileImage)) || !wrote) {
    return fail(QStringLiteral("Ghostty could not load a Kitty file-medium image"));
  }

  app.processEvents();
  const QImage fileRendered = window.grabWindow();
  int yellowPixels = 0;
  for (int y = 0; y < fileRendered.height(); ++y) {
    for (int x = 0; x < fileRendered.width(); ++x) {
      const QColor pixel = fileRendered.pixelColor(x, y);
      if (pixel.red() > 200 && pixel.green() > 200 && pixel.blue() < 60)
        ++yellowPixels;
    }
  }
  if (yellowPixels == 0)
    return fail(QStringLiteral("Ghostty did not decode and render a Kitty file-medium PNG"));

  const QByteArray kittyAnimatedImage(
      "\x1b[4;2H"
      "\x1b_Ga=T,f=32,i=10,s=1,v=1,c=1,r=1;/wAA/w==\x1b\\"
      "\x1b_Ga=f,f=32,i=10,s=1,v=1,z=500;//8A/w==\x1b\\"
      "\x1b_Ga=a,i=10,r=1,z=200\x1b\\"
      "\x1b_Ga=a,i=10,s=3\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyAnimatedImage)) || !wrote) {
    return fail(QStringLiteral("Ghostty could not start Kitty image animation"));
  }

  bool sawAnimatedFrame = false;
  QElapsedTimer animationWait;
  animationWait.start();
  while (animationWait.elapsed() < 1500 && !sawAnimatedFrame) {
    app.processEvents();
    const QImage animationRendered = window.grabWindow();
    for (int y = 0; y < animationRendered.height() && !sawAnimatedFrame; ++y) {
      for (int x = 0; x < animationRendered.width(); ++x) {
        const QColor pixel = animationRendered.pixelColor(x, y);
        if (pixel.red() > 200 && pixel.green() > 200 && pixel.blue() < 60) {
          sawAnimatedFrame = true;
          break;
        }
      }
    }
    if (!sawAnimatedFrame)
      QThread::msleep(2);
  }
  if (!sawAnimatedFrame)
    return fail(QStringLiteral("Ghostty did not advance to the animated Kitty frame"));

  QFont placementFont(terminal->property("fontFamily").toString());
  placementFont.setStyleHint(QFont::Monospace);
  placementFont.setFixedPitch(true);
  placementFont.setPixelSize(terminal->property("fontPixelSize").toInt());
  const QFontMetricsF placementMetrics(placementFont);
  const qreal cellWidth = placementMetrics.horizontalAdvance(QLatin1Char('M'));
  const qreal cellHeight = placementMetrics.height();
  constexpr int placementColumns = 50;
  constexpr int imageWidth = 500;
  const int imageHeight = std::max(1, static_cast<int>(std::floor(
      imageWidth * cellHeight / (placementColumns * cellWidth))));
  QTemporaryDir placementDirectory;
  if (!placementDirectory.isValid())
    return fail(QStringLiteral("Could not create Kitty placement test directory"));
  QImage wideImage(imageWidth, imageHeight, QImage::Format_RGBA8888);
  wideImage.fill(QColor(0, 255, 255));
  QFile wideImageFile(
      placementDirectory.filePath(QStringLiteral("wide-image.png")));
  if (!wideImageFile.open(QIODevice::WriteOnly)
      || !wideImage.save(&wideImageFile, "PNG")) {
    return fail(QStringLiteral("Could not create Kitty placement test image"));
  }
  wideImageFile.close();
  QByteArray kittyGeometryImage(
      "\x1b_Ga=d,d=A\x1b\\"
      "\x1b[2J\x1b[?25l\x1b[10;10H"
      "\x1b_Ga=T,t=f,f=100,i=30,c=50,r=1,q=2;");
  kittyGeometryImage.append(wideImageFile.fileName().toUtf8().toBase64());
  kittyGeometryImage.append("\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyGeometryImage)) || !wrote) {
    return fail(QStringLiteral("Could not write a wide Kitty placement"));
  }

  app.processEvents();
  const QImage geometryRendered = window.grabWindow();
  int imageLeft = geometryRendered.width();
  int imageRight = -1;
  for (int y = 0; y < geometryRendered.height(); ++y) {
    for (int x = 0; x < geometryRendered.width(); ++x) {
      const QColor pixel = geometryRendered.pixelColor(x, y);
      if (pixel.green() > 200 && pixel.blue() > 200 && pixel.red() < 60) {
        imageLeft = std::min(imageLeft, x);
        imageRight = std::max(imageRight, x);
      }
    }
  }
  const qreal devicePixelRatio = window.devicePixelRatio();
  const qreal expectedImageLeft = 9 * cellWidth * devicePixelRatio;
  const qreal expectedImageRight =
      expectedImageLeft + placementColumns * cellWidth * devicePixelRatio;
  if (imageRight < imageLeft
      || std::abs(imageLeft - expectedImageLeft) > 2
      || std::abs(imageRight + 1 - expectedImageRight) > 2) {
    return fail(QStringLiteral(
        "Kitty image placement drifted: actual=%1..%2 expected=%3..%4")
        .arg(imageLeft).arg(imageRight)
        .arg(expectedImageLeft, 0, 'f', 2)
        .arg(expectedImageRight, 0, 'f', 2));
  }

  const char32_t placeholderCodepoints[] = {0x10EEEE, 0x0305, 0x030D};
  QByteArray kittyPlaceholderTest(
      "\x1b_Ga=d,d=A\x1b\\"
      "\x1b[2J\x1b[?25l\x1b[15;1H\x1b[38;2;255;0;255m");
  kittyPlaceholderTest.append(
      QString::fromUcs4(placeholderCodepoints, 3).toUtf8());
  kittyPlaceholderTest.append("\x1b[0m");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, kittyPlaceholderTest)) || !wrote) {
    return fail(QStringLiteral("Could not write a Kitty image placeholder"));
  }
  if (!terminal->property("screenText").toString().contains(
          QString::fromUcs4(placeholderCodepoints, 1))) {
    return fail(QStringLiteral("Ghostty did not preserve the Kitty placeholder cell"));
  }

  app.processEvents();
  const QImage placeholderRendered = window.grabWindow();
  int placeholderGlyphPixels = 0;
  for (int y = 0; y < placeholderRendered.height(); ++y) {
    for (int x = 0; x < placeholderRendered.width(); ++x) {
      const QColor pixel = placeholderRendered.pixelColor(x, y);
      if (pixel.red() > 180 && pixel.green() < 100 && pixel.blue() > 180)
        ++placeholderGlyphPixels;
    }
  }
  if (placeholderGlyphPixels != 0) {
    return fail(QStringLiteral(
        "Kitty Unicode image placeholders were drawn as terminal glyphs"));
  }

  QTemporaryDir imageCacheDirectory;
  if (!imageCacheDirectory.isValid())
    return fail(QStringLiteral("Could not create Kitty image cache test directory"));
  QImage cachedRedImage(1300, 1200, QImage::Format_RGBA8888);
  cachedRedImage.fill(QColor(255, 0, 0));
  QImage cachedGreenImage(1300, 1200, QImage::Format_RGBA8888);
  cachedGreenImage.fill(QColor(0, 255, 0));
  QFile cachedRedPath(
      imageCacheDirectory.filePath(QStringLiteral("cached-red.png")));
  QFile cachedGreenPath(
      imageCacheDirectory.filePath(QStringLiteral("cached-green.png")));
  if (!cachedRedPath.open(QIODevice::WriteOnly)
      || !cachedRedImage.save(&cachedRedPath, "PNG")) {
    return fail(QStringLiteral("Could not create cached-red Kitty image"));
  }
  cachedRedPath.close();
  if (!cachedGreenPath.open(QIODevice::WriteOnly)
      || !cachedGreenImage.save(&cachedGreenPath, "PNG")) {
    return fail(QStringLiteral("Could not create cached-green Kitty image"));
  }
  cachedGreenPath.close();

  QByteArray cacheImageCommand(
      "\x1b[2J\x1b[1;1H"
      "\x1b_Ga=T,t=f,f=100,i=40,c=20,r=10,q=2;");
  cacheImageCommand.append(cachedRedPath.fileName().toUtf8().toBase64());
  cacheImageCommand.append("\x1b\\");
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, cacheImageCommand)) || !wrote) {
    return fail(QStringLiteral("Could not load first Kitty image cache entry"));
  }
  app.processEvents();
  const auto hasSolidRed = [](const QImage &candidate) {
    for (int y = 0; y < candidate.height(); ++y) {
      for (int x = 0; x < candidate.width(); ++x) {
        const QColor pixel = candidate.pixelColor(x, y);
        if (pixel.red() > 200 && pixel.green() < 60 && pixel.blue() < 60)
          return true;
      }
    }
    return false;
  };
  if (!hasSolidRed(window.grabWindow()))
    return fail(QStringLiteral("First Kitty image cache entry did not render"));
  cacheImageCommand = QByteArray("\x1b_Ga=d,d=i,i=40,q=2\x1b\\\x1b[1;1H"
      "\x1b_Ga=T,t=f,f=100,i=41,c=20,r=10,q=2;");
  cacheImageCommand.append(cachedGreenPath.fileName().toUtf8().toBase64());
  cacheImageCommand.append("\x1b\\\x1b[1;1H"
      "\x1b_Ga=d,d=i,i=41,q=2\x1b\\\x1b[1;1H"
      "\x1b_Ga=p,i=40,c=20,r=10\x1b\\");
  inputCapture.bytes.clear();
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, cacheImageCommand)) || !wrote) {
    return fail(QStringLiteral("Could not revisit a cached Kitty image"));
  }
  app.processEvents();
  const QImage revisitedImage = window.grabWindow();
  if (!hasSolidRed(revisitedImage)) {
    return fail(QStringLiteral(
        "A previously viewed Kitty image disappeared (reply=%1)")
        .arg(QString::fromLatin1(inputCapture.bytes.toHex())));
  }

  QTemporaryDir runtimeDirectory;
  if (!runtimeDirectory.isValid())
    return fail(QStringLiteral("Could not create temporary runtime directory"));
  const QString runtimeSocketPath =
      runtimeDirectory.filePath(QStringLiteral("terminal.sock"));
  QProcess runtime;
  runtime.start(QStringLiteral("python3"), {
      QStringLiteral("-u"),
      QString::fromLocal8Bit(argv[2]),
      QStringLiteral("--socket"),
      runtimeSocketPath,
      QStringLiteral("serve"),
  });
  const auto stopRuntime = [&runtime] {
    if (runtime.state() == QProcess::NotRunning)
      return;
    runtime.terminate();
    if (!runtime.waitForFinished(3000)) {
      runtime.kill();
      runtime.waitForFinished(3000);
    }
  };
  const auto runtimeFail = [&fail, &stopRuntime](const QString &message) {
    stopRuntime();
    return fail(message);
  };
  if (!runtime.waitForStarted(3000))
    return runtimeFail(QStringLiteral("Could not start the terminal session runtime"));
  if (!runtime.waitForReadyRead(5000)
      || !runtime.readAllStandardOutput().contains("listening on")) {
    return runtimeFail(QStringLiteral("Terminal session runtime did not become ready"));
  }

  const QString runtimeCommand = QStringLiteral(
      "stty -echo -icanon min 1 time 0; "
      "printf 'RUNTIME_READY\\r\\n'; printf '\\033[5n'; "
      "reply=$(dd bs=1 count=4 2>/dev/null); "
      "printf 'RUNTIME_REPLY_LEN:%s\\r\\n' \"${#reply}\"; "
      "IFS= read -r line; printf 'RUNTIME_GOT:%s\\r\\n' \"$line\"; "
      "stty size; sleep 5");
  const auto waitForScreenText = [terminal](
                                     const QString &text, int timeoutMs) {
    QElapsedTimer timer;
    timer.start();
    while (timer.elapsed() < timeoutMs) {
      QCoreApplication::processEvents(QEventLoop::AllEvents, 25);
      if (terminal->property("screenText").toString().contains(text))
        return true;
      if (!terminal->property("sessionError").toString().isEmpty())
        return false;
      QThread::msleep(2);
    }
    return false;
  };
  const QStringList runtimeCommandList = {
      QStringLiteral("/bin/sh"),
      QStringLiteral("-c"),
      runtimeCommand,
  };
  bool createStarted = false;
  if (!QMetaObject::invokeMethod(terminal, "createSession",
          Qt::DirectConnection, Q_RETURN_ARG(bool, createStarted),
          Q_ARG(QString, runtimeSocketPath),
          Q_ARG(QString, QStringLiteral("ghostty-runtime-test")),
          Q_ARG(QString, QDir::currentPath()),
          Q_ARG(QStringList, runtimeCommandList))
      || !createStarted) {
    return runtimeFail(QStringLiteral("Ghostty renderer could not create a runtime session"));
  }
  if (!waitForScreenText(QStringLiteral("RUNTIME_READY"), 3000)
      || !terminal->property("sessionAttached").toBool()) {
    return runtimeFail(QStringLiteral("Ghostty did not render attached session output: ")
        + terminal->property("sessionError").toString());
  }
  const QString runtimeSessionId = terminal->property("sessionId").toString();
  if (runtimeSessionId.isEmpty())
    return runtimeFail(QStringLiteral("Ghostty runtime client did not expose its session ID"));

  QProcess runtimeList;
  runtimeList.start(QStringLiteral("python3"), {
      QString::fromLocal8Bit(argv[2]),
      QStringLiteral("--socket"),
      runtimeSocketPath,
      QStringLiteral("list"),
  });
  if (!runtimeList.waitForFinished(3000)
      || runtimeList.exitStatus() != QProcess::NormalExit
      || runtimeList.exitCode() != 0) {
    return runtimeFail(QStringLiteral("Could not query runtime PTY dimensions"));
  }
  const QJsonDocument sessions =
      QJsonDocument::fromJson(runtimeList.readAllStandardOutput());
  if (!sessions.isArray() || sessions.array().size() != 1) {
    return runtimeFail(QStringLiteral("Runtime returned unexpected session metadata"));
  }
  const QJsonObject runtimeSession = sessions.array().first().toObject();
  if (runtimeSession.value(QStringLiteral("pixel_width")).toInt()
          != qRound(terminalItem->width() * devicePixelRatio)
      || runtimeSession.value(QStringLiteral("pixel_height")).toInt()
          != qRound(terminalItem->height() * devicePixelRatio)) {
    return runtimeFail(QStringLiteral(
        "Runtime PTY pixel dimensions did not use device pixels"));
  }
  if (!waitForScreenText(QStringLiteral("RUNTIME_REPLY_LEN:4"), 3000))
    return runtimeFail(QStringLiteral("Ghostty did not return the runtime terminal query reply"));

  resized = false;
  if (!QMetaObject::invokeMethod(
          terminal, "resize", Qt::DirectConnection, Q_RETURN_ARG(bool, resized),
          Q_ARG(int, 60), Q_ARG(int, 20)) || !resized) {
    return runtimeFail(QStringLiteral("Could not resize the attached runtime session"));
  }
  const QList<QPair<int, QString>> runtimeInput = {
      {Qt::Key_H, QStringLiteral("h")},
      {Qt::Key_E, QStringLiteral("e")},
      {Qt::Key_L, QStringLiteral("l")},
      {Qt::Key_L, QStringLiteral("l")},
      {Qt::Key_O, QStringLiteral("o")},
  };
  for (const auto &[key, text] : runtimeInput) {
    QKeyEvent event(QEvent::KeyPress, key, Qt::NoModifier, text);
    QCoreApplication::sendEvent(terminalItem, &event);
    if (!event.isAccepted())
      return runtimeFail(QStringLiteral("Ghostty rejected input for the runtime session"));
  }
  QKeyEvent runtimeEnter(
      QEvent::KeyPress, Qt::Key_Return, Qt::NoModifier, QStringLiteral("\r"));
  QCoreApplication::sendEvent(terminalItem, &runtimeEnter);
  if (!runtimeEnter.isAccepted()
      || !waitForScreenText(QStringLiteral("RUNTIME_GOT:hello"), 3000)
      || !waitForScreenText(QStringLiteral("20 60"), 3000)) {
    return runtimeFail(QStringLiteral("Runtime session did not receive renderer input and size"));
  }

  wrote = false;
  if (!QMetaObject::invokeMethod(
          terminal, "writeBytes", Qt::DirectConnection, Q_RETURN_ARG(bool, wrote),
          Q_ARG(QByteArray, QByteArray("\x1b[?1000h\x1b[?1006h")))
      || !wrote) {
    return runtimeFail(QStringLiteral("Could not enable terminal mouse reporting"));
  }
  inputCapture.bytes.clear();
  QWheelEvent runtimeWheel(
      QPointF(100, 100), QPointF(100, 100),
      QPoint(), QPoint(0, 120),
      Qt::NoButton, Qt::NoModifier, Qt::ScrollUpdate, false);
  QCoreApplication::sendEvent(terminalItem, &runtimeWheel);
  if (!runtimeWheel.isAccepted()
      || !inputCapture.bytes.startsWith(QByteArray("\x1b[<64;"))
      || !inputCapture.bytes.endsWith('M')) {
    return runtimeFail(QStringLiteral(
        "Mouse-tracking wheel input was not encoded as an SGR wheel event"));
  }

  inputCapture.bytes.clear();
  QWheelEvent localScrollWheel(
      QPointF(100, 100), QPointF(100, 100),
      QPoint(), QPoint(0, 120),
      Qt::NoButton, Qt::ShiftModifier, Qt::ScrollUpdate, false);
  QCoreApplication::sendEvent(terminalItem, &localScrollWheel);
  if (!localScrollWheel.isAccepted() || !inputCapture.bytes.isEmpty()) {
    return runtimeFail(QStringLiteral(
        "Shift-wheel did not stay local while mouse reporting was enabled"));
  }

  QMetaObject::invokeMethod(terminal, "detachSession", Qt::DirectConnection);
  QJsonObject closeRequest;
  closeRequest.insert(QStringLiteral("id"), 2);
  closeRequest.insert(QStringLiteral("op"), QStringLiteral("close"));
  closeRequest.insert(QStringLiteral("session_id"), runtimeSessionId);
  const QJsonObject closeResponse =
      requestRuntime(runtimeSocketPath, closeRequest);
  if (!closeResponse.value(QStringLiteral("ok")).toBool())
    return runtimeFail(QStringLiteral("Could not close the renderer test session"));
  stopRuntime();
  if (runtime.exitStatus() != QProcess::NormalExit || runtime.exitCode() != 0)
    return fail(QStringLiteral("Terminal session runtime did not stop cleanly"));

  delete terminal;
  std::fprintf(stdout,
      "Ghostty VT QML, Kitty, clipboard, and session integration tests passed\n");
  return 0;
}

#include "qml_smoke.moc"
