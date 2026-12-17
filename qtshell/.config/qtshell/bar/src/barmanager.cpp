#include "barmanager.h"

#include <LayerShellQt/Window>
#include <QGuiApplication>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QScreen>

using LSW = LayerShellQt::Window;

BarManager::BarManager(QQmlEngine *engine, const QString &qmlDir, QObject *parent)
    : QObject(parent), m_engine(engine), m_dir(qmlDir)
{
    // En Wayland el nombre de la salida (xdg-output) puede llegar un instante
    // después de screenAdded: sincronizamos con un pequeño retardo.
    m_syncTimer.setSingleShot(true);
    m_syncTimer.setInterval(150);
    connect(&m_syncTimer, &QTimer::timeout, this, &BarManager::sync);

    m_popupHide.setSingleShot(true);
    m_popupHide.setInterval(300);
    connect(&m_popupHide, &QTimer::timeout, this, [this] {
        if (m_popupHeld || m_popup.isEmpty())
            return;
        m_popup.clear();
        emit popupChanged();
        if (m_popupWin)
            m_popupWin->setVisible(false);
    });

    connect(qGuiApp, &QGuiApplication::screenAdded, this, [this](QScreen *) { m_syncTimer.start(); });
    connect(qGuiApp, &QGuiApplication::screenRemoved, this, [this](QScreen *s) {
        forget(s); // antes de que Qt mueva las ventanas a otra pantalla
        m_syncTimer.start();
    });
}

QQmlComponent *BarManager::load(const QString &file)
{
    auto *c = new QQmlComponent(m_engine, QUrl::fromLocalFile(m_dir + "/" + file), QQmlComponent::PreferSynchronous, this);
    if (c->isError()) {
        for (const auto &e : c->errors())
            qCritical().noquote() << e.toString();
        qFatal("qtbar: no se pudo cargar %s", qPrintable(file));
    }
    return c;
}

void BarManager::start()
{
    m_barComponent = load("Bar.qml");
    m_sidebarComponent = load("Sidebar.qml");
    m_panelComponent = load("PomodoroPanel.qml");
    m_popupComponent = load("InfoPopup.qml");
    m_calendarComponent = load("CalendarPanel.qml");
    sync();
}

QStringList BarManager::screens() const
{
    QStringList out;
    for (QScreen *s : QGuiApplication::screens())
        if (!s->name().isEmpty())
            out << s->name();
    return out;
}

QString BarManager::primaryScreen() const
{
    const QStringList list = screens();
    QString wanted;
    if (QObject *cfg = m_engine->singletonInstance<QObject *>("QtBar", "Config"))
        wanted = cfg->property("primaryMonitor").toString();
    if (list.contains(wanted))
        return wanted;
    return list.value(0);
}

QString BarManager::sidebarScreen() const
{
    const QString primary = primaryScreen();
    for (const QString &s : screens())
        if (s != primary)
            return s; // con 2+ monitores la sidebar va en la secundaria
    return primary;
}

QScreen *BarManager::screenByName(const QString &name) const
{
    for (QScreen *s : QGuiApplication::screens())
        if (s->name() == name)
            return s;
    return nullptr;
}

void BarManager::sync()
{
    const QList<QScreen *> current = QGuiApplication::screens();
    for (auto it = m_bars.begin(); it != m_bars.end();) {
        if (!current.contains(it.key()) || it.value().isNull()) {
            if (it.value())
                it.value()->deleteLater();
            it = m_bars.erase(it);
        } else {
            ++it;
        }
    }
    emit screensChanged(); // antes de crear: así cada barra nace sabiendo si es la principal
    for (QScreen *s : current)
        if (!m_bars.contains(s) && !s->name().isEmpty())
            createBar(s);
    syncSidebar();
    syncPanel();
    syncPopup();
    syncCalendar();
}

QQuickWindow *BarManager::create(QQmlComponent *c, QScreen *screen)
{
    QObject *obj = c->createWithInitialProperties({{"screenName", screen->name()}});
    auto *win = qobject_cast<QQuickWindow *>(obj);
    if (!win) {
        for (const auto &e : c->errors())
            qCritical().noquote() << e.toString();
        delete obj;
        return nullptr;
    }
    win->setScreen(screen);
    auto *layer = LSW::get(win);
    layer->setScreen(screen);
    layer->setKeyboardInteractivity(LSW::KeyboardInteractivityNone);
    return win;
}

void BarManager::createBar(QScreen *screen)
{
    QQuickWindow *win = create(m_barComponent, screen);
    if (!win)
        return;
    win->setWidth(screen->geometry().width());
    auto *layer = LSW::get(win);
    layer->setScope(QStringLiteral("qtbar")); // namespace para layerrule de Hyprland
    layer->setLayer(LSW::LayerTop);
    layer->setAnchors(LSW::Anchors(LSW::AnchorTop | LSW::AnchorLeft | LSW::AnchorRight));
    layer->setExclusiveZone(win->height());
    connect(win, &QWindow::heightChanged, win, [layer](int h) { layer->setExclusiveZone(h); });
    m_bars.insert(screen, win);
    win->show();
}

void BarManager::syncSidebar()
{
    bool enabled = true;
    if (QObject *cfg = m_engine->singletonInstance<QObject *>("QtBar", "Config"))
        enabled = cfg->property("sidebarEnabled").toBool();

    QScreen *target = enabled ? screenByName(sidebarScreen()) : nullptr;
    if (m_sidebar && m_sidebarOn == target)
        return;
    delete m_sidebar.data();
    m_sidebarOn = target;
    if (!target)
        return;

    QQuickWindow *win = create(m_sidebarComponent, target);
    if (!win)
        return;
    const QRect g = target->geometry();
    const int margin = win->property("screenMargin").toInt();
    win->resize(int(g.width() * win->property("widthRatio").toDouble()),
                int(g.height() * win->property("heightRatio").toDouble()));
    auto *layer = LSW::get(win);
    layer->setScope(QStringLiteral("qtbar-sidebar"));
    layer->setLayer(LSW::LayerBottom); // detrás de las ventanas, como :stacking "bg"
    layer->setAnchors(LSW::Anchors(LSW::AnchorRight));
    layer->setMargins(QMargins(0, 0, margin, 0));
    layer->setExclusiveZone(0);
    m_sidebar = win;
    win->show();
}

// Panel del pomodoro: capa flotante bajo la barra principal, a la derecha del reloj.
// Se muestra/oculta según su propiedad QML `wanted` (= Pomodoro.expanded).
void BarManager::syncPanel()
{
    QScreen *target = screenByName(primaryScreen());
    if (m_panel && m_panelOn == target)
        return;
    delete m_panel.data();
    m_panelOn = target;
    if (!target)
        return;

    QQuickWindow *win = create(m_panelComponent, target);
    if (!win)
        return;
    auto *layer = LSW::get(win);
    layer->setScope(QStringLiteral("qtbar-pomodoro"));
    layer->setLayer(LSW::LayerOverlay);
    layer->setAnchors(LSW::Anchors(LSW::AnchorTop | LSW::AnchorLeft));
    layer->setExclusiveZone(0); // se coloca debajo de la zona reservada por la barra
    m_panel = win;
    placePanel();

    auto apply = [win] { win->setVisible(win->property("wanted").toBool()); };
    connect(win, SIGNAL(wantedChanged()), this, SLOT(onPanelWanted()));
    apply();
}

void BarManager::setPanelX(int x)
{
    if (x == m_panelX)
        return;
    m_panelX = x;
    emit panelXChanged();
    placePanel();
}

void BarManager::placePanel()
{
    if (!m_panel || !m_panelOn)
        return;
    const int w = m_panelOn->geometry().width();
    int left = m_panelX >= 0 ? m_panelX : w / 2 + 70;
    left = qBound(0, left, qMax(0, w - m_panel->width() - 10));
    LSW::get(m_panel)->setMargins(QMargins(left, m_panel->property("gapTop").toInt(), 0, 0));
    if (m_panel->isVisible())
        m_panel->requestUpdate();
}

void BarManager::onPanelWanted()
{
    if (m_panel)
        m_panel->setVisible(m_panel->property("wanted").toBool());
}

void BarManager::forget(QScreen *screen)
{
    if (auto w = m_bars.take(screen))
        delete w.data();
    if (m_sidebarOn == screen) {
        delete m_sidebar.data();
        m_sidebarOn = nullptr;
    }
    if (m_panelOn == screen) {
        delete m_panel.data();
        m_panelOn = nullptr;
    }
    if (m_calendarOn == screen) {
        delete m_calendar.data();
        m_calendarOn = nullptr;
    }
    if (m_popupOn == screen) {
        delete m_popupWin.data();
        m_popupOn = nullptr;
    }
}

void BarManager::toggleSidebar()
{
    if (m_sidebar)
        m_sidebar->setVisible(!m_sidebar->isVisible());
}

// ------------------------------------------------------------ tarjeta de info
void BarManager::syncPopup()
{
    QScreen *target = screenByName(primaryScreen());
    if (m_popupWin && m_popupOn == target)
        return;
    delete m_popupWin.data();
    m_popupOn = target;
    if (!target)
        return;
    QQuickWindow *win = create(m_popupComponent, target);
    if (!win)
        return;
    auto *layer = LSW::get(win);
    layer->setScope(QStringLiteral("qtbar-popup"));
    layer->setLayer(LSW::LayerOverlay);
    layer->setAnchors(LSW::Anchors(LSW::AnchorTop | LSW::AnchorLeft));
    layer->setExclusiveZone(0);
    m_popupWin = win;
    connect(win, &QWindow::widthChanged, this, &BarManager::placePopup);
    placePopup();
}

void BarManager::placePopup()
{
    if (!m_popupWin || !m_popupOn)
        return;
    const int w = m_popupOn->geometry().width();
    const int left = qBound(10, m_popupX - m_popupWin->width() / 2, qMax(10, w - m_popupWin->width() - 10));
    LSW::get(m_popupWin)->setMargins(QMargins(left, m_popupWin->property("gapTop").toInt(), 0, 0));
    if (m_popupWin->isVisible())
        m_popupWin->requestUpdate();
}

void BarManager::showPopup(const QString &kind, int x)
{
    m_popupHide.stop();
    m_popupX = x;
    if (kind != m_popup) {
        m_popup = kind;
        emit popupChanged();
    }
    placePopup();
    if (m_popupWin && !m_popupWin->isVisible())
        m_popupWin->setVisible(true);
}

void BarManager::hidePopup()
{
    m_popupHide.start();
}

void BarManager::holdPopup(bool hold)
{
    m_popupHeld = hold;
    if (hold)
        m_popupHide.stop();
    else
        m_popupHide.start();
}

// ------------------------------------------------------------ calendario
// Panel del calendario (clic derecho en el reloj): centrado bajo la barra principal.
// Pide el teclado "a demanda" para poder escribir en el formulario de eventos.
void BarManager::syncCalendar()
{
    QScreen *target = screenByName(primaryScreen());
    if (m_calendar && m_calendarOn == target)
        return;
    delete m_calendar.data();
    m_calendarOn = target;
    if (!target)
        return;
    QQuickWindow *win = create(m_calendarComponent, target);
    if (!win)
        return;
    auto *layer = LSW::get(win);
    layer->setScope(QStringLiteral("qtbar-calendar"));
    layer->setLayer(LSW::LayerOverlay);
    layer->setAnchors(LSW::Anchors(LSW::AnchorTop)); // solo arriba = centrado en horizontal
    layer->setMargins(QMargins(0, win->property("gapTop").toInt(), 0, 0));
    layer->setExclusiveZone(0);
    layer->setKeyboardInteractivity(LSW::KeyboardInteractivityOnDemand);
    m_calendar = win;
    connect(win, SIGNAL(wantedChanged()), this, SLOT(onCalendarWanted()));
    onCalendarWanted();
}

void BarManager::onCalendarWanted()
{
    if (!m_calendar)
        return;
    const bool want = m_calendar->property("wanted").toBool();
    m_calendar->setVisible(want);
    if (want)
        m_calendar->requestActivate();
}
