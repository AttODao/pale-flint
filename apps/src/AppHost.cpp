// SPDX-License-Identifier: GPL-3.0-or-later
#include "AppHost.h"

#include <QClipboard>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QTimer>
#include <cstdio>

AppHost::AppHost(QString appName, QString initialArg, QString shellDir,
                 bool pickerMode, QString pickerFilter, QString pickerTitle,
                 QObject *parent)
    : QObject(parent),
      m_appName(std::move(appName)),
      m_initialArg(std::move(initialArg)),
      m_shellDir(std::move(shellDir)),
      m_pickerMode(pickerMode),
      m_pickerFilter(std::move(pickerFilter)),
      m_pickerTitle(std::move(pickerTitle)) {}

QString AppHost::env(const QString &name) const {
    return qEnvironmentVariable(name.toUtf8().constData());
}

void AppHost::copyToClipboard(const QString &text) const {
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text, QClipboard::Clipboard);
    }
}

bool AppHost::sendShellIpc(const QString &target, const QString &action, const QStringList &args) const {
    QString sockPath = qEnvironmentVariable("PALE_FLINT_SOCK").trimmed();
    if (sockPath.isEmpty()) {
        const QString xdg = qEnvironmentVariable("XDG_RUNTIME_DIR").trimmed();
        if (xdg.isEmpty()) {
            return false;
        }
        sockPath = xdg + QStringLiteral("/pale-flint.sock");
    }

    QLocalSocket sock;
    sock.connectToServer(sockPath);
    if (!sock.waitForConnected(250)) {
        return false;
    }

    QJsonObject req;
    req.insert(QStringLiteral("target"), target);
    req.insert(QStringLiteral("action"), action);
    QJsonArray arr;
    for (const QString &a : args) {
        arr.append(a);
    }
    req.insert(QStringLiteral("args"), arr);

    QByteArray line = QJsonDocument(req).toJson(QJsonDocument::Compact);
    line.append('\n');
    if (sock.write(line) < 0 || !sock.waitForBytesWritten(250)) {
        return false;
    }
    sock.waitForReadyRead(250);
    sock.disconnectFromServer();
    return true;
}

void AppHost::quit() const {
    QTimer::singleShot(0, QCoreApplication::instance(), &QCoreApplication::quit);
}

void AppHost::finishPick(const QString &path) {
    if (m_pickCompleted) {
        return;
    }
    m_pickCompleted = true;
    const QByteArray out = (path + QLatin1Char('\n')).toUtf8();
    std::fwrite(out.constData(), 1, static_cast<size_t>(out.size()), stdout);
    std::fflush(stdout);
    emit pickFinished(path);
    QTimer::singleShot(0, QCoreApplication::instance(), []() { QCoreApplication::exit(0); });
}

void AppHost::cancelPick() {
    if (m_pickCompleted) {
        return;
    }
    m_pickCompleted = true;
    emit pickCancelled();
    QTimer::singleShot(0, QCoreApplication::instance(), []() { QCoreApplication::exit(1); });
}

void AppHost::dispatchCommand(const QString &action, const QString &arg) {
    if (action == QLatin1String("open")) {
        emit openRequested(arg);
    } else if (action == QLatin1String("toggle")) {
        emit toggleRequested(arg);
    } else if (action == QLatin1String("close")) {
        emit closeRequested();
        quit();
    }
}
