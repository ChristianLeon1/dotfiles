#include "theme.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>

Theme::Theme(QObject *parent)
    : QObject(parent), m_path(QDir::homePath() + "/.cache/wal/colors.json")
{
    static const char *defaults[16] = {"#101a25", "#2966aa", "#416faa", "#5678aa", "#6d81aa", "#8891aa",
                                       "#a59fa4", "#c3c5c8", "#5f6a74", "#2966aa", "#416faa", "#5678aa",
                                       "#6d81aa", "#8891aa", "#a59fa4", "#c3c5c8"};
    for (int i = 0; i < 16; ++i)
        m_c[i] = QColor(defaults[i]);

    m_debounce.setSingleShot(true);
    m_debounce.setInterval(150);
    connect(&m_debounce, &QTimer::timeout, this, &Theme::load);
    // wal reescribe el archivo (a veces lo reemplaza): vigilamos archivo y carpeta.
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, &m_debounce, qOverload<>(&QTimer::start));
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, &m_debounce, qOverload<>(&QTimer::start));
    m_watcher.addPath(QFileInfo(m_path).absolutePath());
    load();
}

void Theme::load()
{
    if (!m_watcher.files().contains(m_path) && QFile::exists(m_path))
        m_watcher.addPath(m_path);

    QFile f(m_path);
    if (!f.open(QIODevice::ReadOnly))
        return;
    const QJsonObject root = QJsonDocument::fromJson(f.readAll()).object();
    if (root.isEmpty())
        return;
    const QJsonObject special = root["special"].toObject();
    const QJsonObject colors = root["colors"].toObject();

    bool diff = false;
    auto set = [&diff](QColor &dst, const QString &v) {
        const QColor c(v);
        if (c.isValid() && c != dst) {
            dst = c;
            diff = true;
        }
    };
    set(m_bg, special["background"].toString());
    set(m_fg, special["foreground"].toString());
    for (int i = 0; i < 16; ++i)
        set(m_c[i], colors[QStringLiteral("color%1").arg(i)].toString());
    if (diff)
        emit changed();
}
