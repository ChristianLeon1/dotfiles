#include "media.h"

#include <QDBusArgument>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QDBusPendingReply>

static const char *kPath = "/org/mpris/MediaPlayer2";
static const char *kPlayer = "org.mpris.MediaPlayer2.Player";

static QVariantMap toMap(const QVariant &v)
{
    if (v.canConvert<QDBusArgument>())
        return qdbus_cast<QVariantMap>(v.value<QDBusArgument>());
    return v.toMap();
}

static QStringList toStringList(const QVariant &v)
{
    if (v.canConvert<QDBusArgument>())
        return qdbus_cast<QStringList>(v.value<QDBusArgument>());
    if (v.typeId() == QMetaType::QString)
        return {v.toString()};
    return v.toStringList();
}

Media::Media(const QString &player, QObject *parent)
    : QObject(parent), m_service("org.mpris.MediaPlayer2." + player)
{
    auto bus = QDBusConnection::sessionBus();
    m_watcher.setConnection(bus);
    m_watcher.addWatchedService(m_service);
    m_watcher.setWatchMode(QDBusServiceWatcher::WatchForRegistration | QDBusServiceWatcher::WatchForUnregistration);
    connect(&m_watcher, &QDBusServiceWatcher::serviceRegistered, this, &Media::fetch);
    connect(&m_watcher, &QDBusServiceWatcher::serviceUnregistered, this, [this] {
        m_available = false;
        m_status.clear();
        m_artist.clear();
        m_title.clear();
        emit changed();
    });

    bus.connect(m_service, kPath, "org.freedesktop.DBus.Properties", "PropertiesChanged", this,
                SLOT(onPropertiesChanged(QString, QVariantMap, QStringList)));

    if (bus.interface()->isServiceRegistered(m_service))
        fetch();
}

QString Media::text() const
{
    if (!m_available)
        return QStringLiteral("Offline");
    QString out;
    const QString song = (m_artist.isEmpty() ? QStringLiteral("Desconocido") : m_artist) + " - "
                       + (m_title.isEmpty() ? QStringLiteral("Desconocido") : m_title);
    if (m_status == QLatin1String("Playing"))
        out = song;
    else if (m_status == QLatin1String("Paused"))
        out = "(Pausa) " + song;
    if (out.size() > 35)
        out = out.left(35) + "...";
    return out;
}

void Media::fetch()
{
    auto msg = QDBusMessage::createMethodCall(m_service, kPath, "org.freedesktop.DBus.Properties", "GetAll");
    msg << QString::fromLatin1(kPlayer);
    auto *w = new QDBusPendingCallWatcher(QDBusConnection::sessionBus().asyncCall(msg, 2000), this);
    connect(w, &QDBusPendingCallWatcher::finished, this, [this](QDBusPendingCallWatcher *w) {
        w->deleteLater();
        QDBusPendingReply<QVariantMap> r = *w;
        if (r.isError())
            return;
        m_available = true;
        apply(r.value());
    });
}

void Media::onPropertiesChanged(const QString &iface, const QVariantMap &changed, const QStringList &)
{
    if (iface != QLatin1String(kPlayer))
        return;
    m_available = true;
    apply(changed);
}

void Media::apply(const QVariantMap &props)
{
    if (props.contains("PlaybackStatus"))
        m_status = props.value("PlaybackStatus").toString();
    if (props.contains("Metadata")) {
        const QVariantMap md = toMap(props.value("Metadata"));
        m_artist = toStringList(md.value("xesam:artist")).value(0);
        m_title = md.value("xesam:title").toString();
    }
    emit changed();
}

void Media::call(const char *method)
{
    auto msg = QDBusMessage::createMethodCall(m_service, kPath, kPlayer, method);
    QDBusConnection::sessionBus().asyncCall(msg);
}
