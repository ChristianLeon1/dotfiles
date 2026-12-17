#pragma once
#include <QDateTime>
#include <QHash>
#include <QJsonObject>
#include <QObject>
#include <QPointer>
#include <QTimer>
#include <QVariant>
#include <functional>

class QNetworkAccessManager;
class QTcpServer;

// Calendario de Google para la barra (clic derecho en el reloj).
//  - Vinculación OAuth 2.0 (app de escritorio, redirección a 127.0.0.1 + PKCE).
//    Credenciales del cliente: ~/.config/qtshell/google_client.json (el JSON que
//    descarga Google Cloud Console). Token: ~/.local/share/qtshell/google_token.json (0600).
//  - Eventos de todos los calendarios visibles + tareas de Google Tasks (recordatorios).
//  - Crear eventos / recordatorios, borrar eventos, completar tareas.
//  - Notificaciones (D-Bus) según los recordatorios emergentes de cada evento.
//  - Caché en ~/.cache/qtbar/gcal.json: se ve el calendario aunque no haya red.
class GCal : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool visible READ visible WRITE setVisible NOTIFY visibleChanged)
    Q_PROPERTY(bool configured READ configured NOTIFY stateChanged)   // existe google_client.json
    Q_PROPERTY(bool linked READ linked NOTIFY stateChanged)           // hay refresh token
    Q_PROPERTY(bool linking READ linking NOTIFY stateChanged)         // esperando al navegador
    Q_PROPERTY(bool syncing READ syncing NOTIFY stateChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
    Q_PROPERTY(QString lastSync READ lastSync NOTIFY stateChanged)    // "HH:mm" o ""
    Q_PROPERTY(int revision READ revision NOTIFY eventsChanged)       // cambia con cada dato nuevo
    Q_PROPERTY(QVariantList calendars READ calendars NOTIFY eventsChanged) // [{id, name, color}] editables
    Q_PROPERTY(QVariantMap nextEvent READ nextEvent NOTIFY nextChanged)    // próximo evento de hoy
    Q_PROPERTY(QVariantList taskLists READ taskLists NOTIFY eventsChanged)  // [{id, name}]
    Q_PROPERTY(bool saving READ saving NOTIFY stateChanged)                // creando evento/tarea
    Q_PROPERTY(QString systemTimeZone READ systemTimeZone CONSTANT)        // p. ej. America/Mexico_City
    Q_PROPERTY(QString clientPath READ clientPath CONSTANT)
    Q_PROPERTY(int syncMinutes READ syncMinutes WRITE setSyncMinutes NOTIFY configChanged)
    Q_PROPERTY(int taskHour MEMBER m_taskHour NOTIFY configChanged)          // hora del aviso de tareas
    Q_PROPERTY(int defaultReminder MEMBER m_defaultReminder NOTIFY configChanged) // min, eventos nuevos
    Q_PROPERTY(QString soundCmd MEMBER m_sound NOTIFY configChanged)         // sonido de los avisos ("" = ninguno)

public:
    explicit GCal(QObject *parent = nullptr);

    bool visible() const { return m_visible; }
    void setVisible(bool v);
    bool configured() const;
    bool linked() const { return !m_refresh.isEmpty(); }
    bool linking() const { return m_server != nullptr; }
    bool syncing() const { return m_syncing; }
    QString error() const { return m_error; }
    QString lastSync() const;
    int revision() const { return m_revision; }
    QVariantList calendars() const;
    QVariantMap nextEvent() const { return m_next; }
    QVariantList taskLists() const;
    bool saving() const { return m_saving; }
    static QString systemTimeZone();
    static QString clientPath();
    int syncMinutes() const { return m_syncMinutes; }
    void setSyncMinutes(int m);

    Q_INVOKABLE void toggle() { setVisible(!m_visible); }
    Q_INVOKABLE void newItem(const QString &kind) { setVisible(true); emit newRequested(kind); } // event|task|birthday
    Q_INVOKABLE void link();
    Q_INVOKABLE void cancelLink();
    Q_INVOKABLE void unlink();
    Q_INVOKABLE void sync();
    Q_INVOKABLE void setViewMonth(int year, int month);            // month 1-12
    Q_INVOKABLE QVariantList monthGrid(int year, int month) const;  // 42 celdas (lunes primero)
    Q_INVOKABLE QVariantList dayItems(int year, int month, int day) const;
    // ev: {type "event"|"birthday", calendarId, title, allDay,
    //      startDate/endDate "yyyy-MM-dd", startTime/endTime "HH:mm", timeZone (IANA),
    //      recurrence [RRULE...], attendees [email], meet (bool), location, description,
    //      colorId "1".."11" ("" = del calendario), reminders [min] (sin clave = predeterminados),
    //      attachments [url de Drive], free (bool: mostrar como disponible), visibility}
    // Al terminar emite saved() o saveFailed(msg).
    Q_INVOKABLE void addEvent(const QVariantMap &ev);
    // t: {title, date "yyyy-MM-dd", notes, listId ("" = lista predeterminada)}
    Q_INVOKABLE void addTask(const QVariantMap &t);
    // Disponibilidad de otras personas ese día ("Ver agendas") -> freeBusyReady
    Q_INVOKABLE void freeBusy(const QStringList &emails, const QString &date);
    Q_INVOKABLE void deleteEvent(const QString &calendarId, const QString &eventId);
    Q_INVOKABLE void completeTask(const QString &listId, const QString &taskId);
    Q_INVOKABLE void openUrl(const QString &url) const;
    QString todaySummary() const; // para `qtbar msg calendar today`

signals:
    void visibleChanged();
    void stateChanged();
    void eventsChanged();
    void nextChanged();
    void configChanged();
    void saved();
    void newRequested(const QString &kind);
    void saveFailed(const QString &message);
    void freeBusyReady(const QVariantList &people); // [{email, busy, error}]

private slots:
    void onActionInvoked(uint id, const QString &action);

private:
    struct Event {
        QString id, calId, title, location, description, link, color, meet;
        QDateTime start, end;
        bool allDay = false;
        bool canEdit = false;
        QList<int> reminders; // minutos antes (emergentes)
    };
    struct Task {
        QString id, listId, title, notes, link;
        QDate due;
    };
    struct TaskList {
        QString id, name;
    };
    struct Calendar {
        QString id, name, color, role;
        bool primary = false;
        QList<int> defaults;
    };
    using Reply = std::function<void(int status, const QJsonObject &json)>;

    // OAuth
    bool loadClient(QString *id, QString *secret) const;
    void loadToken();
    void saveToken() const;
    void withToken(std::function<void(bool)> cb);
    void exchangeCode(const QString &code);
    void api(const QByteArray &verb, const QUrl &url, const QJsonObject &body, Reply cb, bool retried = false);
    void setError(const QString &e);

    // Sincronización
    void fetchEvents(int gen, const Calendar &cal, const QString &pageToken);
    void fetchTasks(int gen);
    void finishPart(int gen);
    void sortEvents();
    void finishSave(bool ok);
    void window(QDate *from, QDate *to) const;
    Event parseEvent(const QJsonObject &o, const Calendar &cal) const;

    // Avisos
    void checkReminders();
    void notify(const QString &title, const QString &body, const QString &url);
    void updateNext();
    void loadCache();
    void saveCache() const;
    void loadNotified();
    void saveNotified() const;

    QNetworkAccessManager *m_net;
    QPointer<QTcpServer> m_server;
    QString m_verifier, m_state, m_redirect;
    QString m_access, m_refresh;
    QDateTime m_expiry;
    bool m_refreshing = false;
    QList<std::function<void(bool)>> m_waiters;

    bool m_visible = false;
    bool m_syncing = false, m_resync = false;
    int m_gen = 0, m_pending = 0;
    QString m_error;
    QDateTime m_lastSync;
    int m_revision = 0;
    int m_viewYear = 0, m_viewMonth = 0;
    QDate m_from, m_to;               // ventana descargada [from, to)
    QDate m_newFrom, m_newTo;         // ventana de la sincronización en curso

    QList<Calendar> m_cals, m_newCals;
    QList<Event> m_events, m_newEvents;
    QList<Task> m_tasks, m_newTasks;
    QList<TaskList> m_lists, m_newLists;
    bool m_saving = false;
    QVariantMap m_next;

    QTimer m_syncTimer, m_checkTimer;
    int m_syncMinutes = 5, m_taskHour = 9, m_defaultReminder = 10;
    QString m_sound;
    QHash<QString, qint64> m_notified;     // clave -> instante del aviso
    QHash<uint, QString> m_notifUrls;      // id de notificación -> enlace
};
