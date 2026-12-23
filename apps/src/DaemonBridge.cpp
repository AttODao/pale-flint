// SPDX-License-Identifier: GPL-3.0-or-later
#include "DaemonBridge.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>

DaemonBridge::DaemonBridge(QObject *parent)
    : QObject(parent), m_socketPath(defaultSocketPath()) {
    m_reconnectTimer.setSingleShot(true);
    connect(&m_reconnectTimer, &QTimer::timeout, this, &DaemonBridge::handleReconnectTimer);

    connect(&m_socket, &QLocalSocket::connected, this, &DaemonBridge::handleConnected);
    connect(&m_socket, &QLocalSocket::disconnected, this, &DaemonBridge::handleDisconnected);
    connect(&m_socket, &QLocalSocket::readyRead, this, &DaemonBridge::handleReadyRead);
    connect(&m_socket, &QLocalSocket::errorOccurred, this, &DaemonBridge::handleSocketError);

    if (!m_socketPath.isEmpty()) {
        QTimer::singleShot(0, this, &DaemonBridge::connectToDaemon);
    }
}

DaemonBridge::~DaemonBridge() {
    m_autoReconnect = false;
    m_reconnectTimer.stop();
    if (m_socket.state() != QLocalSocket::UnconnectedState) {
        m_socket.abort();
    }
}

QString DaemonBridge::defaultSocketPath() {
    const QString overridePath = qEnvironmentVariable("PALE_FLINTD_SOCK").trimmed();
    if (!overridePath.isEmpty()) {
        return overridePath;
    }
    const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR").trimmed();
    if (!xdg.isEmpty()) {
        return xdg + QStringLiteral("/pale-flintd.sock");
    }
    return {};
}

void DaemonBridge::setSocketPath(const QString &path) {
    const QString trimmed = path.trimmed();
    if (m_socketPath == trimmed) {
        return;
    }
    m_socketPath = trimmed;
    emit socketPathChanged();
    if (!m_userDisconnected && !m_socketPath.isEmpty()) {
        disconnectFromDaemon();
        m_userDisconnected = false;
        connectToDaemon();
    }
}

void DaemonBridge::setAutoReconnect(bool enabled) {
    if (m_autoReconnect == enabled) {
        return;
    }
    m_autoReconnect = enabled;
    emit autoReconnectChanged();
    if (!m_autoReconnect) {
        m_reconnectTimer.stop();
    } else if (!m_connected && !m_userDisconnected) {
        scheduleReconnect();
    }
}

void DaemonBridge::setSubscribedTopics(const QStringList &topics) {
    if (m_subscribedTopics == topics) {
        return;
    }
    m_subscribedTopics = topics;
    emit subscribedTopicsChanged();
    if (m_connected) {
        sendSubscriptions();
    }
}

void DaemonBridge::connectToDaemon() {
    m_userDisconnected = false;
    m_reconnectTimer.stop();
    if (m_socketPath.isEmpty()) {
        setLastError(QStringLiteral("socket path is empty"));
        return;
    }
    if (m_socket.state() == QLocalSocket::ConnectedState ||
        m_socket.state() == QLocalSocket::ConnectingState) {
        return;
    }
    m_readBuffer.clear();
    m_socket.connectToServer(m_socketPath);
}

void DaemonBridge::disconnectFromDaemon() {
    m_userDisconnected = true;
    m_reconnectTimer.stop();
    if (m_socket.state() != QLocalSocket::UnconnectedState) {
        m_socket.disconnectFromServer();
    }
    setConnected(false);
}

int DaemonBridge::request(const QString &method, const QVariantMap &params) {
    if (!m_connected || method.trimmed().isEmpty()) {
        return -1;
    }
    const int reqId = m_nextId++;
    QJsonObject obj;
    obj.insert(QStringLiteral("id"), reqId);
    obj.insert(QStringLiteral("method"), method.trimmed());
    obj.insert(QStringLiteral("params"), QJsonObject::fromVariantMap(params));

    QByteArray line = QJsonDocument(obj).toJson(QJsonDocument::Compact);
    line.append('\n');
    const qint64 written = m_socket.write(line);
    if (written < 0) {
        setLastError(m_socket.errorString());
        return -1;
    }
    m_socket.flush();
    return reqId;
}

int DaemonBridge::cancel(const QString &jobId) {
    QVariantMap params;
    params.insert(QStringLiteral("jobId"), jobId);
    return request(QStringLiteral("files.job.cancel"), params);
}

void DaemonBridge::handleConnected() {
    m_reconnectAttempt = 0;
    m_reconnectTimer.stop();
    setLastError(QString());
    setConnected(true);
    sendSubscriptions();
}

void DaemonBridge::handleDisconnected() {
    setConnected(false);
    if (m_autoReconnect && !m_userDisconnected) {
        scheduleReconnect();
    }
}

void DaemonBridge::handleSocketError(QLocalSocket::LocalSocketError) {
    setLastError(m_socket.errorString());
    setConnected(false);
    if (m_autoReconnect && !m_userDisconnected) {
        scheduleReconnect();
    }
}

void DaemonBridge::handleReconnectTimer() {
    if (!m_connected && !m_userDisconnected && !m_socketPath.isEmpty()) {
        m_socket.abort();
        m_socket.connectToServer(m_socketPath);
    }
}

void DaemonBridge::scheduleReconnect() {
    if (m_reconnectTimer.isActive() || m_socketPath.isEmpty()) {
        return;
    }
    static constexpr int kBackoffMs[] = {300, 1000, 3000, 5000};
    const int idx = std::min(m_reconnectAttempt, 3);
    ++m_reconnectAttempt;
    m_reconnectTimer.start(kBackoffMs[idx]);
}

void DaemonBridge::sendSubscriptions() {
    if (!m_connected || m_subscribedTopics.isEmpty()) {
        return;
    }
    QVariantMap params;
    params.insert(QStringLiteral("topics"), m_subscribedTopics);
    request(QStringLiteral("daemon.subscribe"), params);
}

void DaemonBridge::handleReadyRead() {
    m_readBuffer.append(m_socket.readAll());
    while (true) {
        const qsizetype nl = m_readBuffer.indexOf('\n');
        if (nl < 0) {
            break;
        }
        const QByteArray line = m_readBuffer.left(nl).trimmed();
        m_readBuffer.remove(0, nl + 1);
        if (!line.isEmpty()) {
            processLine(line);
        }
    }
}

void DaemonBridge::processLine(const QByteArray &line) {
    QJsonParseError err{};
    const QJsonDocument doc = QJsonDocument::fromJson(line, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        return;
    }
    const QJsonObject obj = doc.object();
    if (obj.contains(QStringLiteral("event"))) {
        const QString ev = obj.value(QStringLiteral("event")).toString();
        const QVariantMap data = obj.value(QStringLiteral("data")).toObject().toVariantMap();
        emit eventReceived(ev, data);
        return;
    }
    if (obj.contains(QStringLiteral("id"))) {
        const int id = obj.value(QStringLiteral("id")).toInt(0);
        const bool ok = obj.value(QStringLiteral("ok")).toBool(false);
        const QVariantMap data = obj.value(QStringLiteral("data")).toObject().toVariantMap();
        const QString errMsg = obj.value(QStringLiteral("error")).toString();
        emit responseReceived(id, ok, data, errMsg);
    }
}

void DaemonBridge::setConnected(bool value) {
    if (m_connected == value) {
        return;
    }
    m_connected = value;
    emit connectedChanged();
}

void DaemonBridge::setLastError(const QString &err) {
    if (m_lastError == err) {
        return;
    }
    m_lastError = err;
    emit lastErrorChanged();
}
