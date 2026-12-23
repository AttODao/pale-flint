// SPDX-License-Identifier: GPL-3.0-or-later
#include "SingleInstanceServer.h"

#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QLocalSocket>

SingleInstanceServer::SingleInstanceServer(QObject *parent)
    : QObject(parent) {
    connect(&m_server, &QLocalServer::newConnection, this, &SingleInstanceServer::handleNewConnection);
}

SingleInstanceServer::~SingleInstanceServer() {
    close();
}

bool SingleInstanceServer::tryForwardToRunning(const QString &socketPath, const QString &appName,
                                               const QString &action, const QString &arg, int timeoutMs) {
    if (socketPath.trimmed().isEmpty()) {
        return false;
    }
    QLocalSocket sock;
    sock.connectToServer(socketPath);
    if (!sock.waitForConnected(timeoutMs)) {
        return false;
    }

    QJsonObject req;
    req.insert(QStringLiteral("target"), appName);
    req.insert(QStringLiteral("action"), action);
    req.insert(QStringLiteral("arg"), arg);
    QJsonArray args;
    if (!arg.isEmpty()) {
        args.append(arg);
    }
    req.insert(QStringLiteral("args"), args);

    QByteArray line = QJsonDocument(req).toJson(QJsonDocument::Compact);
    line.append('\n');
    if (sock.write(line) < 0 || !sock.waitForBytesWritten(timeoutMs)) {
        return false;
    }
    sock.waitForReadyRead(timeoutMs);
    sock.disconnectFromServer();
    return true;
}

bool SingleInstanceServer::listen(const QString &socketPath) {
    close();
    if (socketPath.trimmed().isEmpty()) {
        return false;
    }
    m_socketPath = socketPath.trimmed();
    QLocalServer::removeServer(m_socketPath);
    m_server.setSocketOptions(QLocalServer::UserAccessOption);
    if (!m_server.listen(m_socketPath)) {
        m_socketPath.clear();
        return false;
    }
    QFile::setPermissions(m_socketPath, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    return true;
}

void SingleInstanceServer::close() {
    if (m_server.isListening()) {
        m_server.close();
    }
    if (!m_socketPath.isEmpty()) {
        QFile::remove(m_socketPath);
        m_socketPath.clear();
    }
}

void SingleInstanceServer::handleNewConnection() {
    while (QLocalSocket *client = m_server.nextPendingConnection()) {
        auto *buf = new QByteArray();
        connect(client, &QLocalSocket::readyRead, this, [this, client, buf]() {
            buf->append(client->readAll());
            const qsizetype nl = buf->indexOf('\n');
            if (nl < 0) {
                return;
            }
            const QByteArray line = buf->left(nl).trimmed();
            buf->remove(0, nl + 1);

            QJsonParseError err{};
            const QJsonDocument doc = QJsonDocument::fromJson(line, &err);
            if (err.error != QJsonParseError::NoError || !doc.isObject()) {
                client->write("{\"ok\":false,\"error\":\"invalid json\"}\n");
                client->flush();
                client->disconnectFromServer();
                return;
            }

            const QJsonObject obj = doc.object();
            const QString action = obj.value(QStringLiteral("action")).toString().trimmed().toLower();
            QString arg = obj.value(QStringLiteral("arg")).toString();
            if (arg.isEmpty() && obj.value(QStringLiteral("args")).isArray()) {
                const QJsonArray arr = obj.value(QStringLiteral("args")).toArray();
                if (!arr.isEmpty()) {
                    arg = arr.at(0).toString();
                }
            }

            if (action != QLatin1String("open") && action != QLatin1String("toggle") &&
                action != QLatin1String("close")) {
                client->write("{\"ok\":false,\"error\":\"unknown action\"}\n");
                client->flush();
                client->disconnectFromServer();
                return;
            }

            client->write("{\"ok\":true}\n");
            client->flush();
            if (client->state() == QLocalSocket::ConnectedState && client->bytesToWrite() > 0) {
                client->waitForBytesWritten(200);
            }
            if (client->state() == QLocalSocket::ConnectedState) {
                client->disconnectFromServer();
            }
            emit commandReceived(action, arg);
        });
        connect(client, &QLocalSocket::disconnected, client, [client, buf]() {
            delete buf;
            client->deleteLater();
        });
    }
}
