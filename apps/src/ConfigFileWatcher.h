// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QFileSystemWatcher>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

// Native Qt QFileSystemWatcher + atomic file I/O helper for standalone apps,
// replacing Quickshell.Io.FileView so standalone apps have zero Quickshell dependencies.
class ConfigFileWatcher : public QObject {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QString path READ path WRITE setPath NOTIFY pathChanged)
    Q_PROPERTY(bool watching READ watching NOTIFY watchingChanged)

public:
    explicit ConfigFileWatcher(QObject *parent = nullptr);

    QString path() const { return m_path; }
    void setPath(const QString &path);

    bool watching() const { return m_watching; }

    Q_INVOKABLE QString readText(const QString &filePath) const;
    Q_INVOKABLE bool writeTextAtomic(const QString &filePath, const QString &content, bool restrictMode0600 = true);

signals:
    void pathChanged();
    void watchingChanged();
    void fileChanged(QString path);

private slots:
    void onWatcherFileChanged(const QString &changedPath);
    void onWatcherDirectoryChanged(const QString &dirPath);
    void emitDebouncedChange();

private:
    void updateWatches();

    QFileSystemWatcher m_watcher;
    QTimer m_debounceTimer;
    QString m_path;
    QString m_parentDir;
    bool m_watching = false;
};
