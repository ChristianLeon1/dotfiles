#pragma once
#include <QDBusServiceWatcher>
#include <QObject>
#include <QVariantMap>

// Reemplaza spotify.py: escucha MPRIS por D-Bus (sin sondeo cada segundo).
class Media : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString text READ text NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed) // Playing | Paused | Stopped | ""
    Q_PROPERTY(QString artist READ artist NOTIFY changed)
    Q_PROPERTY(QString title READ title NOTIFY changed)
    Q_PROPERTY(bool available READ available NOTIFY changed)

public:
    explicit Media(const QString &player = QStringLiteral("spotify"), QObject *parent = nullptr);

    QString text() const;
    QString status() const { return m_status; }
    QString artist() const { return m_artist; }
    QString title() const { return m_title; }
    bool available() const { return m_available; }

    Q_INVOKABLE void playPause() { call("PlayPause"); }
    Q_INVOKABLE void next() { call("Next"); }
    Q_INVOKABLE void previous() { call("Previous"); }

signals:
    void changed();

private slots:
    void onPropertiesChanged(const QString &iface, const QVariantMap &changed, const QStringList &invalidated);

private:
    void fetch();
    void apply(const QVariantMap &props);
    void call(const char *method);

    QString m_service;
    QDBusServiceWatcher m_watcher;
    bool m_available = false;
    QString m_status, m_artist, m_title;
};
