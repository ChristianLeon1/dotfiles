#include "hyprland.h"
#include <QRegularExpression>

#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <algorithm>

static QString findHyprDir()
{
    const QString sig = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
    const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR");
    QStringList candidates;
    if (!sig.isEmpty()) {
        if (!xdg.isEmpty())
            candidates << xdg + "/hypr/" + sig;
        candidates << "/tmp/hypr/" + sig;
    }
    for (const QString &base : {xdg + "/hypr", QStringLiteral("/tmp/hypr")}) {
        for (const QString &d : QDir(base).entryList(QDir::Dirs | QDir::NoDotAndDotDot))
            candidates << base + "/" + d;
    }
    for (const QString &c : candidates)
        if (QFileInfo::exists(c + "/.socket2.sock"))
            return c;
    return {};
}

Hyprland::Hyprland(QObject *parent) : QObject(parent), m_dir(findHyprDir())
{
    // Varios eventos llegan en ráfaga: los agrupamos en una sola consulta.
    m_wsDebounce.setSingleShot(true);
    m_wsDebounce.setInterval(5);
    connect(&m_wsDebounce, &QTimer::timeout, this, &Hyprland::refreshWorkspaces);

    m_winDebounce.setSingleShot(true);
    m_winDebounce.setInterval(5);
    connect(&m_winDebounce, &QTimer::timeout, this, &Hyprland::refreshActiveWindow);

    m_reconnect.setSingleShot(true);
    m_reconnect.setInterval(2000);
    connect(&m_reconnect, &QTimer::timeout, this, &Hyprland::connectEvents);

    connect(&m_events, &QLocalSocket::readyRead, this, &Hyprland::onEventData);
    connect(&m_events, &QLocalSocket::connected, this, [this] {
        emit connectedChanged();
        refreshWorkspaces();
        refreshActiveWindow();
    });
    connect(&m_events, &QLocalSocket::disconnected, this, [this] {
        emit connectedChanged();
        m_reconnect.start();
    });
    connect(&m_events, &QLocalSocket::errorOccurred, this, [this](QLocalSocket::LocalSocketError) {
        if (m_events.state() != QLocalSocket::ConnectedState)
            m_reconnect.start();
    });

    connectEvents();
}

void Hyprland::connectEvents()
{
    if (m_dir.isEmpty())
        m_dir = findHyprDir();
    if (m_dir.isEmpty()) {
        qWarning("qtbar: socket de Hyprland no encontrado, reintentando…");
        m_reconnect.start();
        return;
    }
    m_events.abort();
    m_buffer.clear();
    m_events.connectToServer(m_dir + "/.socket2.sock");
}

QByteArray Hyprland::request(const QByteArray &cmd) const
{
    if (m_dir.isEmpty())
        return {};
    QLocalSocket s;
    s.connectToServer(m_dir + "/.socket.sock");
    if (!s.waitForConnected(300))
        return {};
    s.write(cmd);
    s.waitForBytesWritten(300);
    QByteArray out;
    while (s.waitForReadyRead(300))
        out += s.readAll();
    out += s.readAll();
    return out;
}

// Hyprland >= 0.57 (config Lua) espera dispatchers como expresiones Lua:
// "workspace 3" -> hl.dsp.focus({ workspace = 3 }). Se detecta una sola vez.
bool Hyprland::luaDispatch()
{
    if (m_luaDispatch < 0) {
        const QJsonObject v = QJsonDocument::fromJson(request("j/version")).object();
        static const QRegularExpression re(QStringLiteral("(\\d+)\\.(\\d+)"));
        const auto m = re.match(v.value(QLatin1String("version")).toString()
                                + QLatin1Char(' ') + v.value(QLatin1String("tag")).toString());
        if (!m.hasMatch())
            return false;          // sin respuesta: reintentar la próxima vez
        const int major = m.captured(1).toInt(), minor = m.captured(2).toInt();
        m_luaDispatch = (major > 0 || minor >= 57) ? 1 : 0;
    }
    return m_luaDispatch == 1;
}

void Hyprland::dispatch(const QString &args)
{
    QString cmd = args.trimmed();
    if (luaDispatch() && !cmd.contains(QLatin1Char('('))) {
        const QString name = cmd.section(QLatin1Char(' '), 0, 0);
        const QString arg  = cmd.section(QLatin1Char(' '), 1).trimmed();
        bool isNum = false;
        arg.toInt(&isNum);
        if (name == QLatin1String("workspace"))
            cmd = QStringLiteral("hl.dsp.focus({ workspace = %1 })")
                      .arg(isNum ? arg : QLatin1Char('"') + arg + QLatin1Char('"'));
        else if (name == QLatin1String("exit"))
            cmd = QStringLiteral("hl.dsp.exit()");
        else if (name == QLatin1String("exec"))
            cmd = QStringLiteral("hl.dsp.exec_cmd(\"%1\")").arg(QString(arg).replace(QLatin1Char('"'), QLatin1String("\\\"")));
    }
    request("dispatch " + cmd.toUtf8());
}

void Hyprland::onEventData()
{
    m_buffer += m_events.readAll();
    qsizetype nl;
    while ((nl = m_buffer.indexOf('\n')) >= 0) {
        const QString line = QString::fromUtf8(m_buffer.left(nl));
        m_buffer.remove(0, nl + 1);
        const qsizetype sep = line.indexOf(QLatin1String(">>"));
        if (sep > 0)
            handleEvent(line.left(sep), line.mid(sep + 2));
    }
}

QString Hyprland::normAddr(QString a)
{
    a = a.trimmed().toLower();
    if (a.startsWith(QLatin1String("0x")))
        a.remove(0, 2);
    return a;
}

void Hyprland::handleEvent(const QString &name, const QString &data)
{
    static const QSet<QString> wsEvents = {
        "workspace", "workspacev2", "focusedmon", "focusedmonv2",
        "createworkspace", "createworkspacev2", "destroyworkspace", "destroyworkspacev2",
        "moveworkspace", "moveworkspacev2", "renameworkspace",
        "openwindow", "closewindow", "movewindow", "movewindowv2",
        "monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2",
    };
    if (wsEvents.contains(name))
        m_wsDebounce.start();

    if (name == QLatin1String("monitoradded") || name == QLatin1String("monitorremoved"))
        emit monitorsChanged();

    if (name == QLatin1String("activewindow")) {
        // activewindow>>CLASS,TITLE (el título puede contener comas)
        const qsizetype c = data.indexOf(',');
        const QString cls = c >= 0 ? data.left(c) : data;
        const QString title = c >= 0 ? data.mid(c + 1) : QString();
        if (cls != m_activeClass || title != m_activeTitle) {
            m_activeClass = cls;
            m_activeTitle = title;
            emit activeWindowChanged();
        }
    } else if (name == QLatin1String("closewindow")) {
        m_winDebounce.start();
        if (m_urgent.remove(normAddr(data)))
            emit urgentChanged();
    } else if (name == QLatin1String("urgent")) {
        const QString addr = normAddr(data);
        const QJsonArray clients = QJsonDocument::fromJson(request("j/clients")).array();
        for (const auto &v : clients) {
            const QJsonObject o = v.toObject();
            if (normAddr(o["address"].toString()) == addr) {
                m_urgent.insert(addr, o["workspace"].toObject()["id"].toInt());
                emit urgentChanged();
                break;
            }
        }
    } else if (name == QLatin1String("activewindowv2")) {
        if (m_urgent.remove(normAddr(data)))
            emit urgentChanged();
    } else if (name == QLatin1String("movewindowv2")) {
        // movewindowv2>>ADDR,WSID,WSNAME
        const QStringList p = data.split(',');
        if (p.size() >= 2) {
            const QString addr = normAddr(p[0]);
            if (m_urgent.contains(addr)) {
                m_urgent[addr] = p[1].toInt();
                emit urgentChanged();
            }
        }
    }
}

void Hyprland::refreshWorkspaces()
{
    const QJsonArray wss = QJsonDocument::fromJson(request("j/workspaces")).array();
    const QJsonArray mons = QJsonDocument::fromJson(request("j/monitors")).array();
    if (wss.isEmpty() && mons.isEmpty())
        return;

    QList<int> ids;
    for (const auto &v : wss) {
        const int id = v.toObject()["id"].toInt();
        if (id > 0) // ignora workspaces especiales (ids negativos)
            ids << id;
    }
    std::sort(ids.begin(), ids.end());

    QVariantList list;
    for (int id : ids)
        list << id;

    QVariantMap perMon;
    int focused = m_focusedWorkspace;
    QString focusedMon = m_focusedMonitor;
    for (const auto &v : mons) {
        const QJsonObject m = v.toObject();
        const int ws = m["activeWorkspace"].toObject()["id"].toInt();
        perMon.insert(m["name"].toString(), ws);
        if (m["focused"].toBool()) {
            focused = ws;
            focusedMon = m["name"].toString();
        }
    }

    if (list != m_workspaces || perMon != m_monitorWorkspaces || focused != m_focusedWorkspace
        || focusedMon != m_focusedMonitor) {
        m_workspaces = list;
        m_monitorWorkspaces = perMon;
        m_focusedWorkspace = focused;
        m_focusedMonitor = focusedMon;
        emit workspacesChanged();
    }
}

void Hyprland::refreshActiveWindow()
{
    const QJsonObject w = QJsonDocument::fromJson(request("j/activewindow")).object();
    const QString cls = w["class"].toString();
    const QString title = w["title"].toString();
    if (cls != m_activeClass || title != m_activeTitle) {
        m_activeClass = cls;
        m_activeTitle = title;
        emit activeWindowChanged();
    }
}

QVariantList Hyprland::urgentWorkspaces() const
{
    QList<int> ids = m_urgent.values();
    std::sort(ids.begin(), ids.end());
    ids.erase(std::unique(ids.begin(), ids.end()), ids.end());
    QVariantList out;
    for (int id : ids)
        out << id;
    return out;
}
