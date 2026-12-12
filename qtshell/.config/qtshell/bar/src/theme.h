#pragma once
#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>

// Colores de pywal (~/.cache/wal/colors.json). Se recargan solos al ejecutar `wal`.
class Theme : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor background READ background NOTIFY changed)
    Q_PROPERTY(QColor foreground READ foreground NOTIFY changed)
    Q_PROPERTY(QColor color0 READ color0 NOTIFY changed)
    Q_PROPERTY(QColor color1 READ color1 NOTIFY changed)
    Q_PROPERTY(QColor color2 READ color2 NOTIFY changed)
    Q_PROPERTY(QColor color3 READ color3 NOTIFY changed)
    Q_PROPERTY(QColor color4 READ color4 NOTIFY changed)
    Q_PROPERTY(QColor color5 READ color5 NOTIFY changed)
    Q_PROPERTY(QColor color6 READ color6 NOTIFY changed)
    Q_PROPERTY(QColor color7 READ color7 NOTIFY changed)
    Q_PROPERTY(QColor color8 READ color8 NOTIFY changed)

public:
    explicit Theme(QObject *parent = nullptr);

    QColor background() const { return m_bg; }
    QColor foreground() const { return m_fg; }
    QColor color0() const { return m_c[0]; }
    QColor color1() const { return m_c[1]; }
    QColor color2() const { return m_c[2]; }
    QColor color3() const { return m_c[3]; }
    QColor color4() const { return m_c[4]; }
    QColor color5() const { return m_c[5]; }
    QColor color6() const { return m_c[6]; }
    QColor color7() const { return m_c[7]; }
    QColor color8() const { return m_c[8]; }

signals:
    void changed();

private:
    void load();

    QString m_path;
    QFileSystemWatcher m_watcher;
    QTimer m_debounce;
    QColor m_bg{"#101a25"}, m_fg{"#c3c5c8"};
    QColor m_c[16];
};
