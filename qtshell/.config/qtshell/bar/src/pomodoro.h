#pragma once
#include <QDateTime>
#include <QObject>
#include <QTimer>
#include <QVariant>

// Reemplaza scripts/pomodoro.sh: sin archivos en /tmp ni `eww update`.
// Cuenta contra una hora de fin real, así que no se desfasa ni al suspender.
class Pomodoro : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString state READ state NOTIFY changed)        // stopped | running | paused
    Q_PROPERTY(QString mode READ mode NOTIFY changed)          // work | break | long_break
    Q_PROPERTY(int remaining READ remaining NOTIFY tick)       // segundos
    Q_PROPERTY(int total READ total NOTIFY changed)            // duración de la fase actual
    Q_PROPERTY(QString display READ display NOTIFY tick)       // "MM:SS"
    Q_PROPERTY(double progress READ progress NOTIFY tick)      // 0..1 transcurrido
    Q_PROPERTY(int session READ session NOTIFY changed)        // sesiones de trabajo completadas
    Q_PROPERTY(int workTime MEMBER m_work WRITE setWorkTime NOTIFY changed)
    Q_PROPERTY(int breakTime MEMBER m_break NOTIFY changed)
    Q_PROPERTY(int longBreakTime MEMBER m_longBreak NOTIFY changed)
    Q_PROPERTY(int sessionsTarget MEMBER m_target NOTIFY changed)
    Q_PROPERTY(QString soundCmd MEMBER m_sound)
    Q_PROPERTY(bool expanded MEMBER m_expanded NOTIFY expandedChanged) // controles visibles
    Q_PROPERTY(bool historyVisible MEMBER m_historyVisible NOTIFY historyVisibleChanged) // panel de registro

    // --- Registro de sesiones (~/.local/share/qtshell/pomodoro_history.jsonl)
    Q_PROPERTY(int todaySessions READ todaySessions NOTIFY historyChanged)   // completadas hoy
    Q_PROPERTY(int todayMinutes READ todayMinutes NOTIFY historyChanged)     // minutos de enfoque hoy
    Q_PROPERTY(int totalSessions READ totalSessions NOTIFY historyChanged)
    Q_PROPERTY(int streakDays READ streakDays NOTIFY historyChanged)         // días seguidos con ≥1 sesión
    Q_PROPERTY(QVariantList week READ week NOTIFY historyChanged)            // [{label, minutes, sessions, today}] x7
    Q_PROPERTY(QVariantList recent READ recent NOTIFY historyChanged)        // últimas sesiones, la más nueva primero
    Q_PROPERTY(QString historyPath READ historyPath CONSTANT)

public:
    explicit Pomodoro(QObject *parent = nullptr);
    ~Pomodoro() override { save(); }

    QString state() const { return m_state; }
    QString mode() const { return m_mode; }
    int remaining() const;
    int total() const { return durationOf(m_mode); }
    QString display() const;
    double progress() const;
    int session() const { return m_session; }
    void setWorkTime(int s);

    Q_INVOKABLE void toggle();
    Q_INVOKABLE void reset();
    Q_INVOKABLE void skip();               // pasa a la siguiente fase
    Q_INVOKABLE void addMinutes(int min);  // ajusta la fase actual (rueda del ratón)
    Q_INVOKABLE void toggleExpanded();
    Q_INVOKABLE void toggleHistory() { m_historyVisible = !m_historyVisible; emit historyVisibleChanged(); }
    QString historySummary() const;

    int todaySessions() const;
    int todayMinutes() const;
    int totalSessions() const;
    int streakDays() const;
    QVariantList week() const;
    QVariantList recent() const;
    static QString historyPath();

signals:
    void changed();
    void tick();
    void expandedChanged();
    void historyVisibleChanged();
    void historyChanged();

private:
    int durationOf(const QString &mode) const;
    void onTick();
    void finishPhase(bool notify);
    void notify(const QString &body, bool critical);
    void save() const;
    void load();
    void loadHistory();
    void logWork(bool completed); // registra la fase de trabajo actual si duró ≥ 1 min
    int elapsedInPhase() const { return total() - remaining(); }

    struct Entry { QDateTime start, end; int seconds; bool completed; };
    QList<Entry> m_history;
    QDateTime m_phaseStart; // inicio real de la fase de trabajo en curso

    QTimer m_timer;
    QString m_state = "stopped", m_mode = "work";
    QDateTime m_end;     // si running
    int m_left = 0;      // si paused/stopped (segundos)
    int m_session = 0;
    bool m_expanded = false;
    bool m_historyVisible = false;
    int m_work = 1500, m_break = 300, m_longBreak = 900, m_target = 3;
    QString m_sound = "paplay /usr/share/sounds/freedesktop/stereo/complete.oga";
};
