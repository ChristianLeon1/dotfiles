#include "barmanager.h"
#include "gcal.h"
#include "hyprland.h"
#include "media.h"
#include "pomodoro.h"
#include "shell.h"
#include "sysinfo.h"
#include "theme.h"

#include <QDir>
#include <QFileInfo>
#include <QGuiApplication>
#include <QLocalServer>
#include <QLocalSocket>
#include <QLockFile>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QStandardPaths>

static QString socketPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/qtbar.sock";
}

// `qtbar msg <comando>`: controla la instancia en ejecución (sustituye a `eww update/open`)
static int sendMessage(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QStringList words;
    for (int i = 2; i < argc; ++i)
        words << QString::fromLocal8Bit(argv[i]);
    QLocalSocket s;
    s.connectToServer(socketPath());
    if (!s.waitForConnected(1000)) {
        fprintf(stderr, "qtbar no está en ejecución\n");
        return 1;
    }
    s.write(words.join(' ').toUtf8() + '\n');
    s.waitForBytesWritten(1000);
    if (s.waitForReadyRead(1000))
        fprintf(stdout, "%s", s.readAll().constData());
    return 0;
}

int main(int argc, char *argv[])
{
    if (argc >= 2 && qstrcmp(argv[1], "msg") == 0)
        return sendMessage(argc, argv);

    qputenv("QT_QUICK_CONTROLS_STYLE", "Basic");
    // Renderizado por software: para una barra es igual de fluido y evita cargar
    // Mesa/OpenGL (~110 MB menos). Exporta QT_QUICK_BACKEND=opengl para usar la GPU.
    if (qEnvironmentVariableIsEmpty("QT_QUICK_BACKEND"))
        QQuickWindow::setGraphicsApi(QSGRendererInterface::Software);

    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("qtbar"));
    app.setQuitOnLastWindowClosed(false); // al desconectar todas las pantallas no salimos

    // Una sola instancia
    QLockFile lock(QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + "/qtbar.lock");
    lock.setStaleLockTime(0);
    if (!lock.tryLock(100)) {
        qWarning("qtbar ya se está ejecutando (usa `pkill -x qtbar` para reiniciarla)");
        return 1;
    }

    QString qmlDir = qEnvironmentVariable("QTBAR_QML_DIR", QStringLiteral(QTBAR_QML_DIR));
    if (!QFileInfo::exists(qmlDir + "/Bar.qml"))
        qFatal("qtbar: no se encuentra %s/Bar.qml", qPrintable(qmlDir));

    QQmlEngine engine;

    auto *hypr = new Hyprland(&app);
    auto *sys = new SysInfo(&app);
    auto *media = new Media(QStringLiteral("spotify"), &app);
    auto *theme = new Theme(&app);
    auto *shell = new Shell(&app);
    auto *pomodoro = new Pomodoro(&app);
    auto *gcal = new GCal(&app);
    auto *bars = new BarManager(&engine, qmlDir, &app);

    qmlRegisterSingletonInstance("QtBar", 1, 0, "Hypr", hypr);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "Sys", sys);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "Media", media);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "Theme", theme);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "Shell", shell);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "Bars", bars);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "Pomodoro", pomodoro);
    qmlRegisterSingletonInstance("QtBar", 1, 0, "GCal", gcal);
    qmlRegisterSingletonType(QUrl::fromLocalFile(qmlDir + "/Config.qml"), "QtBar", 1, 0, "Config");
    qmlRegisterSingletonType(QUrl::fromLocalFile(qmlDir + "/Icons.qml"), "QtBar", 1, 0, "Icons");

    // La GPU la usan la barra secundaria y la sidebar (las dGPU suspendidas no se despiertan)
    sys->setGpuEnabled(true);

    // Servidor de comandos para `qtbar msg ...`
    auto *server = new QLocalServer(&app);
    QLocalServer::removeServer(socketPath());
    server->listen(socketPath());
    QObject::connect(server, &QLocalServer::newConnection, server, [=] {
        QLocalSocket *c = server->nextPendingConnection();
        QObject::connect(c, &QLocalSocket::disconnected, c, &QObject::deleteLater);
        QObject::connect(c, &QLocalSocket::readyRead, c, [=] {
            const QStringList cmd = QString::fromUtf8(c->readLine()).simplified().split(' ');
            const QString what = cmd.value(0), arg = cmd.value(1);
            QString reply = "ok\n";
            if (what == "pomodoro" && arg == "toggle") pomodoro->toggle();
            else if (what == "pomodoro" && arg == "reset") pomodoro->reset();
            else if (what == "pomodoro" && arg == "skip") pomodoro->skip();
            else if (what == "pomodoro" && arg == "show") pomodoro->toggleExpanded();
            else if (what == "pomodoro" && arg == "history") reply = pomodoro->historySummary() + "\n";
            else if (what == "pomodoro" && arg == "log") pomodoro->toggleHistory();
            else if (what == "pomodoro" && arg == "status")
                reply = pomodoro->state() + " " + pomodoro->mode() + " " + pomodoro->display() + "\n";
            else if (what == "sidebar" && arg == "toggle") bars->toggleSidebar();
            else if (what == "calendar" && arg == "toggle") gcal->toggle();
            else if (what == "calendar" && arg == "sync") gcal->sync();
            else if (what == "calendar" && arg == "new") gcal->newItem(cmd.value(2, "event"));
            else if (what == "calendar" && arg == "link") gcal->link();
            else if (what == "calendar" && arg == "today") reply = gcal->todaySummary() + "\n";
            else
                reply = "comandos: pomodoro toggle|reset|skip|show|log|history|status, sidebar toggle,"
                        " calendar toggle|sync|link|today|new [event|task|birthday]\n";
            c->write(reply.toUtf8());
            c->flush();
            c->disconnectFromServer();
        });
    });

    bars->start();
    return app.exec();
}
