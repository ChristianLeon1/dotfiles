#pragma once
#include <QHash>
#include <QObject>
#include <QPointer>
#include <QStringList>
#include <QTimer>
#include <QUrl>

class QQmlEngine;
class QQmlComponent;
class QQuickWindow;
class QScreen;

// Reemplaza auto_bar.sh: una barra por monitor y una sidebar (en la pantalla
// secundaria si existe, si no en la principal). Todo se recrea al conectar o
// desconectar pantallas.
class BarManager : public QObject {
    Q_OBJECT
    Q_PROPERTY(QStringList screens READ screens NOTIFY screensChanged)
    Q_PROPERTY(QString primaryScreen READ primaryScreen NOTIFY screensChanged)
    Q_PROPERTY(QString sidebarScreen READ sidebarScreen NOTIFY screensChanged)
    // X (en la pantalla principal) donde empieza la isla del pomodoro: el panel
    // de registro se alinea ahí, pegado a la derecha del reloj. Lo fija Bar.qml.
    Q_PROPERTY(int panelX READ panelX WRITE setPanelX NOTIFY panelXChanged)
    // Tarjeta de información al pasar el ratón (wifi | bluetooth | gamepad | "")
    Q_PROPERTY(QString popup READ popup NOTIFY popupChanged)

public:
    BarManager(QQmlEngine *engine, const QString &qmlDir, QObject *parent = nullptr);
    void start();
    Q_INVOKABLE void toggleSidebar();
    QStringList screens() const;
    QString primaryScreen() const;
    QString sidebarScreen() const;
    int panelX() const { return m_panelX; }
    void setPanelX(int x);
    QString popup() const { return m_popup; }
    // x = centro (en la pantalla principal) del icono sobre el que está el ratón
    Q_INVOKABLE void showPopup(const QString &kind, int x);
    Q_INVOKABLE void hidePopup();            // se cierra tras un breve retardo...
    Q_INVOKABLE void holdPopup(bool hold);   // ...salvo que el ratón esté sobre la tarjeta

signals:
    void screensChanged();
    void panelXChanged();
    void popupChanged();

private slots:
    void onPanelWanted();
    void onCalendarWanted();
    void placePopup();

private:
    void sync();
    QQmlComponent *load(const QString &file);
    QQuickWindow *create(QQmlComponent *c, QScreen *screen);
    void createBar(QScreen *screen);
    void syncSidebar();
    void syncPanel();
    void forget(QScreen *screen);
    void placePanel();
    void syncPopup();
    void syncCalendar();
    QScreen *screenByName(const QString &name) const;

    QQmlEngine *m_engine;
    QString m_dir;
    QQmlComponent *m_barComponent = nullptr;
    QQmlComponent *m_sidebarComponent = nullptr;
    QQmlComponent *m_panelComponent = nullptr;
    QPointer<QQuickWindow> m_panel;
    QScreen *m_panelOn = nullptr;
    QHash<QScreen *, QPointer<QQuickWindow>> m_bars;
    QPointer<QQuickWindow> m_sidebar;
    QScreen *m_sidebarOn = nullptr;
    QTimer m_syncTimer;
    int m_panelX = -1;
    QQmlComponent *m_calendarComponent = nullptr;
    QPointer<QQuickWindow> m_calendar;
    QScreen *m_calendarOn = nullptr;
    QQmlComponent *m_popupComponent = nullptr;
    QPointer<QQuickWindow> m_popupWin;
    QScreen *m_popupOn = nullptr;
    QString m_popup;
    int m_popupX = 0;
    bool m_popupHeld = false;
    QTimer m_popupHide;
};
