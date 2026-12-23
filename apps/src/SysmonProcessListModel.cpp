// SPDX-License-Identifier: GPL-3.0-or-later
#include "SysmonProcessListModel.h"

#include <QSet>

SysmonProcessListModel::SysmonProcessListModel(QObject *parent)
    : QAbstractListModel(parent) {}

int SysmonProcessListModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) {
        return 0;
    }
    return static_cast<int>(m_rows.size());
}

QVariant SysmonProcessListModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= static_cast<int>(m_rows.size())) {
        return {};
    }
    const ProcRow &row = m_rows[static_cast<size_t>(index.row())];
    switch (role) {
    case ModelDataRole:
        return row.data;
    case PidRole:
        return row.pid;
    case NameRole:
        return row.data.value(QStringLiteral("name"));
    case CpuPercentRole:
        return row.data.value(QStringLiteral("cpuPercent"));
    case RssBytesRole:
        return row.data.value(QStringLiteral("rssBytes"));
    case KindRole:
        return row.data.value(QStringLiteral("kind"));
    default:
        return {};
    }
}

QHash<int, QByteArray> SysmonProcessListModel::roleNames() const {
    return {
        {ModelDataRole, "modelData"},
        {PidRole, "pid"},
        {NameRole, "name"},
        {CpuPercentRole, "cpuPercent"},
        {RssBytesRole, "rssBytes"},
        {KindRole, "kind"},
    };
}

void SysmonProcessListModel::clear() {
    if (m_rows.empty()) {
        return;
    }
    beginRemoveRows(QModelIndex(), 0, static_cast<int>(m_rows.size()) - 1);
    m_rows.clear();
    endRemoveRows();
    emit countChanged();
}

QVariantMap SysmonProcessListModel::get(int index) const {
    if (index < 0 || index >= static_cast<int>(m_rows.size())) {
        return {};
    }
    return m_rows[static_cast<size_t>(index)].data;
}

void SysmonProcessListModel::setProcesses(const QVariantList &processes) {
    const int oldCount = static_cast<int>(m_rows.size());

    std::vector<ProcRow> next;
    next.reserve(static_cast<size_t>(processes.size()));
    QSet<qint64> nextPids;
    nextPids.reserve(processes.size());

    for (int i = 0; i < processes.size(); ++i) {
        const QVariantMap map = processes.at(i).toMap();
        const qint64 pid = map.value(QStringLiteral("pid")).toLongLong();
        if (pid <= 0 || nextPids.contains(pid)) {
            continue;
        }
        nextPids.insert(pid);
        next.push_back(ProcRow{pid, map});
    }

    if (next.empty()) {
        clear();
        return;
    }

    if (m_rows.empty()) {
        beginInsertRows(QModelIndex(), 0, static_cast<int>(next.size()) - 1);
        m_rows = std::move(next);
        endInsertRows();
        emit countChanged();
        return;
    }

    // Phase 1: remove exited PIDs in coalesced spans.
    int i = static_cast<int>(m_rows.size()) - 1;
    while (i >= 0) {
        if (!nextPids.contains(m_rows[static_cast<size_t>(i)].pid)) {
            int spanEnd = i;
            while (i > 0 && !nextPids.contains(m_rows[static_cast<size_t>(i - 1)].pid)) {
                --i;
            }
            beginRemoveRows(QModelIndex(), i, spanEnd);
            m_rows.erase(m_rows.begin() + i, m_rows.begin() + spanEnd + 1);
            endRemoveRows();
        }
        --i;
    }

    // Phase 2: update existing PIDs in-place, move if re-sorted, insert new PIDs.
    for (int targetIdx = 0; targetIdx < static_cast<int>(next.size()); ++targetIdx) {
        const ProcRow &want = next[static_cast<size_t>(targetIdx)];
        if (targetIdx < static_cast<int>(m_rows.size()) &&
            m_rows[static_cast<size_t>(targetIdx)].pid == want.pid) {
            if (m_rows[static_cast<size_t>(targetIdx)].data != want.data) {
                m_rows[static_cast<size_t>(targetIdx)].data = want.data;
                const QModelIndex idx = index(targetIdx, 0);
                emit dataChanged(idx, idx);
            }
            continue;
        }

        int existingIdx = -1;
        for (int search = targetIdx + 1; search < static_cast<int>(m_rows.size()); ++search) {
            if (m_rows[static_cast<size_t>(search)].pid == want.pid) {
                existingIdx = search;
                break;
            }
        }

        if (existingIdx >= 0) {
            beginMoveRows(QModelIndex(), existingIdx, existingIdx, QModelIndex(), targetIdx);
            ProcRow moved = std::move(m_rows[static_cast<size_t>(existingIdx)]);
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
