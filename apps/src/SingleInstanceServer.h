// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QLocalServer>
#include <QObject>
#include <QString>

// Per-app single-instance Unix domain socket server ($XDG_RUNTIME_DIR/pale-flint-<app>.sock).
// Accepts NDJSON commands from pale-flint-ctl or secondary invocations:
//   {"target":"files","action":"open|toggle|close","args":["..."]}
//   {"action":"open|toggle|close","arg":"..."}
class SingleInstanceServer : public QObject {
    Q_OBJECT

public:
    explicit SingleInstanceServer(QObject *parent = nullptr);
    ~SingleInstanceServer() override;

    // Attempts to forward an action to an already-running instance.
    // Returns true if an existing instance accepted the command.
    static bool tryForwardToRunning(const QString &socketPath, const QString &appName,
                                    const QString &action, const QString &arg, int timeoutMs = 800);

    bool listen(const QString &socketPath);
    void close();
    QString socketPath() const { return m_socketPath; }

signals:
    void commandReceived(QString action, QString arg);

private slots:
    void handleNewConnection();

private:
    QLocalServer m_server;
    QString m_socketPath;
};
