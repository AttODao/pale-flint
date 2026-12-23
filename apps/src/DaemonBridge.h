// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QByteArray>
#include <QLocalSocket>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// Out-of-process NDJSON QLocalSocket client for pale-flintd ($XDG_RUNTIME_DIR/pale-flintd.sock).
// Strictly out-of-process — zero Go CGO.
class DaemonBridge : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString socketPath READ socketPath WRITE setSocketPath NOTIFY socketPathChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(bool autoReconnect READ autoReconnect WRITE setAutoReconnect NOTIFY autoReconnectChanged)
    Q_PROPERTY(QStringList subscribedTopics READ subscribedTopics WRITE setSubscribedTopics NOTIFY subscribedTopicsChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    explicit DaemonBridge(QObject *parent = nullptr);
    ~DaemonBridge() override;

    QString socketPath() const { return m_socketPath; }
    void setSocketPath(const QString &path);

    bool connected() const { return m_connected; }

    bool autoReconnect() const { return m_autoReconnect; }
    void setAutoReconnect(bool enabled);

    QStringList subscribedTopics() const { return m_subscribedTopics; }
    void setSubscribedTopics(const QStringList &topics);

    QString lastError() const { return m_lastError; }

    Q_INVOKABLE void connectToDaemon();
    Q_INVOKABLE void disconnectFromDaemon();
    Q_INVOKABLE int request(const QString &method, const QVariantMap &params = QVariantMap());
    Q_INVOKABLE int cancel(const QString &jobId);

signals:
    void socketPathChanged();
    void connectedChanged();
    void autoReconnectChanged();
    void subscribedTopicsChanged();
    void lastErrorChanged();
    void responseReceived(int id, bool ok, QVariantMap data, QString error);
    void eventReceived(QString event, QVariantMap data);

private slots:
    void handleConnected();
    void handleDisconnected();
    void handleReadyRead();
    void handleSocketError(QLocalSocket::LocalSocketError err);
    void handleReconnectTimer();

private:
    static QString defaultSocketPath();
    void setConnected(bool value);
    void setLastError(const QString &err);
    void scheduleReconnect();
    void sendSubscriptions();
    void processLine(const QByteArray &line);

    QLocalSocket m_socket;
    QTimer m_reconnectTimer;
    QByteArray m_readBuffer;
    QString m_socketPath;
    QStringList m_subscribedTopics;
    QString m_lastError;
    bool m_connected = false;
    bool m_autoReconnect = true;
    bool m_userDisconnected = false;
    int m_nextId = 1;
    int m_reconnectAttempt = 0;
};
