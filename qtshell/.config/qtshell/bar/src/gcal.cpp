#include "gcal.h"

#include <QCryptographicHash>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QProcess>
#include <QRandomGenerator>
#include <QSet>
#include <QStandardPaths>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimeZone>
#include <QUrlQuery>
#include <algorithm>
#include <memory>
#include <utility>

static const char *kScopes = "https://www.googleapis.com/auth/calendar https://www.googleapis.com/auth/tasks";
static const char *kCalApi = "https://www.googleapis.com/calendar/v3";
static const char *kTasksApi = "https://tasks.googleapis.com/tasks/v1";

static QString tokenPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/qtshell/google_token.json";
}
static QString cachePath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/qtbar/gcal.json";
}
static QString notifiedPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/qtbar/gcal_notified.json";
}
QString GCal::clientPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/qtshell/google_client.json";
}

static QString enc(const QString &s) { return QString::fromLatin1(QUrl::toPercentEncoding(s)); }
static QByteArray form(const QList<QPair<QString, QString>> &kv)
{
    QStringList parts;
    for (const auto &[k, v] : kv)
        parts << enc(k) + "=" + enc(v);
    return parts.join('&').toLatin1();
}
static QString randomString(int n)
{
    static const char chars[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~";
    QString s;
    for (int i = 0; i < n; ++i)
        s += QChar(chars[QRandomGenerator::system()->bounded(int(sizeof(chars) - 1))]);
    return s;
}
// Colores de evento de Google Calendar (colorId 1..11)
static QString eventColor(const QString &id)
{
    static const QHash<QString, QString> c{
        {"1", "#7986cb"}, {"2", "#33b679"}, {"3", "#8e24aa"}, {"4", "#e67c73"}, {"5", "#f6bf26"}, {"6", "#f4511e"},
        {"7", "#039be5"}, {"8", "#616161"}, {"9", "#3f51b5"}, {"10", "#0b8043"}, {"11", "#d50000"}};
    return c.value(id);
}

GCal::GCal(QObject *parent) : QObject(parent), m_net(new QNetworkAccessManager(this))
{
    loadToken();
    loadCache();
    loadNotified();

    m_syncTimer.setInterval(m_syncMinutes * 60 * 1000);
    connect(&m_syncTimer, &QTimer::timeout, this, &GCal::sync);
    m_syncTimer.start();

    m_checkTimer.setInterval(20 * 1000);
    connect(&m_checkTimer, &QTimer::timeout, this, [this] {
        checkReminders();
        updateNext();
    });
    m_checkTimer.start();

    // Clic en la notificación: abre el evento en el navegador
    QDBusConnection::sessionBus().connect(
        "org.freedesktop.Notifications", "/org/freedesktop/Notifications", "org.freedesktop.Notifications",
        "ActionInvoked", this, SLOT(onActionInvoked(uint, QString)));

    updateNext();
    QTimer::singleShot(2000, this, &GCal::checkReminders); // avisos pendientes de la caché
    QTimer::singleShot(3000, this, &GCal::sync);           // al arrancar, cuando ya hay red
}

void GCal::onActionInvoked(uint id, const QString &)
{
    const QString url = m_notifUrls.take(id);
    if (!url.isEmpty())
        openUrl(url);
}

void GCal::setVisible(bool v)
{
    if (v == m_visible)
        return;
    m_visible = v;
    emit visibleChanged();
    emit stateChanged(); // vuelve a mirar si ya existe google_client.json
    if (v && linked() && (!m_lastSync.isValid() || m_lastSync.secsTo(QDateTime::currentDateTime()) > 60))
        sync();
}

void GCal::setSyncMinutes(int m)
{
    m_syncMinutes = qMax(1, m);
    m_syncTimer.setInterval(m_syncMinutes * 60 * 1000);
    emit configChanged();
}

bool GCal::configured() const
{
    QString id, secret;
    return loadClient(&id, &secret);
}

QString GCal::lastSync() const
{
    return m_lastSync.isValid() ? m_lastSync.toString("HH:mm") : QString();
}

void GCal::setError(const QString &e)
{
    if (e == m_error)
        return;
    m_error = e;
    if (!e.isEmpty())
        qWarning().noquote() << "qtbar/calendario:" << e;
    emit stateChanged();
}

// ======================================================================= OAuth
bool GCal::loadClient(QString *id, QString *secret) const
{
    QFile f(clientPath());
    if (!f.open(QIODevice::ReadOnly))
        return false;
    QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    if (o.contains("installed"))
        o = o["installed"].toObject();
    else if (o.contains("web"))
        o = o["web"].toObject();
    *id = o["client_id"].toString();
    *secret = o["client_secret"].toString();
    return !id->isEmpty();
}

void GCal::loadToken()
{
    QFile f(tokenPath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    m_refresh = o["refresh_token"].toString();
    m_access = o["access_token"].toString();
    m_expiry = QDateTime::fromSecsSinceEpoch(qint64(o["expiry"].toDouble()));
}

void GCal::saveToken() const
{
    QDir().mkpath(QFileInfo(tokenPath()).absolutePath());
    QFile f(tokenPath());
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return;
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    QJsonObject o{{"refresh_token", m_refresh}, {"access_token", m_access},
                  {"expiry", double(m_expiry.toSecsSinceEpoch())}};
    f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
}

void GCal::link()
{
    QString id, secret;
    if (!loadClient(&id, &secret)) {
        setError("Falta " + clientPath());
        return;
    }
    cancelLink();
    auto *server = new QTcpServer(this);
    if (!server->listen(QHostAddress::LocalHost, 0)) {
        delete server;
        setError("No se pudo abrir el puerto local para OAuth");
        return;
    }
    m_server = server;
    m_redirect = QStringLiteral("http://127.0.0.1:%1").arg(server->serverPort());
    m_verifier = randomString(64);
    m_state = randomString(24);
    const QByteArray challenge = QCryptographicHash::hash(m_verifier.toLatin1(), QCryptographicHash::Sha256)
                                     .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals);

    connect(server, &QTcpServer::newConnection, this, [this, server] {
        QTcpSocket *sock = server->nextPendingConnection();
        connect(sock, &QTcpSocket::disconnected, sock, &QObject::deleteLater);
        connect(sock, &QTcpSocket::readyRead, this, [this, sock] {
            const QByteArray line = sock->readLine();          // GET /?code=...&state=... HTTP/1.1
            const QList<QByteArray> parts = line.split(' ');
            const QUrlQuery q(QUrl(QString::fromLatin1(parts.value(1))).query());
            const QString code = q.queryItemValue("code", QUrl::FullyDecoded);
            const bool ok = !code.isEmpty() && q.queryItemValue("state") == m_state;
            const QByteArray html =
                "<!DOCTYPE html><html><head><meta charset='utf-8'><title>qtbar</title></head>"
                "<body style='font-family:sans-serif;background:#101a25;color:#c3c5c8;text-align:center;padding-top:20vh'>"
                + QByteArray(ok ? "<h2>Calendario vinculado</h2><p>Ya puedes cerrar esta pestaña.</p>"
                                : "<h2>No se pudo vincular</h2><p>Vuelve a intentarlo desde la barra.</p>")
                + "</body></html>";
            sock->write("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nConnection: close\r\nContent-Length: "
                        + QByteArray::number(html.size()) + "\r\n\r\n" + html);
            sock->disconnectFromHost();
            if (!line.startsWith("GET /?"))
                return; // favicon u otra petición
            if (ok)
                exchangeCode(code);
            else
                setError("Vinculación cancelada: " + q.queryItemValue("error"));
            if (m_server)
                m_server->deleteLater();
            m_server = nullptr;
            emit stateChanged();
        });
    });
    // Si no se completa en 5 minutos, se abandona
    QTimer::singleShot(5 * 60 * 1000, server, [this, server] {
        if (m_server == server)
            cancelLink();
    });

    QUrl url("https://accounts.google.com/o/oauth2/v2/auth");
    QUrlQuery q;
    q.addQueryItem("client_id", enc(id));
    q.addQueryItem("redirect_uri", enc(m_redirect));
    q.addQueryItem("response_type", "code");
    q.addQueryItem("scope", enc(kScopes));
    q.addQueryItem("access_type", "offline");
    q.addQueryItem("prompt", "consent");
    q.addQueryItem("code_challenge", QString::fromLatin1(challenge));
    q.addQueryItem("code_challenge_method", "S256");
    q.addQueryItem("state", m_state);
    url.setQuery(q.query(QUrl::FullyEncoded), QUrl::StrictMode);
    QDesktopServices::openUrl(url);
    setError({});
    emit stateChanged();
}

void GCal::cancelLink()
{
    if (m_server) {
        m_server->deleteLater();
        m_server = nullptr;
        emit stateChanged();
    }
}

void GCal::exchangeCode(const QString &code)
{
    QString id, secret;
    loadClient(&id, &secret);
    QNetworkRequest r(QUrl("https://oauth2.googleapis.com/token"));
    r.setHeader(QNetworkRequest::ContentTypeHeader, "application/x-www-form-urlencoded");
    QNetworkReply *rep = m_net->post(r, form({{"code", code}, {"client_id", id}, {"client_secret", secret},
                                               {"redirect_uri", m_redirect}, {"grant_type", "authorization_code"},
                                               {"code_verifier", m_verifier}}));
    connect(rep, &QNetworkReply::finished, this, [this, rep] {
        rep->deleteLater();
        const QJsonObject o = QJsonDocument::fromJson(rep->readAll()).object();
        if (!o.contains("refresh_token")) {
            setError("Google rechazó el código: " + o["error_description"].toString(o["error"].toString(rep->errorString())));
            return;
        }
        m_refresh = o["refresh_token"].toString();
        m_access = o["access_token"].toString();
        m_expiry = QDateTime::currentDateTime().addSecs(o["expires_in"].toInt(3600));
        saveToken();
        setError({});
        emit stateChanged();
        sync();
    });
}

void GCal::unlink()
{
    if (!m_refresh.isEmpty()) { // revocar en Google (sin esperar respuesta)
        QNetworkRequest r(QUrl("https://oauth2.googleapis.com/revoke"));
        r.setHeader(QNetworkRequest::ContentTypeHeader, "application/x-www-form-urlencoded");
        QNetworkReply *rep = m_net->post(r, form({{"token", m_refresh}}));
        connect(rep, &QNetworkReply::finished, rep, &QObject::deleteLater);
    }
    m_refresh.clear();
    m_access.clear();
    QFile::remove(tokenPath());
    QFile::remove(cachePath());
    m_cals.clear();
    m_events.clear();
    m_tasks.clear();
    m_lastSync = {};
    ++m_gen;
    m_syncing = false;
    ++m_revision;
    setError({});
    emit stateChanged();
    emit eventsChanged();
    updateNext();
}

void GCal::withToken(std::function<void(bool)> cb)
{
    if (!m_access.isEmpty() && QDateTime::currentDateTime().secsTo(m_expiry) > 60) {
        cb(true);
        return;
    }
    if (m_refresh.isEmpty()) {
        cb(false);
        return;
    }
    m_waiters << cb;
    if (m_refreshing)
        return;
    m_refreshing = true;
    QString id, secret;
    loadClient(&id, &secret);
    QNetworkRequest r(QUrl("https://oauth2.googleapis.com/token"));
    r.setHeader(QNetworkRequest::ContentTypeHeader, "application/x-www-form-urlencoded");
    QNetworkReply *rep = m_net->post(r, form({{"client_id", id}, {"client_secret", secret},
                                               {"refresh_token", m_refresh}, {"grant_type", "refresh_token"}}));
    connect(rep, &QNetworkReply::finished, this, [this, rep] {
        rep->deleteLater();
        m_refreshing = false;
        const QJsonObject o = QJsonDocument::fromJson(rep->readAll()).object();
        const bool ok = o.contains("access_token");
        if (ok) {
            m_access = o["access_token"].toString();
            m_expiry = QDateTime::currentDateTime().addSecs(o["expires_in"].toInt(3600));
            saveToken();
        } else if (o["error"].toString() == "invalid_grant") {
            // Revocado o caducado (en apps "en pruebas" los tokens duran 7 días)
            m_refresh.clear();
            m_access.clear();
            QFile::remove(tokenPath());
            setError("La sesión de Google caducó: vuelve a vincular");
            emit stateChanged();
        } else if (rep->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() > 0) {
            setError("Google no renovó el acceso: " + o["error_description"].toString(o["error"].toString()));
        } else {
            setError("Sin conexión con Google (" + rep->errorString() + ")");
        }
        const auto waiters = std::exchange(m_waiters, {});
        for (const auto &w : waiters)
            w(ok);
    });
}

void GCal::api(const QByteArray &verb, const QUrl &url, const QJsonObject &body, Reply cb, bool retried)
{
    withToken([=, this](bool ok) {
        if (!ok) {
            cb(0, {});
            return;
        }
        QNetworkRequest r(url);
        r.setRawHeader("Authorization", "Bearer " + m_access.toUtf8());
        r.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");
        r.setTransferTimeout(20000);
        const QByteArray data = body.isEmpty() ? QByteArray() : QJsonDocument(body).toJson(QJsonDocument::Compact);
        QNetworkReply *rep = m_net->sendCustomRequest(r, verb, data);
        connect(rep, &QNetworkReply::finished, this, [=, this] {
            rep->deleteLater();
            const int status = rep->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            const QJsonObject json = QJsonDocument::fromJson(rep->readAll()).object();
            if (status == 401 && !retried) { // token caducado antes de tiempo: renovar y repetir
                m_access.clear();
                api(verb, url, body, cb, true);
                return;
            }
            if (status == 0 || status >= 400) {
                const QString msg = json["error"].toObject()["message"].toString(rep->errorString());
                setError(status ? QStringLiteral("Google (%1): %2").arg(status).arg(msg) : "Sin conexión: " + msg);
            }
            cb(status, json);
        });
    });
}

// ============================================================== sincronización
void GCal::window(QDate *from, QDate *to) const
{
    const QDate today = QDate::currentDate();
    *from = today.addDays(-1);
    *to = today.addDays(9);
    if (m_viewYear > 0) {
        QDate first(m_viewYear, m_viewMonth, 1);
        const QDate gridStart = first.addDays(1 - first.dayOfWeek());
        *from = std::min(*from, gridStart);
        *to = std::max(*to, gridStart.addDays(42));
    }
}

void GCal::setViewMonth(int year, int month)
{
    m_viewYear = year;
    m_viewMonth = month;
    QDate from, to;
    window(&from, &to);
    if (linked() && (!m_from.isValid() || from < m_from || to > m_to))
        sync();
}

void GCal::sync()
{
    if (!linked())
        return;
    if (m_syncing) {
        m_resync = true;
        return;
    }
    m_syncing = true;
    m_resync = false;
    const int gen = ++m_gen;
    window(&m_newFrom, &m_newTo);
    setError({}); // si algo falla en esta vuelta, se vuelve a mostrar
    emit stateChanged();

    api("GET", QUrl(QString(kCalApi) + "/users/me/calendarList?maxResults=250"), {},
        [this, gen](int status, const QJsonObject &json) {
            if (gen != m_gen)
                return;
            if (status != 200) {
                m_syncing = false;
                emit stateChanged();
                return;
            }
            m_newCals.clear();
            m_newEvents.clear();
            m_newTasks.clear();
            m_newLists.clear();
            for (const auto &v : json["items"].toArray()) {
                const QJsonObject o = v.toObject();
                if (o["hidden"].toBool() || (o.contains("selected") && !o["selected"].toBool()))
                    continue;
                Calendar c;
                c.id = o["id"].toString();
                c.name = o["summaryOverride"].toString(o["summary"].toString());
                c.color = o["backgroundColor"].toString("#4285f4");
                c.role = o["accessRole"].toString();
                c.primary = o["primary"].toBool();
                for (const auto &r : o["defaultReminders"].toArray())
                    if (r.toObject()["method"].toString() == "popup")
                        c.defaults << r.toObject()["minutes"].toInt();
                m_newCals << c;
            }
            std::stable_sort(m_newCals.begin(), m_newCals.end(),
                             [](const Calendar &a, const Calendar &b) { return a.primary > b.primary; });
            m_pending = m_newCals.size() + 1;
            for (const Calendar &c : std::as_const(m_newCals))
                fetchEvents(gen, c, {});
            fetchTasks(gen);
        });
}

GCal::Event GCal::parseEvent(const QJsonObject &o, const Calendar &cal) const
{
    Event e;
    e.id = o["id"].toString();
    e.calId = cal.id;
    e.title = o["summary"].toString("(Sin título)");
    e.location = o["location"].toString();
    e.description = o["description"].toString();
    e.link = o["htmlLink"].toString();
    e.meet = o["hangoutLink"].toString();
    e.color = eventColor(o["colorId"].toString());
    if (e.color.isEmpty())
        e.color = cal.color;
    e.canEdit = cal.role == "owner" || cal.role == "writer";
    const QJsonObject s = o["start"].toObject(), en = o["end"].toObject();
    if (s.contains("date")) {
        e.allDay = true;
        e.start = QDate::fromString(s["date"].toString(), Qt::ISODate).startOfDay();
        e.end = QDate::fromString(en["date"].toString(), Qt::ISODate).startOfDay();
    } else {
        e.start = QDateTime::fromString(s["dateTime"].toString(), Qt::ISODate).toLocalTime();
        e.end = QDateTime::fromString(en["dateTime"].toString(), Qt::ISODate).toLocalTime();
    }
    if (!e.end.isValid() || e.end <= e.start)
        e.end = e.allDay ? e.start.addDays(1) : e.start.addSecs(1);
    const QJsonObject rem = o["reminders"].toObject();
    if (rem["useDefault"].toBool(true)) {
        e.reminders = cal.defaults;
    } else {
        for (const auto &r : rem["overrides"].toArray())
            if (r.toObject()["method"].toString() == "popup")
                e.reminders << r.toObject()["minutes"].toInt();
    }
    return e;
}

void GCal::fetchEvents(int gen, const Calendar &cal, const QString &pageToken)
{
    QUrl url(QString(kCalApi) + "/calendars/" + enc(cal.id) + "/events");
    QUrlQuery q;
    q.addQueryItem("singleEvents", "true");
    q.addQueryItem("orderBy", "startTime");
    q.addQueryItem("maxResults", "2500");
    // RFC 3339 con zona obligatoria: sin ella Google responde 400 Bad Request
    q.addQueryItem("timeMin", enc(m_newFrom.startOfDay().toUTC().toString(Qt::ISODate)));
    q.addQueryItem("timeMax", enc(m_newTo.startOfDay().toUTC().toString(Qt::ISODate)));
    if (!pageToken.isEmpty())
        q.addQueryItem("pageToken", enc(pageToken));
    url.setQuery(q.query(QUrl::FullyEncoded), QUrl::StrictMode);

    api("GET", url, {}, [this, gen, cal](int status, const QJsonObject &json) {
        if (gen != m_gen)
            return;
        if (status == 200) {
            for (const auto &v : json["items"].toArray()) {
                const QJsonObject o = v.toObject();
                if (o["status"].toString() == "cancelled")
                    continue;
                bool declined = false;
                for (const auto &a : o["attendees"].toArray())
                    if (a.toObject()["self"].toBool() && a.toObject()["responseStatus"].toString() == "declined")
                        declined = true;
                if (!declined)
                    m_newEvents << parseEvent(o, cal);
            }
            const QString next = json["nextPageToken"].toString();
            if (!next.isEmpty()) {
                fetchEvents(gen, cal, next);
                return;
            }
        }
        finishPart(gen);
    });
}

void GCal::fetchTasks(int gen)
{
    api("GET", QUrl(QString(kTasksApi) + "/users/@me/lists?maxResults=100"), {},
        [this, gen](int status, const QJsonObject &json) {
            if (gen != m_gen)
                return;
            const QJsonArray lists = json["items"].toArray();
            if (status != 200 || lists.isEmpty()) {
                finishPart(gen);
                return;
            }
            auto left = std::make_shared<int>(lists.size());
            for (const auto &l : lists) {
                const QString listId = l.toObject()["id"].toString();
                m_newLists << TaskList{listId, l.toObject()["title"].toString()};
                QUrl url(QString(kTasksApi) + "/lists/" + enc(listId) + "/tasks");
                QUrlQuery q;
                q.addQueryItem("showCompleted", "false");
                q.addQueryItem("maxResults", "100");
                q.addQueryItem("dueMax", enc(m_newTo.startOfDay(QTimeZone::UTC).toString(Qt::ISODate)));
                url.setQuery(q.query(QUrl::FullyEncoded), QUrl::StrictMode);
                api("GET", url, {}, [this, gen, listId, left](int st, const QJsonObject &j) {
                    if (gen != m_gen)
                        return;
                    if (st == 200)
                        for (const auto &v : j["items"].toArray()) {
                            const QJsonObject o = v.toObject();
                            if (!o.contains("due") || o["title"].toString().isEmpty())
                                continue;
                            Task t;
                            t.id = o["id"].toString();
                            t.listId = listId;
                            t.title = o["title"].toString();
                            t.notes = o["notes"].toString();
                            t.link = o["webViewLink"].toString();
                            t.due = QDate::fromString(o["due"].toString().left(10), Qt::ISODate); // fecha en UTC = la elegida
                            m_newTasks << t;
                        }
                    if (--*left == 0)
                        finishPart(gen);
                });
            }
        });
}

void GCal::finishPart(int gen)
{
    if (gen != m_gen || --m_pending > 0)
        return;
    m_cals = m_newCals;
    // Mezclar: lo descargado sustituye a lo que había en [from, to); lo de fuera
    // (meses visitados antes) se conserva para verlo al instante al volver,
    // siempre que esté a menos de un año de hoy.
    {
        const QDateTime a = m_newFrom.startOfDay(), b = m_newTo.startOfDay();
        const QDateTime keepFrom = QDate::currentDate().addYears(-1).startOfDay();
        const QDateTime keepTo = QDate::currentDate().addYears(1).startOfDay();
        QSet<QString> calIds;
        for (const Calendar &c : std::as_const(m_cals))
            calIds.insert(c.id);
        QList<Event> merged = m_newEvents;
        for (const Event &e : std::as_const(m_events)) {
            const bool inWindow = e.start < b && e.end > a;
            if (!inWindow && calIds.contains(e.calId) && e.end > keepFrom && e.start < keepTo)
                merged << e;
        }
        m_events = merged;
    }
    m_tasks = m_newTasks;
    if (!m_newLists.isEmpty())
        m_lists = m_newLists;
    m_from = m_newFrom;
    m_to = m_newTo;
    sortEvents();
    m_syncing = false;
    m_lastSync = QDateTime::currentDateTime();
    ++m_revision;
    saveCache();
    emit stateChanged();
    emit eventsChanged();
    updateNext();
    checkReminders();
    if (m_resync)
        sync();
}

void GCal::sortEvents()
{
    std::sort(m_events.begin(), m_events.end(), [](const Event &a, const Event &b) {
        return a.allDay != b.allDay ? a.allDay : a.start < b.start;
    });
}

// ================================================================ datos a QML
QVariantList GCal::calendars() const
{
    QVariantList out;
    for (const Calendar &c : m_cals)
        if (c.role == "owner" || c.role == "writer")
        {
            QVariantList defs;
            for (int m : c.defaults)
                defs << m;
            out << QVariantMap{{"id", c.id}, {"name", c.name}, {"color", c.color}, {"primary", c.primary},
                               {"defaults", defs}};
        }
    return out;
}

QVariantList GCal::taskLists() const
{
    QVariantList out;
    for (const TaskList &l : m_lists)
        out << QVariantMap{{"id", l.id}, {"name", l.name}};
    return out;
}

QString GCal::systemTimeZone()
{
    return QString::fromUtf8(QTimeZone::systemTimeZoneId());
}

QVariantList GCal::monthGrid(int year, int month) const
{
    const QDate first(year, month, 1);
    const QDate start = first.addDays(1 - first.dayOfWeek());
    const QDate today = QDate::currentDate();
    QVariantList out;
    for (int i = 0; i < 42; ++i) {
        const QDate d = start.addDays(i);
        const QDateTime a = d.startOfDay(), b = d.addDays(1).startOfDay();
        QStringList colors;
        for (const Event &e : m_events)
            if (e.start < b && e.end > a && colors.size() < 4)
                colors << e.color;
        int tasks = 0;
        for (const Task &t : m_tasks)
            if (t.due == d)
                ++tasks;
        out << QVariantMap{{"year", d.year()}, {"month", d.month()}, {"day", d.day()},
                           {"inMonth", d.month() == month}, {"today", d == today},
                           {"weekend", d.dayOfWeek() >= 6}, {"colors", colors}, {"tasks", tasks}};
    }
    return out;
}

QVariantList GCal::dayItems(int year, int month, int day) const
{
    const QDate d(year, month, day);
    const QDateTime a = d.startOfDay(), b = d.addDays(1).startOfDay(), now = QDateTime::currentDateTime();
    QVariantList out;
    for (const Event &e : m_events) {
        if (!(e.start < b && e.end > a))
            continue;
        QString time;
        if (e.allDay)
            time = "Todo el día";
        else if (e.start < a && e.end > b)
            time = "Todo el día (continúa)";
        else
            time = (e.start < a ? QStringLiteral("…") : e.start.toString("HH:mm")) + " – "
                   + (e.end > b ? QStringLiteral("…") : e.end.toString("HH:mm"));
        QString cal;
        for (const Calendar &c : m_cals)
            if (c.id == e.calId)
                cal = c.name;
        out << QVariantMap{{"kind", "event"}, {"id", e.id}, {"calendarId", e.calId}, {"calendar", cal},
                           {"title", e.title}, {"time", time}, {"location", e.location},
                           {"description", e.description.left(300)}, {"color", e.color}, {"link", e.link},
                           {"canEdit", e.canEdit}, {"past", e.end <= now}, {"meet", e.meet},
                           {"now", e.start <= now && e.end > now && !e.allDay}};
    }
    const QDate today = QDate::currentDate();
    for (const Task &t : m_tasks) {
        const bool overdue = t.due < today;
        if (t.due != d && !(overdue && d == today)) // las vencidas se arrastran a hoy
            continue;
        out << QVariantMap{{"kind", "task"}, {"id", t.id}, {"listId", t.listId}, {"title", t.title},
                           {"time", overdue ? "Vencida · " + QLocale().toString(t.due, "d MMM") : QStringLiteral("Recordatorio")},
                           {"description", t.notes.left(300)}, {"link", t.link}, {"overdue", overdue}};
    }
    return out;
}

void GCal::updateNext()
{
    const QDateTime now = QDateTime::currentDateTime();
    const QDateTime end = QDate::currentDate().addDays(1).startOfDay();
    QVariantMap next;
    for (const Event &e : std::as_const(m_events)) {
        if (e.allDay || e.end <= now || e.start >= end)
            continue;
        if (next.isEmpty() || e.start < next["start"].toDateTime()) {
            const qint64 mins = now.secsTo(e.start) / 60;
            next = {{"title", e.title}, {"time", e.start.toString("HH:mm")}, {"start", e.start},
                    {"minutes", int(mins)}, {"now", e.start <= now}, {"color", e.color}};
        }
    }
    if (next != m_next) {
        m_next = next;
        emit nextChanged();
    }
}

QString GCal::todaySummary() const
{
    const QDate t = QDate::currentDate();
    const QVariantList items = dayItems(t.year(), t.month(), t.day());
    if (!linked())
        return "Calendario sin vincular";
    if (items.isEmpty())
        return "Hoy no hay eventos";
    QStringList lines;
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        lines << m["time"].toString() + "  " + m["title"].toString();
    }
    return lines.join('\n');
}

// =================================================================== escritura
void GCal::finishSave(bool ok)
{
    m_saving = false;
    emit stateChanged();
    if (ok) {
        setError({});
        emit saved();
        sync();
    } else {
        emit saveFailed(m_error.isEmpty() ? QStringLiteral("No se pudo guardar") : m_error);
    }
}

void GCal::addEvent(const QVariantMap &ev)
{
    auto fail = [this](const QString &msg) {
        setError(msg);
        emit saveFailed(msg);
    };
    const bool birthday = ev.value("type").toString() == "birthday";
    const QString title = ev["title"].toString().trimmed();
    const QDate sd = QDate::fromString(ev["startDate"].toString(), Qt::ISODate);
    QDate ed = QDate::fromString(ev["endDate"].toString(), Qt::ISODate);
    if (title.isEmpty())
        return fail("Falta el título");
    if (!sd.isValid())
        return fail("Fecha de inicio no válida");
    if (!ed.isValid() || ed < sd || birthday)
        ed = sd;
    QString calId = ev["calendarId"].toString();
    if (calId.isEmpty())
        calId = "primary";
    QString tzId = ev["timeZone"].toString();
    QTimeZone tz(tzId.toUtf8());
    if (tzId.isEmpty() || !tz.isValid()) {
        tz = QTimeZone::systemTimeZone();
        tzId = systemTimeZone();
    }

    QJsonObject body{{"summary", title}};
    const bool allDay = birthday || ev["allDay"].toBool();
    if (allDay) {
        body["start"] = QJsonObject{{"date", sd.toString(Qt::ISODate)}};
        body["end"] = QJsonObject{{"date", ed.addDays(1).toString(Qt::ISODate)}};
    } else {
        const QTime st = QTime::fromString(ev["startTime"].toString(), "H:mm");
        const QTime et = QTime::fromString(ev["endTime"].toString(), "H:mm");
        if (!st.isValid())
            return fail("Hora de inicio no válida (usa HH:MM)");
        const QDateTime s(sd, st, tz);
        QDateTime e = et.isValid() ? QDateTime(ed, et, tz) : s.addSecs(3600);
        if (e <= s) {
            if (ed != sd)
                return fail("El evento termina antes de empezar");
            e = e.addDays(1); // mismo día pero hora de fin menor: pasa la medianoche
        }
        auto stamp = [](const QDateTime &d) { return d.toOffsetFromUtc(d.offsetFromUtc()).toString(Qt::ISODate); };
        body["start"] = QJsonObject{{"dateTime", stamp(s)}, {"timeZone", tzId}};
        body["end"] = QJsonObject{{"dateTime", stamp(e)}, {"timeZone", tzId}};
    }

    QStringList rec = ev["recurrence"].toStringList();
    if (birthday)
        rec = {"RRULE:FREQ=YEARLY"};
    if (!rec.isEmpty())
        body["recurrence"] = QJsonArray::fromStringList(rec);

    QJsonArray attendees;
    for (const QString &mail : ev["attendees"].toStringList())
        if (mail.contains('@'))
            attendees << QJsonObject{{"email", mail.trimmed()}};
    if (!attendees.isEmpty())
        body["attendees"] = attendees;

    const bool meet = ev["meet"].toBool() && !birthday;
    if (meet)
        body["conferenceData"] = QJsonObject{{"createRequest", QJsonObject{
            {"requestId", randomString(16)}, {"conferenceSolutionKey", QJsonObject{{"type", "hangoutsMeet"}}}}}};

    if (!ev["location"].toString().trimmed().isEmpty())
        body["location"] = ev["location"].toString().trimmed();
    if (!ev["description"].toString().trimmed().isEmpty())
        body["description"] = ev["description"].toString().trimmed();
    if (!ev["colorId"].toString().isEmpty())
        body["colorId"] = ev["colorId"].toString();

    if (ev.contains("reminders")) {
        QList<int> mins;
        for (const QVariant &v : ev["reminders"].toList())
            if (!mins.contains(v.toInt()) && v.toInt() >= 0 && v.toInt() <= 40320)
                mins << v.toInt();
        std::sort(mins.begin(), mins.end());
        QJsonArray ov;
        for (int m : mins.mid(0, 5)) // Google admite como máximo 5
            ov << QJsonObject{{"method", "popup"}, {"minutes", m}};
        body["reminders"] = QJsonObject{{"useDefault", false}, {"overrides", ov}};
    }

    QJsonArray files;
    for (const QString &url : ev["attachments"].toStringList())
        if (url.startsWith("http"))
            files << QJsonObject{{"fileUrl", url.trimmed()}};
    if (!files.isEmpty())
        body["attachments"] = files;

    if (ev["free"].toBool() || birthday)
        body["transparency"] = "transparent";
    const QString vis = birthday ? QStringLiteral("private") : ev["visibility"].toString();
    if (!vis.isEmpty() && vis != "default")
        body["visibility"] = vis;
    if (birthday) {
        body["eventType"] = "birthday";
        body["birthdayProperties"] = QJsonObject{{"type", "birthday"}};
    }

    QStringList params;
    if (meet)
        params << "conferenceDataVersion=1";
    if (!files.isEmpty())
        params << "supportsAttachments=true";
    if (!attendees.isEmpty())
        params << "sendUpdates=all"; // los invitados reciben el correo de Google
    const QUrl url(QString(kCalApi) + "/calendars/" + enc(calId) + "/events"
                   + (params.isEmpty() ? QString() : "?" + params.join('&')));

    m_saving = true;
    emit stateChanged();
    api("POST", url, body, [this, url, body, birthday](int status, const QJsonObject &) {
        if (status == 200 || !birthday || status != 400) {
            finishSave(status == 200);
            return;
        }
        // Si la cuenta no admite eventType "birthday", se crea como evento anual normal
        QJsonObject plain = body;
        plain.remove("eventType");
        plain.remove("birthdayProperties");
        api("POST", url, plain, [this](int st, const QJsonObject &) { finishSave(st == 200); });
    });
}

void GCal::addTask(const QVariantMap &t)
{
    const QString title = t["title"].toString().trimmed();
    const QDate d = QDate::fromString(t["date"].toString(), Qt::ISODate);
    if (title.isEmpty() || !d.isValid()) {
        setError("El recordatorio necesita título y fecha");
        emit saveFailed(m_error);
        return;
    }
    QString listId = t["listId"].toString();
    if (listId.isEmpty())
        listId = "@default";
    QJsonObject body{{"title", title}, {"due", d.startOfDay(QTimeZone::UTC).toString(Qt::ISODate)}};
    if (!t["notes"].toString().trimmed().isEmpty())
        body["notes"] = t["notes"].toString().trimmed();
    m_saving = true;
    emit stateChanged();
    api("POST", QUrl(QString(kTasksApi) + "/lists/" + enc(listId) + "/tasks"), body,
        [this](int status, const QJsonObject &) { finishSave(status == 200); });
}

void GCal::freeBusy(const QStringList &emails, const QString &date)
{
    const QDate d = QDate::fromString(date, Qt::ISODate);
    QJsonArray items;
    for (const QString &m : emails)
        items << QJsonObject{{"id", m}};
    if (!d.isValid() || items.isEmpty()) {
        emit freeBusyReady({});
        return;
    }
    const QJsonObject body{{"timeMin", d.startOfDay().toUTC().toString(Qt::ISODate)},
                           {"timeMax", d.addDays(1).startOfDay().toUTC().toString(Qt::ISODate)},
                           {"items", items}};
    api("POST", QUrl(QString(kCalApi) + "/freeBusy"), body, [this, emails](int status, const QJsonObject &json) {
        QVariantList out;
        const QJsonObject cals = json["calendars"].toObject();
        for (const QString &m : emails) {
            const QJsonObject c = cals[m].toObject();
            QStringList busy;
            for (const auto &b : c["busy"].toArray()) {
                const QDateTime s = QDateTime::fromString(b.toObject()["start"].toString(), Qt::ISODate).toLocalTime();
                const QDateTime e = QDateTime::fromString(b.toObject()["end"].toString(), Qt::ISODate).toLocalTime();
                busy << s.toString("HH:mm") + "–" + e.toString("HH:mm");
            }
            const bool error = status != 200 || !c["errors"].toArray().isEmpty();
            out << QVariantMap{{"email", m}, {"error", error},
                               {"busy", error ? QStringLiteral("Su agenda no es visible para ti")
                                        : busy.isEmpty() ? QStringLiteral("Libre todo el día")
                                                         : "Ocupado " + busy.join(", ")}};
        }
        emit freeBusyReady(out);
    });
}

void GCal::deleteEvent(const QString &calendarId, const QString &eventId)
{
    api("DELETE", QUrl(QString(kCalApi) + "/calendars/" + enc(calendarId) + "/events/" + enc(eventId)), {},
        [this, calendarId, eventId](int status, const QJsonObject &) {
            if (status == 204 || status == 200 || status == 410) {
                m_events.removeIf([&](const Event &e) { return e.id == eventId && e.calId == calendarId; });
                ++m_revision;
                saveCache();
                emit eventsChanged();
                updateNext();
            }
        });
}

void GCal::completeTask(const QString &listId, const QString &taskId)
{
    api("PATCH", QUrl(QString(kTasksApi) + "/lists/" + enc(listId) + "/tasks/" + enc(taskId)),
        QJsonObject{{"status", "completed"}}, [this, taskId](int status, const QJsonObject &) {
            if (status == 200) {
                m_tasks.removeIf([&](const Task &t) { return t.id == taskId; });
                ++m_revision;
                saveCache();
                emit eventsChanged();
            }
        });
}

void GCal::openUrl(const QString &url) const
{
    if (!url.isEmpty())
        QDesktopServices::openUrl(QUrl(url));
}

// ===================================================================== avisos
void GCal::checkReminders()
{
    const QDateTime now = QDateTime::currentDateTime();
    const qint64 nowS = now.toSecsSinceEpoch();
    bool changed = false;
    const QLocale loc;

    for (const Event &e : std::as_const(m_events)) {
        for (int m : e.reminders) {
            const QDateTime t = e.start.addSecs(-qint64(m) * 60);
            // Se avisa desde la hora del recordatorio hasta que empieza el evento
            // (mínimo 15 min de margen: cubre arranques y vueltas de suspensión)
            if (t > now || now >= std::max(e.start, t.addSecs(15 * 60)))
                continue;
            const QString key = e.calId + "|" + e.id + "|" + QString::number(e.start.toSecsSinceEpoch()) + "|" + QString::number(m);
            if (m_notified.contains(key))
                continue;
            m_notified.insert(key, t.toSecsSinceEpoch());
            changed = true;

            QString when;
            const qint64 mins = (now.secsTo(e.start) + 59) / 60;
            if (e.allDay)
                when = e.start.date() == now.date() ? "Hoy, todo el día"
                                                    : loc.toString(e.start.date(), "dddd d 'de' MMMM") + ", todo el día";
            else if (mins <= 0)
                when = "Ahora · " + e.start.toString("HH:mm") + " – " + e.end.toString("HH:mm");
            else if (mins < 60)
                when = QStringLiteral("En %1 min · ").arg(mins) + e.start.toString("HH:mm") + " – " + e.end.toString("HH:mm");
            else
                when = (e.start.date() == now.date() ? QStringLiteral("Hoy") : loc.toString(e.start.date(), "ddd d MMM"))
                       + " · " + e.start.toString("HH:mm") + " – " + e.end.toString("HH:mm");
            QString body = when;
            if (!e.location.isEmpty())
                body += "\n" + e.location;
            notify(e.title, body, e.link);
        }
    }
    // Recordatorios (Google Tasks): a la hora configurada del día en que vencen
    for (const Task &t : std::as_const(m_tasks)) {
        const QDateTime at(t.due, QTime(m_taskHour, 0));
        if (at > now || t.due != now.date())
            continue;
        const QString key = "task|" + t.id + "|" + t.due.toString(Qt::ISODate);
        if (m_notified.contains(key))
            continue;
        m_notified.insert(key, at.toSecsSinceEpoch());
        changed = true;
        notify(t.title, "Recordatorio para hoy" + (t.notes.isEmpty() ? QString() : "\n" + t.notes.left(200)), t.link);
    }
    // Olvidar avisos de hace más de 3 días
    for (auto it = m_notified.begin(); it != m_notified.end();) {
        if (nowS - it.value() > 3 * 86400) {
            it = m_notified.erase(it);
            changed = true;
        } else {
            ++it;
        }
    }
    if (changed)
        saveNotified();
}

void GCal::notify(const QString &title, const QString &body, const QString &url)
{
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                                    "org.freedesktop.Notifications", "Notify");
    QVariantMap hints;
    hints["urgency"] = QVariant::fromValue<uchar>(1);
    hints["desktop-entry"] = QString("qtbar");
    QStringList actions;
    if (!url.isEmpty())
        actions << "default" << "Abrir en Google Calendar";
    m << QString("Calendario") << uint(0) << QString("x-office-calendar") << title << body << actions << hints << int(-1);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(m), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this, w, url] {
        QDBusPendingReply<uint> r = *w;
        if (!r.isError() && !url.isEmpty()) {
            m_notifUrls.insert(r.value(), url);
            if (m_notifUrls.size() > 50)
                m_notifUrls.erase(m_notifUrls.begin());
        }
        w->deleteLater();
    });
    if (!m_sound.trimmed().isEmpty())
        QProcess::startDetached("/bin/sh", {"-c", m_sound});
}

// ====================================================================== caché
void GCal::saveCache() const
{
    QJsonArray cals, events, tasks;
    for (const Calendar &c : m_cals) {
        QJsonArray d;
        for (int m : c.defaults)
            d << m;
        cals << QJsonObject{{"id", c.id}, {"name", c.name}, {"color", c.color}, {"role", c.role},
                            {"primary", c.primary}, {"defaults", d}};
    }
    for (const Event &e : m_events) {
        QJsonArray r;
        for (int m : e.reminders)
            r << m;
        events << QJsonObject{{"id", e.id}, {"cal", e.calId}, {"title", e.title}, {"loc", e.location},
                              {"desc", e.description}, {"link", e.link}, {"color", e.color}, {"meet", e.meet},
                              {"start", e.start.toString(Qt::ISODateWithMs)}, {"end", e.end.toString(Qt::ISODateWithMs)},
                              {"allDay", e.allDay}, {"edit", e.canEdit}, {"rem", r}};
    }
    for (const Task &t : m_tasks)
        tasks << QJsonObject{{"id", t.id}, {"list", t.listId}, {"title", t.title}, {"notes", t.notes},
                             {"link", t.link}, {"due", t.due.toString(Qt::ISODate)}};
    QDir().mkpath(QFileInfo(cachePath()).absolutePath());
    QFile f(cachePath());
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return;
    f.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    f.write(QJsonDocument(QJsonObject{{"calendars", cals}, {"events", events}, {"tasks", tasks},
                                      {"from", m_from.toString(Qt::ISODate)}, {"to", m_to.toString(Qt::ISODate)},
                                      {"synced", double(m_lastSync.toSecsSinceEpoch())}})
                .toJson(QJsonDocument::Compact));
}

void GCal::loadCache()
{
    if (!linked())
        return;
    QFile f(cachePath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    for (const auto &v : o["calendars"].toArray()) {
        const QJsonObject c = v.toObject();
        Calendar cal{c["id"].toString(), c["name"].toString(), c["color"].toString(), c["role"].toString(),
                     c["primary"].toBool(), {}};
        for (const auto &m : c["defaults"].toArray())
            cal.defaults << m.toInt();
        m_cals << cal;
    }
    for (const auto &v : o["events"].toArray()) {
        const QJsonObject j = v.toObject();
        Event e;
        e.id = j["id"].toString();
        e.calId = j["cal"].toString();
        e.title = j["title"].toString();
        e.location = j["loc"].toString();
        e.description = j["desc"].toString();
        e.link = j["link"].toString();
        e.color = j["color"].toString();
        e.meet = j["meet"].toString();
        e.start = QDateTime::fromString(j["start"].toString(), Qt::ISODateWithMs).toLocalTime();
        e.end = QDateTime::fromString(j["end"].toString(), Qt::ISODateWithMs).toLocalTime();
        e.allDay = j["allDay"].toBool();
        e.canEdit = j["edit"].toBool();
        for (const auto &m : j["rem"].toArray())
            e.reminders << m.toInt();
        m_events << e;
    }
    for (const auto &v : o["tasks"].toArray()) {
        const QJsonObject j = v.toObject();
        m_tasks << Task{j["id"].toString(), j["list"].toString(), j["title"].toString(), j["notes"].toString(),
                        j["link"].toString(), QDate::fromString(j["due"].toString(), Qt::ISODate)};
    }
    sortEvents();
    m_from = QDate::fromString(o["from"].toString(), Qt::ISODate);
    m_to = QDate::fromString(o["to"].toString(), Qt::ISODate);
    if (o["synced"].toDouble() > 0)
        m_lastSync = QDateTime::fromSecsSinceEpoch(qint64(o["synced"].toDouble()));
    ++m_revision;
}

void GCal::loadNotified()
{
    QFile f(notifiedPath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    for (auto it = o.begin(); it != o.end(); ++it)
        m_notified.insert(it.key(), qint64(it.value().toDouble()));
}

void GCal::saveNotified() const
{
    QJsonObject o;
    for (auto it = m_notified.begin(); it != m_notified.end(); ++it)
        o[it.key()] = double(it.value());
    QDir().mkpath(QFileInfo(notifiedPath()).absolutePath());
    QFile f(notifiedPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
}
