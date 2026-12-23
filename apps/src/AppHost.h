// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QObject>
#include <QString>
#include <QStringList>

// Host bridge exposed to PaleFlint.Native standalone app entrypoints as `AppHost`.
class AppHost : public QObject {
    Q_OBJECT

    Q_PROPERTY(QString appName READ appName CONSTANT)
    Q_PROPERTY(QString initialArg READ initialArg CONSTANT)
    Q_PROPERTY(QString shellDir READ shellDir CONSTANT)

public:
    AppHost(QString appName, QString initialArg, QString shellDir, QObject *parent = nullptr);

    QString appName() const { return m_appName; }
    QString initialArg() const { return m_initialArg; }
    QString shellDir() const { return m_shellDir; }

    Q_INVOKABLE QString env(const QString &name) const;
    Q_INVOKABLE void copyToClipboard(const QString &text) const;
    Q_INVOKABLE bool sendShellIpc(const QString &target, const QString &action,
                                  const QStringList &args = QStringList()) const;
    Q_INVOKABLE void quit() const;

public slots:
    void dispatchCommand(const QString &action, const QString &arg);

signals:
    void openRequested(QString arg);
    void toggleRequested(QString arg);
    void closeRequested();

private:
    QString m_appName;
    QString m_initialArg;
    QString m_shellDir;
};
