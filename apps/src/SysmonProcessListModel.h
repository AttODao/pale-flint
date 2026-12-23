// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QAbstractListModel>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>
#include <vector>

// Incremental PID-diffing C++ QAbstractListModel for Sysmon process rows.
// Emits targeted dataChanged on CPU/RSS deltas so 1-2s refreshes cause zero delegate recreation.
class SysmonProcessListModel : public QAbstractListModel {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    enum Roles {
        ModelDataRole = Qt::UserRole + 1,
        PidRole,
        NameRole,
        CpuPercentRole,
        RssBytesRole,
        KindRole,
    };
    Q_ENUM(Roles)

    explicit SysmonProcessListModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    Q_INVOKABLE void setProcesses(const QVariantList &processes);
    Q_INVOKABLE QVariantMap get(int index) const;
    Q_INVOKABLE void clear();

signals:
    void countChanged();

private:
    struct ProcRow {
        qint64 pid = 0;
        QVariantMap data;
    };

    std::vector<ProcRow> m_rows;
};
