#pragma once
#include <QHash>
#include <QLocalSocket>
#include <QObject>
#include <QTimer>
#include <QVariant>

// Reemplaza getactivews / getfocusedws / geturgentws / getwindow.sh:
// un solo cliente del socket de eventos de Hyprland, sin procesos externos.
class Hyprland : public QObject {
    Q_OBJECT
    // ids de workspaces existentes (con ventanas o visibles)
    Q_PROPERTY(QVariantList workspaces READ workspaces NOTIFY workspacesChanged)
    // workspace con el foco global (monitor enfocado)
    Q_PROPERTY(int focusedWorkspace READ focusedWorkspace NOTIFY workspacesChanged)
    // monitor enfocado
    Q_PROPERTY(QString focusedMonitor READ focusedMonitor NOTIFY workspacesChanged)
    // nombre de monitor -> id del workspace visible en él
    Q_PROPERTY(QVariantMap monitorWorkspaces READ monitorWorkspaces NOTIFY workspacesChanged)
    // ids de workspaces con ventanas urgentes
    Q_PROPERTY(QVariantList urgentWorkspaces READ urgentWorkspaces NOTIFY urgentChanged)
    Q_PROPERTY(QString activeClass READ activeClass NOTIFY activeWindowChanged)
    Q_PROPERTY(QString activeTitle READ activeTitle NOTIFY activeWindowChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)

public:
    explicit Hyprland(QObject *parent = nullptr);

    QVariantList workspaces() const { return m_workspaces; }
    int focusedWorkspace() const { return m_focusedWorkspace; }
    QString focusedMonitor() const { return m_focusedMonitor; }
    QVariantMap monitorWorkspaces() const { return m_monitorWorkspaces; }
    QVariantList urgentWorkspaces() const;
    QString activeClass() const { return m_activeClass; }
    QString activeTitle() const { return m_activeTitle; }
    bool connected() const { return m_events.state() == QLocalSocket::ConnectedState; }

    Q_INVOKABLE void dispatch(const QString &args);
    Q_INVOKABLE void switchWorkspace(int id) { dispatch(QStringLiteral("workspace %1").arg(id)); }

signals:
    void workspacesChanged();
    void urgentChanged();
    void activeWindowChanged();
    void connectedChanged();
    void monitorsChanged(); // monitoradded / monitorremoved

private:
    QByteArray request(const QByteArray &cmd) const;
    void connectEvents();
    void onEventData();
    void handleEvent(const QString &name, const QString &data);
    void refreshWorkspaces();
    void refreshActiveWindow();
    static QString normAddr(QString a);

    QString m_dir;
    QLocalSocket m_events;
    QByteArray m_buffer;
    QTimer m_reconnect;
    QTimer m_wsDebounce;
    QTimer m_winDebounce;

    QVariantList m_workspaces;
    int m_focusedWorkspace = 1;
    QString m_focusedMonitor;
    QVariantMap m_monitorWorkspaces;
    QHash<QString, int> m_urgent; // address -> workspace id
    QString m_activeClass;
    QString m_activeTitle;

private:
    bool luaDispatch();
    int m_luaDispatch = -1;   // -1 sin detectar, 0 hyprlang, 1 Lua (>= 0.57)
};
