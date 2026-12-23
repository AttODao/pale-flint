// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QHash>
#include <QObject>
#include <QProcess>
#include <QString>
#include <QStringList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Lightweight async QProcess manager for standalone apps (e.g. sysmon cleanup & fallback helpers).
class ProcessRunner : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    explicit ProcessRunner(QObject *parent = nullptr);
    ~ProcessRunner() override;

    Q_INVOKABLE int start(const QString &program, const QStringList &args = QStringList(),
                          const QVariantMap &envOverrides = QVariantMap());
    Q_INVOKABLE void killProcess(int runId);

signals:
    void stdoutLine(int runId, QString line);
    void finished(int runId, int exitCode, QString stdoutText, QString stderrText);

private:
    struct RunningJob {
        QProcess *proc = nullptr;
        QByteArray stdoutAll;
        QByteArray stdoutLineBuf;
        QByteArray stderrAll;
    };

    QHash<int, RunningJob> m_jobs;
    int m_nextId = 1;
};
