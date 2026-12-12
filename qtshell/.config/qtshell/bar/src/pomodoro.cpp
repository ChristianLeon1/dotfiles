#include "pomodoro.h"

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QLocale>
#include <QJsonObject>
#include <QProcess>
#include <QSet>
#include <QStandardPaths>

static QString statePath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/qtbar/pomodoro.json";
}

Pomodoro::Pomodoro(QObject *parent) : QObject(parent)
{
    m_left = m_work;
    m_timer.setInterval(250); // varias veces por segundo para que el cambio de segundo sea puntual
    connect(&m_timer, &QTimer::timeout, this, &Pomodoro::onTick);
    load();
    loadHistory();
}

QString Pomodoro::historyPath()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation) + "/qtshell/pomodoro_history.jsonl";
}

int Pomodoro::durationOf(const QString &mode) const
{
    if (mode == QLatin1String("break"))
        return m_break;
    if (mode == QLatin1String("long_break"))
        return m_longBreak;
    return m_work;
}

int Pomodoro::remaining() const
{
    if (m_state == QLatin1String("running"))
        return qMax<qint64>(0, (QDateTime::currentDateTime().msecsTo(m_end) + 999) / 1000);
    return m_left;
}

QString Pomodoro::display() const
{
    const int r = remaining();
    return QStringLiteral("%1:%2").arg(r / 60, 2, 10, QChar('0')).arg(r % 60, 2, 10, QChar('0'));
}

double Pomodoro::progress() const
{
    const int t = total();
    return t > 0 ? 1.0 - double(remaining()) / t : 0.0;
}

void Pomodoro::setWorkTime(int s)
{
    if (s == m_work)
        return;
    const bool idle = m_state == QLatin1String("stopped") && m_mode == QLatin1String("work");
    m_work = s;
    if (idle)
        m_left = s;
    emit changed();
    emit tick();
}

void Pomodoro::toggle()
{
    if (m_state == QLatin1String("running")) {
        m_left = remaining();
        m_state = "paused";
        m_timer.stop();
    } else {
        if (m_left <= 0)
            m_left = total();
        if (m_mode == QLatin1String("work") && !m_phaseStart.isValid())
            m_phaseStart = QDateTime::currentDateTime().addSecs(-(total() - m_left));
        m_end = QDateTime::currentDateTime().addSecs(m_left);
        m_state = "running";
        m_timer.start();
    }
    save();
    emit changed();
    emit tick();
}

void Pomodoro::reset()
{
    if (m_mode == QLatin1String("work") && m_state != QLatin1String("stopped"))
        logWork(false); // sesión interrumpida (solo se guarda si pasó ≥ 1 min)
    m_phaseStart = {};
    m_timer.stop();
    m_state = "stopped";
    m_mode = "work";
    m_session = 0;
    m_left = m_work;
    save();
    emit changed();
    emit tick();
}

void Pomodoro::skip()
{
    finishPhase(false);
}

void Pomodoro::addMinutes(int min)
{
    if (m_state == QLatin1String("running")) {
        m_end = m_end.addSecs(min * 60);
        if (remaining() <= 0)
            m_end = QDateTime::currentDateTime().addSecs(60);
    } else {
        m_left = qMax(60, m_left + min * 60);
    }
    save();
    emit tick();
}

void Pomodoro::onTick()
{
    if (remaining() <= 0)
        finishPhase(true);
    else
        emit tick();
}

// Misma lógica que pomodoro.sh: N sesiones de trabajo -> descanso largo.
void Pomodoro::finishPhase(bool notifyUser)
{
    const bool wasRunning = m_state == QLatin1String("running");
    if (notifyUser && !m_sound.isEmpty())
        QProcess::startDetached("/bin/sh", {"-c", m_sound});

    if (m_mode == QLatin1String("work")) {
        logWork(notifyUser); // notifyUser = terminó sola; si no, se saltó
        ++m_session;
        if (m_session >= m_target) {
            if (notifyUser)
                notify(QStringLiteral("¡Felicidades! %1 sesiones completadas. Descanso largo de %2 min.")
                           .arg(m_session).arg(m_longBreak / 60), true);
            m_mode = "long_break";
            m_session = 0;
        } else {
            if (notifyUser)
                notify(QStringLiteral("Sesión %1 terminada. Descanso corto de %2 min.").arg(m_session).arg(m_break / 60),
                       false);
            m_mode = "break";
        }
    } else {
        if (notifyUser)
            notify(QStringLiteral("Descanso terminado. ¡A trabajar!"), true);
        m_mode = "work";
    }

    m_left = total();
    m_phaseStart = {};
    if (wasRunning) {
        m_end = QDateTime::currentDateTime().addSecs(m_left); // continúa automáticamente
        if (m_mode == QLatin1String("work"))
            m_phaseStart = QDateTime::currentDateTime();
    }
    save();
    emit changed();
    emit tick();
}

void Pomodoro::notify(const QString &body, bool critical)
{
    QDBusMessage m = QDBusMessage::createMethodCall("org.freedesktop.Notifications", "/org/freedesktop/Notifications",
                                                    "org.freedesktop.Notifications", "Notify");
    QVariantMap hints;
    hints["urgency"] = QVariant::fromValue<uchar>(critical ? 2 : 1);
    m << QString("Pomodoro") << uint(0) << QString("alarm-symbolic") << QString("Pomodoro") << body
      << QStringList() << hints << int(-1);
    QDBusConnection::sessionBus().asyncCall(m);
}

void Pomodoro::save() const
{
    QDir().mkpath(QFileInfo(statePath()).absolutePath());
    QFile f(statePath());
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return;
    QJsonObject o{{"state", m_state}, {"mode", m_mode}, {"session", m_session}, {"left", remaining()},
                  {"end", m_end.toSecsSinceEpoch()},
                  {"phaseStart", m_phaseStart.isValid() ? m_phaseStart.toSecsSinceEpoch() : 0}};
    f.write(QJsonDocument(o).toJson(QJsonDocument::Compact));
}

void Pomodoro::load()
{
    QFile f(statePath());
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    if (o.isEmpty())
        return;
    m_mode = o["mode"].toString("work");
    m_session = o["session"].toInt();
    m_left = o["left"].toInt(m_work);
    m_state = o["state"].toString("stopped");
    if (const qint64 ps = o["phaseStart"].toInteger(); ps > 0)
        m_phaseStart = QDateTime::fromSecsSinceEpoch(ps);
    if (m_state == QLatin1String("running")) {
        m_end = QDateTime::fromSecsSinceEpoch(o["end"].toInteger());
        m_timer.start(); // si ya venció, onTick pasa a la siguiente fase
    }
}

void Pomodoro::toggleExpanded()
{
    m_expanded = !m_expanded;
    emit expandedChanged();
    if (!m_expanded && m_historyVisible) {
        m_historyVisible = false;
        emit historyVisibleChanged();
    }
}

// ------------------------------------------------------------------ registro
void Pomodoro::loadHistory()
{
    m_history.clear();
    QFile f(historyPath());
    if (f.open(QIODevice::ReadOnly)) {
        for (const QByteArray &line : f.readAll().split('\n')) {
            const QJsonObject o = QJsonDocument::fromJson(line).object();
            if (o.isEmpty())
                continue;
            Entry e{QDateTime::fromString(o["start"].toString(), Qt::ISODate),
                    QDateTime::fromString(o["end"].toString(), Qt::ISODate), o["seconds"].toInt(),
                    o["completed"].toBool()};
            if (e.end.isValid())
                m_history << e;
        }
    }
    emit historyChanged();
}

void Pomodoro::logWork(bool completed)
{
    const QDateTime now = QDateTime::currentDateTime();
    const int secs = completed ? total() : elapsedInPhase();
    const QDateTime start = m_phaseStart;
    m_phaseStart = {};
    if (secs < 60)
        return;
    Entry e;
    e.end = (completed && m_end.isValid() && m_end < now) ? m_end : now;
    e.start = start.isValid() ? start : e.end.addSecs(-secs);
    e.seconds = secs;
    e.completed = completed;

    QDir().mkpath(QFileInfo(historyPath()).absolutePath());
    QFile f(historyPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Append)) {
        const QJsonObject o{{"start", e.start.toString(Qt::ISODate)}, {"end", e.end.toString(Qt::ISODate)},
                            {"seconds", e.seconds}, {"minutes", qRound(e.seconds / 60.0)},
                            {"completed", e.completed}, {"planned", total()}};
        f.write(QJsonDocument(o).toJson(QJsonDocument::Compact) + '\n');
    }
    m_history << e;
    emit historyChanged();
}

int Pomodoro::todaySessions() const
{
    const QDate today = QDate::currentDate();
    int n = 0;
    for (const Entry &e : m_history)
        n += e.completed && e.end.date() == today;
    return n;
}

int Pomodoro::todayMinutes() const
{
    const QDate today = QDate::currentDate();
    int s = 0;
    for (const Entry &e : m_history)
        if (e.end.date() == today)
            s += e.seconds;
    return s / 60;
}

int Pomodoro::totalSessions() const
{
    int n = 0;
    for (const Entry &e : m_history)
        n += e.completed;
    return n;
}

int Pomodoro::streakDays() const
{
    QSet<QDate> days;
    for (const Entry &e : m_history)
        if (e.completed)
            days.insert(e.end.date());
    QDate d = QDate::currentDate();
    if (!days.contains(d))
        d = d.addDays(-1); // hoy aún no cuenta: la racha sigue viva hasta medianoche
    int n = 0;
    while (days.contains(d)) {
        ++n;
        d = d.addDays(-1);
    }
    return n;
}

QVariantList Pomodoro::week() const
{
    const QDate today = QDate::currentDate();
    const QLocale loc;
    QVariantList out;
    for (int i = 6; i >= 0; --i) {
        const QDate d = today.addDays(-i);
        int secs = 0, sessions = 0;
        for (const Entry &e : m_history)
            if (e.end.date() == d) {
                secs += e.seconds;
                sessions += e.completed;
            }
        out << QVariantMap{{"label", loc.dayName(d.dayOfWeek(), QLocale::NarrowFormat).toUpper()},
                           {"minutes", secs / 60}, {"sessions", sessions}, {"today", i == 0}};
    }
    return out;
}

QVariantList Pomodoro::recent() const
{
    const QDate today = QDate::currentDate();
    QVariantList out;
    for (qsizetype i = m_history.size() - 1; i >= 0 && out.size() < 6; --i) {
        const Entry &e = m_history[i];
        const QString day = e.end.date() == today ? QStringLiteral("Hoy")
                          : e.end.date() == today.addDays(-1) ? QStringLiteral("Ayer")
                          : e.end.toString(QStringLiteral("dd/MM"));
        out << QVariantMap{{"day", day},
                           {"time", e.start.toString(QStringLiteral("HH:mm")) + QStringLiteral("–")
                                        + e.end.toString(QStringLiteral("HH:mm"))},
                           {"minutes", qRound(e.seconds / 60.0)}, {"completed", e.completed}};
    }
    return out;
}

QString Pomodoro::historySummary() const
{
    return QStringLiteral("hoy: %1 sesiones, %2 min | racha: %3 días | total: %4 sesiones | %5")
        .arg(todaySessions()).arg(todayMinutes()).arg(streakDays()).arg(totalSessions()).arg(historyPath());
}
