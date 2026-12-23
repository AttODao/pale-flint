// SPDX-License-Identifier: GPL-3.0-or-later
#include "ProcessRunner.h"

#include <QProcessEnvironment>

ProcessRunner::ProcessRunner(QObject *parent)
    : QObject(parent) {}

ProcessRunner::~ProcessRunner() {
    for (auto it = m_jobs.begin(); it != m_jobs.end(); ++it) {
        if (it->proc) {
            it->proc->kill();
            it->proc->waitForFinished(500);
            it->proc->deleteLater();
        }
    }
    m_jobs.clear();
}

int ProcessRunner::start(const QString &program, const QStringList &args, const QVariantMap &envOverrides) {
    if (program.trimmed().isEmpty()) {
        return -1;
    }

    const int runId = m_nextId++;
    auto *proc = new QProcess(this);
    if (!envOverrides.isEmpty()) {
        QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
        for (auto it = envOverrides.cbegin(); it != envOverrides.cend(); ++it) {
            env.insert(it.key(), it.value().toString());
        }
        proc->setProcessEnvironment(env);
    }

    RunningJob job;
    job.proc = proc;
    m_jobs.insert(runId, job);

    connect(proc, &QProcess::readyReadStandardOutput, this, [this, runId]() {
        auto it = m_jobs.find(runId);
        if (it == m_jobs.end() || !it->proc) {
            return;
        }
        const QByteArray chunk = it->proc->readAllStandardOutput();
        it->stdoutAll.append(chunk);
        it->stdoutLineBuf.append(chunk);
        while (true) {
            const qsizetype nl = it->stdoutLineBuf.indexOf('\n');
            if (nl < 0) {
                break;
            }
            const QByteArray line = it->stdoutLineBuf.left(nl);
            it->stdoutLineBuf.remove(0, nl + 1);
            emit stdoutLine(runId, QString::fromUtf8(line));
        }
    });

    connect(proc, &QProcess::readyReadStandardError, this, [this, runId]() {
        auto it = m_jobs.find(runId);
        if (it == m_jobs.end() || !it->proc) {
            return;
        }
        it->stderrAll.append(it->proc->readAllStandardError());
    });

    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this, runId](int exitCode, QProcess::ExitStatus status) {
        auto it = m_jobs.find(runId);
        if (it == m_jobs.end()) {
            return;
        }
        if (it->proc) {
            const QByteArray remOut = it->proc->readAllStandardOutput();
            if (!remOut.isEmpty()) {
                it->stdoutAll.append(remOut);
                it->stdoutLineBuf.append(remOut);
            }
            it->stderrAll.append(it->proc->readAllStandardError());
            if (!it->stdoutLineBuf.isEmpty()) {
                emit stdoutLine(runId, QString::fromUtf8(it->stdoutLineBuf));
            }
            it->proc->deleteLater();
        }
        const QString outStr = QString::fromUtf8(it->stdoutAll);
        const QString errStr = QString::fromUtf8(it->stderrAll);
        m_jobs.erase(it);
        const int effectiveCode = (status == QProcess::NormalExit) ? exitCode : -1;
        emit finished(runId, effectiveCode, outStr, errStr);
    });

    connect(proc, &QProcess::errorOccurred, this, [this, runId](QProcess::ProcessError err) {
        if (err != QProcess::FailedToStart) {
            return;
        }
        auto it = m_jobs.find(runId);
        if (it == m_jobs.end()) {
            return;
        }
        const QString errStr = it->proc ? it->proc->errorString() : QStringLiteral("failed to start");
        if (it->proc) {
            it->proc->deleteLater();
        }
        m_jobs.erase(it);
        emit finished(runId, -1, QString(), errStr);
    });

    proc->start(program, args);
    return runId;
}

void ProcessRunner::killProcess(int runId) {
    auto it = m_jobs.find(runId);
    if (it == m_jobs.end() || !it->proc) {
        return;
    }
    it->proc->terminate();
}
