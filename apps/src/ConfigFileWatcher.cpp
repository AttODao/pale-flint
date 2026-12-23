// SPDX-License-Identifier: GPL-3.0-or-later
#include "ConfigFileWatcher.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>

ConfigFileWatcher::ConfigFileWatcher(QObject *parent)
    : QObject(parent) {
    m_debounceTimer.setSingleShot(true);
    m_debounceTimer.setInterval(40);
    connect(&m_debounceTimer, &QTimer::timeout, this, &ConfigFileWatcher::emitDebouncedChange);
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, &ConfigFileWatcher::onWatcherFileChanged);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &ConfigFileWatcher::onWatcherDirectoryChanged);
}

void ConfigFileWatcher::setPath(const QString &path) {
    const QString cleaned = path.trimmed();
    if (m_path == cleaned) {
        return;
    }
    m_path = cleaned;
    emit pathChanged();
    updateWatches();
}

void ConfigFileWatcher::updateWatches() {
    if (!m_watcher.files().isEmpty()) {
        m_watcher.removePaths(m_watcher.files());
    }
    if (!m_watcher.directories().isEmpty()) {
        m_watcher.removePaths(m_watcher.directories());
    }

    bool ok = false;
    m_parentDir.clear();
    if (!m_path.isEmpty()) {
        const QFileInfo fi(m_path);
        const QString dirPath = fi.absolutePath();
        if (!dirPath.isEmpty() && QDir(dirPath).exists()) {
            m_parentDir = dirPath;
            ok = m_watcher.addPath(dirPath) || ok;
        }
        if (fi.exists()) {
            ok = m_watcher.addPath(fi.absoluteFilePath()) || ok;
        }
    }

    if (m_watching != ok) {
        m_watching = ok;
        emit watchingChanged();
    }
}

void ConfigFileWatcher::onWatcherFileChanged(const QString &) {
    // Re-add watch after atomic replace (rename unlinks old inode).
    updateWatches();
    m_debounceTimer.start();
}

void ConfigFileWatcher::onWatcherDirectoryChanged(const QString &) {
    if (m_path.isEmpty()) {
        return;
    }
    const QFileInfo fi(m_path);
    if (fi.exists()) {
        const QString absPath = fi.absoluteFilePath();
        if (!m_watcher.files().contains(absPath)) {
            m_watcher.addPath(absPath);
        }
        m_debounceTimer.start();
    }
}

void ConfigFileWatcher::emitDebouncedChange() {
    if (!m_path.isEmpty()) {
        emit fileChanged(m_path);
    }
}

QString ConfigFileWatcher::readText(const QString &filePath) const {
    const QString target = filePath.trimmed();
    if (target.isEmpty()) {
        return {};
    }
    QFile f(target);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        return {};
    }
    return QString::fromUtf8(f.readAll());
}

bool ConfigFileWatcher::writeTextAtomic(const QString &filePath, const QString &content, bool restrictMode0600) {
    const QString target = filePath.trimmed();
    if (target.isEmpty()) {
        return false;
    }
    const QFileInfo fi(target);
    QDir dir = fi.absoluteDir();
    if (!dir.exists() && !dir.mkpath(QStringLiteral("."))) {
        return false;
    }

    QSaveFile out(target);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        return false;
    }
    if (restrictMode0600) {
        out.setPermissions(QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    }
    const QByteArray bytes = content.toUtf8();
    if (out.write(bytes) != bytes.size()) {
        out.cancelWriting();
        return false;
    }
    if (!out.commit()) {
        return false;
    }
    if (restrictMode0600) {
        QFile::setPermissions(target, QFileDevice::ReadOwner | QFileDevice::WriteOwner);
    }
    return true;
}
