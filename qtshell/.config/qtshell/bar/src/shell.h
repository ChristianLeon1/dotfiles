#pragma once
#include <QObject>
#include <QProcess>

// Ejecuta comandos de shell sin bloquear la barra (equivalente a :onclick de eww).
class Shell : public QObject {
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE void run(const QString &cmd) const {
        if (!cmd.trimmed().isEmpty())
            QProcess::startDetached(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), cmd});
    }
};
