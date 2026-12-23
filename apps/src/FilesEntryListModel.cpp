// SPDX-License-Identifier: GPL-3.0-or-later
#include "FilesEntryListModel.h"

#include <QSet>
#include <algorithm>

FilesEntryListModel::FilesEntryListModel(QObject *parent)
    : QAbstractListModel(parent) {}

int FilesEntryListModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) {
        return 0;
    }
    return static_cast<int>(m_rows.size());
}

QVariant FilesEntryListModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= static_cast<int>(m_rows.size())) {
        return {};
    }
    const EntryRow &row = m_rows[static_cast<size_t>(index.row())];
    switch (role) {
    case ModelDataRole:
        return row.data;
    case KeyRole:
        return row.key;
    case NameRole:
        return row.data.value(QStringLiteral("name"));
    case PathRole:
        return row.data.value(QStringLiteral("path"));
    case IsDirRole: {
        const QVariant v = row.data.value(QStringLiteral("isDir"));
        if (v.isValid() && !v.isNull()) {
            return v.toBool();
        }
        return row.data.value(QStringLiteral("kind"))
                   .toString()
                   .compare(QStringLiteral("folder"), Qt::CaseInsensitive) == 0;
    }
    case SizeRole: {
        const QVariant v = row.data.value(QStringLiteral("sizeBytes"));
        if (v.isValid() && !v.isNull()) {
            return v;
        }
        return row.data.value(QStringLiteral("size"));
    }
    case KindRole:
        return row.data.value(QStringLiteral("kind"));
    case MtimeRole: {
        const QVariant epoch = row.data.value(QStringLiteral("mtimeEpoch"));
        if (epoch.isValid() && !epoch.isNull()) {
            return epoch;
        }
        const QVariant text = row.data.value(QStringLiteral("mtimeText"));
        if (text.isValid() && !text.isNull()) {
            return text;
        }
        return row.data.value(QStringLiteral("mtime"));
    }
    default:
        return {};
    }
}

QHash<int, QByteArray> FilesEntryListModel::roleNames() const {
    return {
        {ModelDataRole, "modelData"},
        {KeyRole, "entryKey"},
        {NameRole, "name"},
        {PathRole, "path"},
        {IsDirRole, "isDir"},
        {SizeRole, "size"},
        {KindRole, "kind"},
        {MtimeRole, "mtime"},
    };
}

QString FilesEntryListModel::extractKey(const QVariantMap &entry, int fallbackIndex) {
    const QVariant idVal = entry.value(QStringLiteral("id"));
    if (idVal.isValid() && !idVal.toString().isEmpty()) {
        return idVal.toString();
    }
    const QString path = entry.value(QStringLiteral("path")).toString();
    if (!path.isEmpty()) {
        return path;
    }
    const QString inner = entry.value(QStringLiteral("innerPath")).toString();
    if (!inner.isEmpty()) {
        return inner;
    }
    const QString name = entry.value(QStringLiteral("name")).toString();
    if (!name.isEmpty()) {
        return name;
    }
    return QStringLiteral("__row_%1").arg(fallbackIndex);
}

void FilesEntryListModel::clear() {
    if (m_rows.empty()) {
        return;
    }
    beginRemoveRows(QModelIndex(), 0, static_cast<int>(m_rows.size()) - 1);
    m_rows.clear();
    endRemoveRows();
    emit countChanged();
}

QVariantMap FilesEntryListModel::get(int index) const {
    if (index < 0 || index >= static_cast<int>(m_rows.size())) {
        return {};
    }
    return m_rows[static_cast<size_t>(index)].data;
}

void FilesEntryListModel::setEntries(const QVariantList &entries) {
    const int oldCount = static_cast<int>(m_rows.size());

    std::vector<EntryRow> next;
    next.reserve(static_cast<size_t>(entries.size()));
    QSet<QString> nextKeys;
    nextKeys.reserve(entries.size());

    for (int i = 0; i < entries.size(); ++i) {
        const QVariantMap map = entries.at(i).toMap();
        QString key = extractKey(map, i);
        if (nextKeys.contains(key)) {
            key = QStringLiteral("%1#%2").arg(key).arg(i);
        }
        nextKeys.insert(key);
        next.push_back(EntryRow{std::move(key), map});
    }

    if (next.empty()) {
        clear();
        return;
    }

    // Fast path: empty -> populated in a single batch insert.
    if (m_rows.empty()) {
        beginInsertRows(QModelIndex(), 0, static_cast<int>(next.size()) - 1);
        m_rows = std::move(next);
        endInsertRows();
        emit countChanged();
        return;
    }

    // Phase 1: remove keys no longer present (coalesced contiguous spans from back to front).
    int i = static_cast<int>(m_rows.size()) - 1;
    while (i >= 0) {
        if (!nextKeys.contains(m_rows[static_cast<size_t>(i)].key)) {
            int spanEnd = i;
            while (i > 0 && !nextKeys.contains(m_rows[static_cast<size_t>(i - 1)].key)) {
                --i;
            }
            beginRemoveRows(QModelIndex(), i, spanEnd);
            m_rows.erase(m_rows.begin() + i, m_rows.begin() + spanEnd + 1);
            endRemoveRows();
        }
        --i;
    }

    // Phase 2: align remaining rows, update changed payloads in-place, and insert new rows.
    for (int targetIdx = 0; targetIdx < static_cast<int>(next.size()); ++targetIdx) {
        const EntryRow &want = next[static_cast<size_t>(targetIdx)];
        if (targetIdx < static_cast<int>(m_rows.size()) &&
            m_rows[static_cast<size_t>(targetIdx)].key == want.key) {
            if (m_rows[static_cast<size_t>(targetIdx)].data != want.data) {
                m_rows[static_cast<size_t>(targetIdx)].data = want.data;
                const QModelIndex idx = index(targetIdx, 0);
                emit dataChanged(idx, idx);
            }
            continue;
        }

        int existingIdx = -1;
        for (int search = targetIdx + 1; search < static_cast<int>(m_rows.size()); ++search) {
            if (m_rows[static_cast<size_t>(search)].key == want.key) {
                existingIdx = search;
                break;
            }
        }

        if (existingIdx >= 0) {
            beginMoveRows(QModelIndex(), existingIdx, existingIdx, QModelIndex(), targetIdx);
            EntryRow moved = std::move(m_rows[static_cast<size_t>(existingIdx)]);
            m_rows.erase(m_rows.begin() + existingIdx);
            m_rows.insert(m_rows.begin() + targetIdx, std::move(moved));
            endMoveRows();

            if (m_rows[static_cast<size_t>(targetIdx)].data != want.data) {
                m_rows[static_cast<size_t>(targetIdx)].data = want.data;
                const QModelIndex idx = index(targetIdx, 0);
                emit dataChanged(idx, idx);
            }
        } else {
            beginInsertRows(QModelIndex(), targetIdx, targetIdx);
            m_rows.insert(m_rows.begin() + targetIdx, want);
            endInsertRows();
        }
    }

    if (static_cast<int>(m_rows.size()) != oldCount) {
        emit countChanged();
    }
}
