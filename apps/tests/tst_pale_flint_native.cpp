// SPDX-License-Identifier: GPL-3.0-or-later
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtTest/QtTest>

#include "ConfigFileWatcher.h"
#include "DaemonBridge.h"
#include "FilesEntryListModel.h"
#include "SingleInstanceServer.h"
#include "SysmonProcessListModel.h"

class TestPaleFlintNative : public QObject {
    Q_OBJECT

private slots:
    void testDaemonBridgeRoundTripAndEvents() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString sockPath = tmp.filePath(QStringLiteral("pale-flintd.sock"));

        QLocalServer server;
        QVERIFY(server.listen(sockPath));

        QStringList receivedMethods;
        QStringList serverSubscribedTopics;
        QLocalSocket *serverClient = nullptr;

        connect(&server, &QLocalServer::newConnection, &server, [&]() {
            serverClient = server.nextPendingConnection();
            QVERIFY(serverClient != nullptr);
            connect(serverClient, &QLocalSocket::readyRead, serverClient, [&, serverClient]() {
                while (serverClient->canReadLine()) {
                    const QByteArray line = serverClient->readLine().trimmed();
                    const QJsonObject req = QJsonDocument::fromJson(line).object();
                    const int id = req.value(QStringLiteral("id")).toInt();
                    const QString method = req.value(QStringLiteral("method")).toString();
                    receivedMethods.append(method);

                    QJsonObject resp;
                    resp.insert(QStringLiteral("id"), id);
                    if (method == QStringLiteral("subscribe")) {
                        const QJsonArray topics =
                            req.value(QStringLiteral("params")).toObject().value(QStringLiteral("topics")).toArray();
                        for (const QJsonValue &v : topics) {
                            const QString t = v.toString();
                            if (!t.isEmpty() && !serverSubscribedTopics.contains(t)) {
                                serverSubscribedTopics.append(t);
                            }
                        }
                        QJsonObject data;
                        data.insert(QStringLiteral("subscribed"), topics);
                        resp.insert(QStringLiteral("ok"), true);
                        resp.insert(QStringLiteral("data"), data);
                    } else if (method == QStringLiteral("files.list")) {
                        QJsonObject data;
                        data.insert(QStringLiteral("echoMethod"), method);
                        resp.insert(QStringLiteral("ok"), true);
                        resp.insert(QStringLiteral("data"), data);
                    } else {
                        resp.insert(QStringLiteral("ok"), false);
                        resp.insert(QStringLiteral("error"),
                                    QStringLiteral("unknown method: ") + method);
                    }
                    serverClient->write(QJsonDocument(resp).toJson(QJsonDocument::Compact) + "\n");
                    serverClient->flush();
                }
            });
        });

        DaemonBridge bridge;
        bridge.setSubscribedTopics({QStringLiteral("files.job"), QStringLiteral("files.sync_state")});
        bridge.setSocketPath(sockPath);

        QSignalSpy respSpy(&bridge, &DaemonBridge::responseReceived);
        QSignalSpy eventSpy(&bridge, &DaemonBridge::eventReceived);

        QTRY_VERIFY_WITH_TIMEOUT(bridge.connected(), 2000);
        // Wait for auto-subscribe response matching pale-flintd's "subscribe" method.
        QTRY_VERIFY_WITH_TIMEOUT(respSpy.count() >= 1, 2000);
        QVERIFY(receivedMethods.contains(QStringLiteral("subscribe")));
        QVERIFY(!receivedMethods.contains(QStringLiteral("daemon.subscribe")));
        QCOMPARE(respSpy.at(0).at(1).toBool(), true);
        QCOMPARE(respSpy.at(0).at(3).toString(), QString());
        QVERIFY(serverSubscribedTopics.contains(QStringLiteral("files.job")));
        QVERIFY(serverSubscribedTopics.contains(QStringLiteral("files.sync_state")));

        const int reqId = bridge.request(QStringLiteral("files.list"),
                                         {{QStringLiteral("path"), QStringLiteral("/tmp")}});
        QVERIFY(reqId > 0);
        QTRY_VERIFY_WITH_TIMEOUT(respSpy.count() >= 2, 2000);

        const QList<QVariant> lastResp = respSpy.last();
        QCOMPARE(lastResp.at(0).toInt(), reqId);
        QCOMPARE(lastResp.at(1).toBool(), true);
        QCOMPARE(lastResp.at(2).toMap().value(QStringLiteral("echoMethod")).toString(),
                 QStringLiteral("files.list"));
        QCOMPARE(lastResp.at(3).toString(), QString());

        // Push event from server only when subscribed to topic.
        QVERIFY(serverClient != nullptr);
        if (serverSubscribedTopics.contains(QStringLiteral("files.job"))) {
            const QByteArray push =
                "{\"event\":\"files.job\",\"data\":{\"jobId\":\"j1\",\"status\":\"running\"}}\n";
            serverClient->write(push);
            serverClient->flush();
        }

        QTRY_COMPARE_WITH_TIMEOUT(eventSpy.count(), 1, 2000);
        QCOMPARE(eventSpy.at(0).at(0).toString(), QStringLiteral("files.job"));
        QCOMPARE(eventSpy.at(0).at(1).toMap().value(QStringLiteral("jobId")).toString(),
                 QStringLiteral("j1"));
    }

    void testFilesEntryListModelIncrementalDiff() {
        FilesEntryListModel model;
        QSignalSpy insertSpy(&model, &QAbstractItemModel::rowsInserted);
        QSignalSpy removeSpy(&model, &QAbstractItemModel::rowsRemoved);
        QSignalSpy changeSpy(&model, &QAbstractItemModel::dataChanged);
        QSignalSpy moveSpy(&model, &QAbstractItemModel::rowsMoved);

        QVariantList initial;
        initial.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("/a")},
                                   {QStringLiteral("name"), QStringLiteral("a.txt")},
                                   {QStringLiteral("size"), 10}});
        initial.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("/b")},
                                   {QStringLiteral("name"), QStringLiteral("b.txt")},
                                   {QStringLiteral("size"), 20}});
        initial.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("/c")},
                                   {QStringLiteral("name"), QStringLiteral("c.txt")},
                                   {QStringLiteral("size"), 30}});

        model.setEntries(initial);
        QCOMPARE(model.rowCount(), 3);
        QCOMPARE(insertSpy.count(), 1);
        QCOMPARE(removeSpy.count(), 0);
        QCOMPARE(changeSpy.count(), 0);

        // Update only /b size -> ONLY dataChanged(row 1), zero inserts/removes/moves.
        insertSpy.clear();
        removeSpy.clear();
        changeSpy.clear();
        moveSpy.clear();

        QVariantList updated = initial;
        QVariantMap bMod = updated[1].toMap();
        bMod[QStringLiteral("size")] = 25;
        updated[1] = bMod;
        model.setEntries(updated);

        QCOMPARE(model.rowCount(), 3);
        QCOMPARE(insertSpy.count(), 0);
        QCOMPARE(removeSpy.count(), 0);
        QCOMPARE(moveSpy.count(), 0);
        QCOMPARE(changeSpy.count(), 1);
        QCOMPARE(changeSpy.at(0).at(0).toModelIndex().row(), 1);
        QCOMPARE(model.data(model.index(1, 0), FilesEntryListModel::ModelDataRole)
                     .toMap()
                     .value(QStringLiteral("size"))
                     .toInt(),
                 25);

        // Remove /b and append /d.
        insertSpy.clear();
        removeSpy.clear();
        changeSpy.clear();

        QVariantList afterDelAdd;
        afterDelAdd.append(initial[0]);
        afterDelAdd.append(initial[2]);
        afterDelAdd.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("/d")},
                                       {QStringLiteral("name"), QStringLiteral("d.txt")},
                                       {QStringLiteral("size"), 40}});
        model.setEntries(afterDelAdd);

        QCOMPARE(model.rowCount(), 3);
        QCOMPARE(removeSpy.count(), 1);
        QCOMPARE(insertSpy.count(), 1);
        QCOMPARE(changeSpy.count(), 0);
        QCOMPARE(model.get(2).value(QStringLiteral("name")).toString(), QStringLiteral("d.txt"));

        // Re-order (/d first) -> rowsMoved, zero inserts/removes.
        insertSpy.clear();
        removeSpy.clear();
        moveSpy.clear();
        QVariantList reordered;
        reordered.append(afterDelAdd[2]);
        reordered.append(afterDelAdd[0]);
        reordered.append(afterDelAdd[1]);
        model.setEntries(reordered);

        QCOMPARE(insertSpy.count(), 0);
        QCOMPARE(removeSpy.count(), 0);
        QVERIFY(moveSpy.count() >= 1);
        QCOMPARE(model.get(0).value(QStringLiteral("name")).toString(), QStringLiteral("d.txt"));
    }

    void testSysmonProcessListModelPidDiff() {
        SysmonProcessListModel model;
        QSignalSpy insertSpy(&model, &QAbstractItemModel::rowsInserted);
        QSignalSpy removeSpy(&model, &QAbstractItemModel::rowsRemoved);
        QSignalSpy changeSpy(&model, &QAbstractItemModel::dataChanged);

        QVariantList p1;
        p1.append(QVariantMap{{QStringLiteral("pid"), 100},
                              {QStringLiteral("name"), QStringLiteral("pale-flintd")},
                              {QStringLiteral("cpuPercent"), 1.2},
                              {QStringLiteral("rssBytes"), 14000000}});
        p1.append(QVariantMap{{QStringLiteral("pid"), 200},
                              {QStringLiteral("name"), QStringLiteral("firefox")},
                              {QStringLiteral("cpuPercent"), 8.5},
                              {QStringLiteral("rssBytes"), 450000000}});

        model.setProcesses(p1);
        QCOMPARE(model.rowCount(), 2);
        QCOMPARE(insertSpy.count(), 1);

        // Delta CPU update on PID 200 -> only 1 dataChanged, 0 inserts/removes.
        insertSpy.clear();
        removeSpy.clear();
        changeSpy.clear();

        QVariantList p2 = p1;
        QVariantMap ff = p2[1].toMap();
        ff[QStringLiteral("cpuPercent")] = 12.4;
        p2[1] = ff;
        model.setProcesses(p2);

        QCOMPARE(insertSpy.count(), 0);
        QCOMPARE(removeSpy.count(), 0);
        QCOMPARE(changeSpy.count(), 1);
        QCOMPARE(changeSpy.at(0).at(0).toModelIndex().row(), 1);
        QCOMPARE(model.data(model.index(1, 0), SysmonProcessListModel::CpuPercentRole).toDouble(),
                 12.4);

        // Exit PID 100.
        removeSpy.clear();
        QVariantList p3;
        p3.append(p2[1]);
        model.setProcesses(p3);
        QCOMPARE(model.rowCount(), 1);
        QCOMPARE(removeSpy.count(), 1);
        QCOMPARE(model.data(model.index(0, 0), SysmonProcessListModel::PidRole).toLongLong(), 200);
    }

    void testConfigWatcherAndSingleInstance() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());

        ConfigFileWatcher watcher;
        const QString stateFile = tmp.filePath(QStringLiteral("sub/state.json"));
        QVERIFY(watcher.writeTextAtomic(stateFile, QStringLiteral("{\"profile\":\"tablet\"}\n"), true));
        QCOMPARE(watcher.readText(stateFile), QStringLiteral("{\"profile\":\"tablet\"}\n"));
        const QFileDevice::Permissions perms = QFileInfo(stateFile).permissions();
        QVERIFY(!(perms & QFileDevice::ReadGroup));
        QVERIFY(!(perms & QFileDevice::ReadOther));

        const QString sockPath = tmp.filePath(QStringLiteral("pale-flint-files.sock"));
        SingleInstanceServer srv;
        QVERIFY(srv.listen(sockPath));
        QSignalSpy cmdSpy(&srv, &SingleInstanceServer::commandReceived);

        QVERIFY(SingleInstanceServer::tryForwardToRunning(
            sockPath, QStringLiteral("files"), QStringLiteral("open"), QStringLiteral("/home/alice")));
        QTRY_COMPARE_WITH_TIMEOUT(cmdSpy.count(), 1, 2000);
        QCOMPARE(cmdSpy.at(0).at(0).toString(), QStringLiteral("open"));
        QCOMPARE(cmdSpy.at(0).at(1).toString(), QStringLiteral("/home/alice"));
    }
};

QTEST_MAIN(TestPaleFlintNative)
#include "tst_pale_flint_native.moc"
