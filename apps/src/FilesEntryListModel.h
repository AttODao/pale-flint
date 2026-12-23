// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QAbstractListModel>
#include <QString>
#include <QVariantList>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>
#include <vector>

// Incremental key-diffing C++ QAbstractListModel for Files directory/archive/remote entries.
// Eliminates JS array GC churn and delegate tear-down on large directory refreshes.
class FilesEntryListModel : public QAbstractListModel {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(int count READ rowCount NOTIFY countChanged)

public:
    enum Roles {
        ModelDataRole = Qt::UserRole + 1,
        KeyRole,
        NameRole,
        PathRole,
        IsDirRole,
        SizeRole,
        KindRole,
        MtimeRole,
    };
    Q_ENUM(Roles)

    explicit FilesEntryListModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    Q_INVOKABLE void setEntries(const QVariantList &entries);
    Q_INVOKABLE QVariantMap get(int index) const;
    Q_INVOKABLE void clear();

signals:
    void countChanged();

private:
    struct EntryRow {
        QString key;
        QVariantMap data;
    };

    static QString extractKey(const QVariantMap &entry, int fallbackIndex);

    std::vector<EntryRow> m_rows;
};
