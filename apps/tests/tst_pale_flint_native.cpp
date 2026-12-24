// SPDX-License-Identifier: GPL-3.0-or-later
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QtQml/qqmlextensionplugin.h>
#include <QtTest/QtTest>

#include "AppHost.h"
#include "ConfigFileWatcher.h"
#include "DaemonBridge.h"
#include "FilesEntryListModel.h"
#include "SingleInstanceServer.h"
#include "SysmonProcessListModel.h"

Q_IMPORT_QML_PLUGIN(PaleFlint_NativePlugin)

namespace {

QStringList *g_capturedQmlWarnings = nullptr;
QtMessageHandler g_prevHandler = nullptr;

void strictQmlMessageHandler(QtMsgType type, const QMessageLogContext &ctx, const QString &msg) {
    if (g_capturedQmlWarnings != nullptr &&
        (type == QtWarningMsg || type == QtCriticalMsg || type == QtFatalMsg)) {
        const bool isQmlOrJsIssue =
            msg.contains(QStringLiteral("TypeError")) ||
            msg.contains(QStringLiteral("ReferenceError")) ||
            msg.contains(QStringLiteral("SyntaxError")) ||
            msg.contains(QStringLiteral("qrc:/")) ||
            msg.contains(QStringLiteral(".qml:")) ||
            msg.contains(QStringLiteral(".js:")) ||
            msg.contains(QStringLiteral("Unable to assign"));
        if (isQmlOrJsIssue) {
            g_capturedQmlWarnings->append(msg);
        }
    }
    if (g_prevHandler != nullptr) {
        g_prevHandler(type, ctx, msg);
    }
}

struct RecordedRpc {
    QString method;
    QJsonObject params;
};

QString resolveTestShellDir() {
    const QString envDir = qEnvironmentVariable("PALE_FLINT_SHELL_DIR").trimmed();
    if (!envDir.isEmpty() && QDir(envDir).exists()) {
        return QDir(envDir).absolutePath();
    }
    const QString localDev = QDir(QDir::currentPath() + QStringLiteral("/shell")).absolutePath();
    if (QDir(localDev).exists()) {
        return localDev;
    }
    const QString parentDev = QDir(QDir::currentPath() + QStringLiteral("/../shell")).absolutePath();
    if (QDir(parentDev).exists()) {
        return parentDev;
    }
    return {};
}

QQuickItem *findFirstDelegateItem(QQuickItem *listView) {
    if (!listView) {
        return nullptr;
    }
    QQuickItem *contentItem = listView->property("contentItem").value<QQuickItem *>();
    if (!contentItem) {
        return nullptr;
    }
    QQuickItem *best = nullptr;
    for (QQuickItem *child : contentItem->childItems()) {
        if (!child || !child->isVisible() || child->height() <= 0 || child->width() <= 0) {
            continue;
        }
        if (child->property("modelData").isValid()) {
            if (!best || child->y() < best->y()) {
                best = child;
            }
        }
    }
    return best;
}

QQuickItem *findQuickItemByObjectName(QQuickItem *root, const QString &name) {
    if (!root) {
        return nullptr;
    }
    if (root->objectName() == name) {
        return root;
    }
    for (QQuickItem *child : root->childItems()) {
        if (QQuickItem *hit = findQuickItemByObjectName(child, name)) {
            return hit;
        }
    }
    return nullptr;
}

} // namespace

class TestPaleFlintNative : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() {
        QQuickStyle::setStyle(QStringLiteral("Basic"));
    }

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
                                   {QStringLiteral("sizeBytes"), 10},
                                   {QStringLiteral("mtimeEpoch"), 1700000001.0},
                                   {QStringLiteral("kind"), QStringLiteral("doc")}});
        initial.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("/b")},
                                   {QStringLiteral("name"), QStringLiteral("b.txt")},
                                   {QStringLiteral("size"), 20},
                                   {QStringLiteral("mtimeText"), QStringLiteral("2026-01-01")},
                                   {QStringLiteral("kind"), QStringLiteral("file")}});
        initial.append(QVariantMap{{QStringLiteral("id"), QStringLiteral("/c")},
                                   {QStringLiteral("name"), QStringLiteral("folderC")},
                                   {QStringLiteral("kind"), QStringLiteral("folder")}});

        model.setEntries(initial);
        QCOMPARE(model.rowCount(), 3);
        QCOMPARE(insertSpy.count(), 1);
        QCOMPARE(removeSpy.count(), 0);
        QCOMPARE(changeSpy.count(), 0);

        // Verify role fallback mappings (isDir/kind, sizeBytes/size, mtimeEpoch/mtimeText)
        QCOMPARE(model.data(model.index(0, 0), FilesEntryListModel::IsDirRole).toBool(), false);
        QCOMPARE(model.data(model.index(0, 0), FilesEntryListModel::SizeRole).toInt(), 10);
        QCOMPARE(model.data(model.index(0, 0), FilesEntryListModel::MtimeRole).toDouble(), 1700000001.0);
        QCOMPARE(model.data(model.index(1, 0), FilesEntryListModel::SizeRole).toInt(), 20);
        QCOMPARE(model.data(model.index(1, 0), FilesEntryListModel::MtimeRole).toString(), QStringLiteral("2026-01-01"));
        QCOMPARE(model.data(model.index(2, 0), FilesEntryListModel::IsDirRole).toBool(), true);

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

    void testNativeFilesQmlEndToEnd() {
        const QString shellDir = resolveTestShellDir();
        QVERIFY2(!shellDir.isEmpty(), "PALE_FLINT_SHELL_DIR must point to shell/ directory");

        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString homeDir = tmp.filePath(QStringLiteral("home"));
        const QString subFolderDir = homeDir + QStringLiteral("/SubFolder");
        const QString myDocsDir = homeDir + QStringLiteral("/My Docs");
        const QString brokenDir = homeDir + QStringLiteral("/BrokenDir");
        const QString zipPath = homeDir + QStringLiteral("/pack.zip");
        const QString helloPath = homeDir + QStringLiteral("/hello.txt");
        const QString sockPath = tmp.filePath(QStringLiteral("pale-flintd.sock"));
        const QString cfgDir = tmp.filePath(QStringLiteral("cfg"));
        const QString stateDir = tmp.filePath(QStringLiteral("state"));
        QDir().mkpath(homeDir);
        QDir().mkpath(cfgDir);
        QDir().mkpath(stateDir);

        qputenv("HOME", homeDir.toUtf8());
        qputenv("XDG_CONFIG_HOME", cfgDir.toUtf8());
        qputenv("XDG_STATE_HOME", stateDir.toUtf8());
        qputenv("PALE_FLINTD_SOCK", sockPath.toUtf8());
        qputenv("PALE_FLINT_CHAMFER_FALLBACK", "1");

        QLocalServer server;
        QVERIFY(server.listen(sockPath));

        QList<RecordedRpc> rpcs;
        auto hasRpc = [&](const QString &method) {
            for (const auto &r : rpcs) {
                if (r.method == method) return true;
            }
            return false;
        };
        auto lastRpc = [&](const QString &method) -> QJsonObject {
            for (int i = rpcs.size() - 1; i >= 0; --i) {
                if (rpcs[i].method == method) return rpcs[i].params;
            }
            return {};
        };

        connect(&server, &QLocalServer::newConnection, &server, [&]() {
            QLocalSocket *client = server.nextPendingConnection();
            QVERIFY(client != nullptr);
            connect(client, &QLocalSocket::readyRead, client, [&, client]() {
                while (client->canReadLine()) {
                    const QByteArray line = client->readLine().trimmed();
                    const QJsonObject req = QJsonDocument::fromJson(line).object();
                    const int id = req.value(QStringLiteral("id")).toInt();
                    const QString method = req.value(QStringLiteral("method")).toString();
                    const QJsonObject params = req.value(QStringLiteral("params")).toObject();
                    rpcs.append(RecordedRpc{method, params});

                    QJsonObject resp;
                    resp.insert(QStringLiteral("id"), id);
                    resp.insert(QStringLiteral("ok"), true);
                    QJsonObject data;
                    data.insert(QStringLiteral("ok"), true);

                    if (method == QStringLiteral("subscribe")) {
                        data.insert(QStringLiteral("subscribed"), params.value(QStringLiteral("topics")));
                    } else if (method == QStringLiteral("files.places")) {
                        data.insert(QStringLiteral("home"), homeDir);
                        data.insert(QStringLiteral("places"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("home")},
                                        {QStringLiteral("name"), QStringLiteral("Home")},
                                        {QStringLiteral("path"), homeDir},
                                        {QStringLiteral("exists"), true}}
                        });
                        data.insert(QStringLiteral("mounts"), QJsonArray{});
                        data.insert(QStringLiteral("trash"), QJsonObject{
                            {QStringLiteral("uri"), QStringLiteral("trash:///")},
                            {QStringLiteral("count"), 0},
                            {QStringLiteral("bytes"), 0}
                        });
                    } else if (method == QStringLiteral("files.remote.bookmarks_list")) {
                        data.insert(QStringLiteral("bookmarks"), QJsonArray{});
                    } else if (method == QStringLiteral("files.ssh_hosts")) {
                        data.insert(QStringLiteral("hosts"), QJsonArray{});
                    } else if (method == QStringLiteral("files.opencloud.status")) {
                        data.insert(QStringLiteral("syncState"), QJsonObject{
                            {QStringLiteral("daemonRunning"), true},
                            {QStringLiteral("pid"), 4242}
                        });
                        data.insert(QStringLiteral("account"), QJsonObject{
                            {QStringLiteral("configured"), true},
                            {QStringLiteral("online"), true},
                            {QStringLiteral("serverUrl"), QStringLiteral("https://cloud.attodao.cc")}
                        });
                    } else if (method == QStringLiteral("files.opencloud.spaces")) {
                        data.insert(QStringLiteral("drives"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("drv-personal")},
                                        {QStringLiteral("category"), QStringLiteral("personal")},
                                        {QStringLiteral("name"), QStringLiteral("Personal")}}
                        });
                    } else if (method == QStringLiteral("files.list")) {
                        const QString path = params.value(QStringLiteral("path")).toString();
                        data.insert(QStringLiteral("path"), path);
                        if (path == homeDir) {
                            data.insert(QStringLiteral("entries"), QJsonArray{
                                QJsonObject{{QStringLiteral("id"), subFolderDir},
                                            {QStringLiteral("name"), QStringLiteral("SubFolder")},
                                            {QStringLiteral("path"), subFolderDir},
                                            {QStringLiteral("kind"), QStringLiteral("folder")},
                                            {QStringLiteral("isDir"), true}},
                                QJsonObject{{QStringLiteral("id"), helloPath},
                                            {QStringLiteral("name"), QStringLiteral("hello.txt")},
                                            {QStringLiteral("path"), helloPath},
                                            {QStringLiteral("kind"), QStringLiteral("doc")},
                                            {QStringLiteral("isDir"), false},
                                            {QStringLiteral("sizeBytes"), 128}},
                                QJsonObject{{QStringLiteral("id"), zipPath},
                                            {QStringLiteral("name"), QStringLiteral("pack.zip")},
                                            {QStringLiteral("path"), zipPath},
                                            {QStringLiteral("kind"), QStringLiteral("archive")},
                                            {QStringLiteral("isDir"), false},
                                            {QStringLiteral("isArchive"), true},
                                            {QStringLiteral("archiveFormat"), QStringLiteral("zip")},
                                            {QStringLiteral("sizeBytes"), 2048}}
                            });
                        } else if (path == subFolderDir) {
                            data.insert(QStringLiteral("entries"), QJsonArray{
                                QJsonObject{{QStringLiteral("id"), subFolderDir + QStringLiteral("/inside.txt")},
                                            {QStringLiteral("name"), QStringLiteral("inside.txt")},
                                            {QStringLiteral("path"), subFolderDir + QStringLiteral("/inside.txt")},
                                            {QStringLiteral("kind"), QStringLiteral("doc")},
                                            {QStringLiteral("isDir"), false},
                                            {QStringLiteral("sizeBytes"), 64}}
                            });
                        } else if (path == myDocsDir) {
                            data.insert(QStringLiteral("entries"), QJsonArray{
                                QJsonObject{{QStringLiteral("id"), myDocsDir + QStringLiteral("/report.md")},
                                            {QStringLiteral("name"), QStringLiteral("report.md")},
                                            {QStringLiteral("path"), myDocsDir + QStringLiteral("/report.md")},
                                            {QStringLiteral("kind"), QStringLiteral("doc")},
                                            {QStringLiteral("isDir"), false},
                                            {QStringLiteral("sizeBytes"), 42}}
                            });
                        } else if (path == brokenDir) {
                            data.insert(QStringLiteral("ok"), false);
                            data.insert(QStringLiteral("error"), QStringLiteral("Permission denied"));
                            data.insert(QStringLiteral("entries"), QJsonArray{});
                        } else {
                            data.insert(QStringLiteral("entries"), QJsonArray{});
                        }
                    } else if (method == QStringLiteral("files.archive.list")) {
                        const QString arc = params.value(QStringLiteral("archive")).toString();
                        const QString inner = params.value(QStringLiteral("inner")).toString();
                        data.insert(QStringLiteral("archive"), arc);
                        data.insert(QStringLiteral("inner"), inner);
                        data.insert(QStringLiteral("format"), QStringLiteral("zip"));
                        data.insert(QStringLiteral("entryCount"), 2);
                        data.insert(QStringLiteral("ratioPercent"), 55);
                        if (inner.isEmpty()) {
                            data.insert(QStringLiteral("entries"), QJsonArray{
                                QJsonObject{{QStringLiteral("id"), QStringLiteral("nested")},
                                            {QStringLiteral("name"), QStringLiteral("nested")},
                                            {QStringLiteral("innerPath"), QStringLiteral("nested")},
                                            {QStringLiteral("kind"), QStringLiteral("folder")},
                                            {QStringLiteral("isDir"), true}}
                            });
                        } else {
                            data.insert(QStringLiteral("entries"), QJsonArray{
                                QJsonObject{{QStringLiteral("id"), QStringLiteral("nested/readme.txt")},
                                            {QStringLiteral("name"), QStringLiteral("readme.txt")},
                                            {QStringLiteral("innerPath"), QStringLiteral("nested/readme.txt")},
                                            {QStringLiteral("kind"), QStringLiteral("doc")},
                                            {QStringLiteral("isDir"), false},
                                            {QStringLiteral("sizeBytes"), 17}}
                            });
                        }
                    } else if (method == QStringLiteral("files.archive.preview_entry")) {
                        data.insert(QStringLiteral("previewKind"), QStringLiteral("text"));
                        data.insert(QStringLiteral("text"), QStringLiteral("archive preview body"));
                    } else if (method == QStringLiteral("files.preview")) {
                        data.insert(QStringLiteral("previewKind"), QStringLiteral("text"));
                        data.insert(QStringLiteral("text"), QStringLiteral("local preview body"));
                    } else if (method == QStringLiteral("files.opencloud.list")) {
                        data.insert(QStringLiteral("entries"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("oc-sub")},
                                        {QStringLiteral("name"), QStringLiteral("Docs")},
                                        {QStringLiteral("uri"), QStringLiteral("opencloud://cloud.attodao.cc/drv-personal/Docs")},
                                        {QStringLiteral("kind"), QStringLiteral("folder")},
                                        {QStringLiteral("isDir"), true}}
                        });
                    } else if (method == QStringLiteral("files.remote.list")) {
                        data.insert(QStringLiteral("entries"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("sftp-sub")},
                                        {QStringLiteral("name"), QStringLiteral("media")},
                                        {QStringLiteral("uri"), QStringLiteral("sftp://attodao@attobox/srv/media")},
                                        {QStringLiteral("kind"), QStringLiteral("folder")},
                                        {QStringLiteral("isDir"), true}}
                        });
                    } else if (method == QStringLiteral("files.opencloud.share_create")) {
                        data.insert(QStringLiteral("webUrl"), QStringLiteral("https://cloud.attodao.cc/s/abc123"));
                    }

                    resp.insert(QStringLiteral("data"), data);
                    client->write(QJsonDocument(resp).toJson(QJsonDocument::Compact) + "\n");
                    client->flush();
                }
            });
        });

        QStringList qmlWarnings;
        g_capturedQmlWarnings = &qmlWarnings;
        g_prevHandler = qInstallMessageHandler(strictQmlMessageHandler);
        auto restoreHandler = qScopeGuard([]() {
            qInstallMessageHandler(g_prevHandler);
            g_capturedQmlWarnings = nullptr;
        });

        AppHost host(QStringLiteral("files"), QString(), shellDir);
        QQmlApplicationEngine engine;
        engine.addImportPath(shellDir);
        engine.rootContext()->setContextProperty(QStringLiteral("AppHost"), &host);
        engine.loadFromModule(QStringLiteral("PaleFlint.Native"), QStringLiteral("FilesMain"));
        QVERIFY2(!engine.rootObjects().isEmpty(), "Failed to load FilesMain.qml");

        QQuickWindow *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(win != nullptr);
        win->resize(1120, 740);
        win->show();
        QVERIFY(QTest::qWaitForWindowExposed(win, 2000));

        QObject *svc = win->findChild<QObject *>(QStringLiteral("nativeFilesService"));
        QQuickItem *view = win->findChild<QQuickItem *>(QStringLiteral("filesAppView"));
        QQuickItem *inspector = win->findChild<QQuickItem *>(QStringLiteral("filesRightInspector"));
        QQuickItem *fileList = win->findChild<QQuickItem *>(QStringLiteral("filesListView"));
        QVERIFY(svc != nullptr);
        QVERIFY(view != nullptr);
        QVERIFY(inspector != nullptr);
        QVERIFY(fileList != nullptr);

        // 1. Startup loads default home directory with zero TypeError/warnings and populates tabs + entryListModel.
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);
        auto *entryModel = svc->property("entryListModel").value<FilesEntryListModel *>();
        QVERIFY(entryModel != nullptr);
        QTRY_COMPARE_WITH_TIMEOUT(entryModel->rowCount(), 3, 3000);
        QCOMPARE(svc->property("errorText").toString(), QString());
        const QVariantList tabs = svc->property("tabs").toList();
        QCOMPARE(tabs.size(), 1);
        QCOMPARE(tabs.at(0).toMap().value(QStringLiteral("title")).toString(), QStringLiteral("Home"));

        // 2a. Mouse double-click on first folder row (SubFolder) opens it.
        QQuickItem *firstRow = nullptr;
        QTRY_VERIFY_WITH_TIMEOUT((firstRow = findFirstDelegateItem(fileList)) != nullptr, 2000);
        const QPoint rowCenter = firstRow->mapToScene(QPointF(firstRow->width() * 0.5, firstRow->height() * 0.5)).toPoint();
        QTest::mouseDClick(win, Qt::LeftButton, Qt::NoModifier, rowCenter);
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), subFolderDir, 3000);
        QTRY_COMPARE_WITH_TIMEOUT(entryModel->rowCount(), 1, 3000);

        // 2b. Navigate back and verify TouchScreen single-tap opens folder immediately.
        QVERIFY(QMetaObject::invokeMethod(svc, "navigateBack"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);
        QTRY_COMPARE_WITH_TIMEOUT(entryModel->rowCount(), 3, 3000);
        QTRY_VERIFY_WITH_TIMEOUT((firstRow = findFirstDelegateItem(fileList)) != nullptr, 2000);
        const QPoint touchPt = firstRow->mapToScene(QPointF(firstRow->width() * 0.5, firstRow->height() * 0.5)).toPoint();
        QPointingDevice *touchDev = QTest::createTouchDevice(QInputDevice::DeviceType::TouchScreen);
        QTest::touchEvent(win, touchDev).press(0, touchPt);
        QTest::touchEvent(win, touchDev).release(0, touchPt);
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), subFolderDir, 3000);

        // 3. Navigate up, then open folder via Inspector "openItemRequested".
        QVERIFY(QMetaObject::invokeMethod(svc, "navigateUp"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);
        const QVariantMap folderItem{{QStringLiteral("id"), subFolderDir},
                                     {QStringLiteral("name"), QStringLiteral("SubFolder")},
                                     {QStringLiteral("path"), subFolderDir},
                                     {QStringLiteral("kind"), QStringLiteral("folder")},
                                     {QStringLiteral("isDir"), true}};
        QVERIFY(QMetaObject::invokeMethod(inspector, "openItemRequested", Q_ARG(QVariant, QVariant(folderItem))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), subFolderDir, 3000);

        // 4. Back / Forward / Tabs / file:// openRequested.
        QVERIFY(QMetaObject::invokeMethod(svc, "navigateBack"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);
        QVERIFY(QMetaObject::invokeMethod(svc, "navigateForward"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), subFolderDir, 3000);

        QVERIFY(QMetaObject::invokeMethod(svc, "openNewTab", Q_ARG(QVariant, QVariant(homeDir))));
        QCOMPARE(svc->property("tabs").toList().size(), 2);
        QVERIFY(QMetaObject::invokeMethod(svc, "switchTab", Q_ARG(QVariant, QVariant(0))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), subFolderDir, 3000);
        QVERIFY(QMetaObject::invokeMethod(svc, "closeTab", Q_ARG(QVariant, QVariant(1))));
        QCOMPARE(svc->property("tabs").toList().size(), 1);

        QString encodedDocs = myDocsDir;
        encodedDocs.replace(QStringLiteral(" "), QStringLiteral("%20"));
        host.dispatchCommand(QStringLiteral("open"), QStringLiteral("file://") + encodedDocs);
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), myDocsDir, 3000);
        QTRY_COMPARE_WITH_TIMEOUT(entryModel->rowCount(), 1, 3000);

        // 5. Archive virtual browse (root -> nested via inner param -> preview_entry -> navigateUp -> exitArchive).
        QVERIFY(QMetaObject::invokeMethod(svc, "enterArchive",
                                          Q_ARG(QVariant, QVariant(zipPath)),
                                          Q_ARG(QVariant, QVariant(QString()))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("inArchive").toBool(), true, 3000);
        QCOMPARE(svc->property("archiveInfo").toMap().value(QStringLiteral("archive")).toString(), zipPath);
        const QVariantMap nestedDir{{QStringLiteral("name"), QStringLiteral("nested")},
                                    {QStringLiteral("innerPath"), QStringLiteral("nested")},
                                    {QStringLiteral("kind"), QStringLiteral("folder")},
                                    {QStringLiteral("isDir"), true}};
        QVERIFY(QMetaObject::invokeMethod(view, "_activateItem", Q_ARG(QVariant, QVariant(nestedDir))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("archiveInnerPath").toString(), QStringLiteral("nested"), 3000);
        QCOMPARE(lastRpc(QStringLiteral("files.archive.list")).value(QStringLiteral("inner")).toString(),
                 QStringLiteral("nested"));

        const QVariantMap innerFile{{QStringLiteral("name"), QStringLiteral("readme.txt")},
                                    {QStringLiteral("innerPath"), QStringLiteral("nested/readme.txt")},
                                    {QStringLiteral("kind"), QStringLiteral("doc")},
                                    {QStringLiteral("isDir"), false}};
        QVERIFY(QMetaObject::invokeMethod(svc, "focusItem", Q_ARG(QVariant, QVariant(innerFile))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("previewData").toMap().value(QStringLiteral("text")).toString(),
                                  QStringLiteral("archive preview body"), 3000);
        QVERIFY(hasRpc(QStringLiteral("files.archive.preview_entry")));

        QVERIFY(QMetaObject::invokeMethod(svc, "navigateUp"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("archiveInnerPath").toString(), QString(), 3000);
        QVERIFY(QMetaObject::invokeMethod(svc, "exitArchive"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("inArchive").toBool(), false, 3000);
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);

        // 6. OpenCloud & SFTP folder activation uses item.uri and correct RPC params.
        const QVariantMap ocFolder{{QStringLiteral("name"), QStringLiteral("Docs")},
                                   {QStringLiteral("path"), QStringLiteral("Docs")},
                                   {QStringLiteral("uri"), QStringLiteral("opencloud://cloud.attodao.cc/drv-personal/Docs")},
                                   {QStringLiteral("kind"), QStringLiteral("folder")},
                                   {QStringLiteral("isDir"), true}};
        QVERIFY(QMetaObject::invokeMethod(view, "_activateItem", Q_ARG(QVariant, QVariant(ocFolder))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(),
                                  QStringLiteral("opencloud://cloud.attodao.cc/drv-personal/Docs"), 3000);
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.opencloud.list")), 2000);
        const QJsonObject ocParams = lastRpc(QStringLiteral("files.opencloud.list"));
        QCOMPARE(ocParams.value(QStringLiteral("driveId")).toString(), QStringLiteral("drv-personal"));
        QCOMPARE(ocParams.value(QStringLiteral("relPath")).toString(), QStringLiteral("Docs"));
        QVERIFY(ocParams.contains(QStringLiteral("showHidden")));

        const QVariantMap sftpFolder{{QStringLiteral("name"), QStringLiteral("media")},
                                     {QStringLiteral("path"), QStringLiteral("/srv/media")},
                                     {QStringLiteral("uri"), QStringLiteral("sftp://attodao@attobox/srv/media")},
                                     {QStringLiteral("kind"), QStringLiteral("folder")},
                                     {QStringLiteral("isDir"), true}};
        QVERIFY(QMetaObject::invokeMethod(view, "_activateItem", Q_ARG(QVariant, QVariant(sftpFolder))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(),
                                  QStringLiteral("sftp://attodao@attobox/srv/media"), 3000);
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.remote.list")), 2000);
        const QJsonObject sftpParams = lastRpc(QStringLiteral("files.remote.list"));
        QCOMPARE(sftpParams.value(QStringLiteral("uri")).toString(), QStringLiteral("sftp://attodao@attobox/srv/media"));
        QVERIFY(sftpParams.contains(QStringLiteral("showHidden")));

        // 7. Local file focusItem triggers files.preview (scheme === "local", not "file").
        const QVariantMap localFile{{QStringLiteral("name"), QStringLiteral("hello.txt")},
                                    {QStringLiteral("path"), helloPath},
                                    {QStringLiteral("kind"), QStringLiteral("doc")},
                                    {QStringLiteral("isDir"), false}};
        QVERIFY(QMetaObject::invokeMethod(svc, "focusItem", Q_ARG(QVariant, QVariant(localFile))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("previewData").toMap().value(QStringLiteral("text")).toString(),
                                  QStringLiteral("local preview body"), 3000);
        QVERIFY(hasRpc(QStringLiteral("files.preview")));

        // 8. Payload ok=false propagates errorText and clears stale entries.
        QVERIFY(QMetaObject::invokeMethod(svc, "navigateTo",
                                          Q_ARG(QVariant, QVariant(brokenDir)),
                                          Q_ARG(QVariant, QVariant(true))));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("errorText").toString(), QStringLiteral("Permission denied"), 3000);
        QCOMPARE(svc->property("entries").toList().size(), 0);
        QCOMPARE(entryModel->rowCount(), 0);

        // 9. clearSelection, ejectMount, connectRemote, toggleOpencloudPin, createShareLink contracts.
        QVERIFY(QMetaObject::invokeMethod(svc, "toggleItemSelected", Q_ARG(QVariant, QVariant(QStringLiteral("/a")))));
        QCOMPARE(svc->property("selectMode").toBool(), true);
        QVERIFY(QMetaObject::invokeMethod(svc, "clearSelection"));
        QCOMPARE(svc->property("selectMode").toBool(), false);
        QCOMPARE(svc->property("selectedIds").toList().size(), 0);

        QVERIFY(QMetaObject::invokeMethod(svc, "ejectMount", Q_ARG(QVariant, QVariant(QStringLiteral("/dev/sdb1")))));
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.eject")), 2000);
        QCOMPARE(lastRpc(QStringLiteral("files.eject")).value(QStringLiteral("device")).toString(),
                 QStringLiteral("/dev/sdb1"));

        const QVariantMap sftpForm{{QStringLiteral("host"), QStringLiteral("attobox")},
                                   {QStringLiteral("user"), QStringLiteral("attodao")},
                                   {QStringLiteral("path"), QStringLiteral("/srv")},
                                   {QStringLiteral("password"), QStringLiteral("s3cr3t")},
                                   {QStringLiteral("saveToKeyring"), true}};
        QVERIFY(QMetaObject::invokeMethod(svc, "connectRemote",
                                          Q_ARG(QVariant, QVariant(QStringLiteral("sftp"))),
                                          Q_ARG(QVariant, QVariant(sftpForm)),
                                          Q_ARG(QVariant, QVariant())));
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.remote.credential_store")), 2000);
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.remote.bookmarks_save")), 2000);

        QVERIFY(QMetaObject::invokeMethod(svc, "toggleOpencloudPin",
                                          Q_ARG(QVariant, QVariant(QStringLiteral("drv-personal"))),
                                          Q_ARG(QVariant, QVariant(QStringLiteral("Docs/a.txt"))),
                                          Q_ARG(QVariant, QVariant(false)),
                                          Q_ARG(QVariant, QVariant(false))));
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.opencloud.pin")), 2000);
        const QJsonObject pinParams = lastRpc(QStringLiteral("files.opencloud.pin"));
        QCOMPARE(pinParams.value(QStringLiteral("driveId")).toString(), QStringLiteral("drv-personal"));
        QCOMPARE(pinParams.value(QStringLiteral("relPath")).toString(), QStringLiteral("Docs/a.txt"));
        QCOMPARE(pinParams.value(QStringLiteral("unpin")).toBool(), false);
        QCOMPARE(pinParams.value(QStringLiteral("isDir")).toBool(), false);

        QVERIFY(QMetaObject::invokeMethod(svc, "createShareLink",
                                          Q_ARG(QVariant, QVariant(QStringLiteral("drv-personal"))),
                                          Q_ARG(QVariant, QVariant(QStringLiteral("item-99"))),
                                          Q_ARG(QVariant, QVariant(QStringLiteral("view"))),
                                          Q_ARG(QVariant, QVariant(QString())),
                                          Q_ARG(QVariant, QVariant(7)),
                                          Q_ARG(QVariant, QVariant())));
        QTRY_VERIFY_WITH_TIMEOUT(hasRpc(QStringLiteral("files.opencloud.share_create")), 2000);
        const QJsonObject shareParams = lastRpc(QStringLiteral("files.opencloud.share_create"));
        QCOMPARE(shareParams.value(QStringLiteral("driveId")).toString(), QStringLiteral("drv-personal"));
        QCOMPARE(shareParams.value(QStringLiteral("itemId")).toString(), QStringLiteral("item-99"));
        QCOMPARE(shareParams.value(QStringLiteral("type")).toString(), QStringLiteral("view"));
        QCOMPARE(shareParams.value(QStringLiteral("generatePassword")).toBool(), true);
        QCOMPARE(shareParams.value(QStringLiteral("expiresDays")).toInt(), 7);

        // Strict zero QML warning / TypeError assertion!
        QVERIFY2(qmlWarnings.isEmpty(),
                 qPrintable(QStringLiteral("Unexpected QML/JS warnings:\n") + qmlWarnings.join(QStringLiteral("\n"))));
    }

    void testNativeFilesTouchSizingAndPickerMode() {
        const QString shellDir = resolveTestShellDir();
        QVERIFY2(!shellDir.isEmpty(), "PALE_FLINT_SHELL_DIR must point to shell/ directory");

        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString homeDir = tmp.filePath(QStringLiteral("home"));
        const QString wallPath = homeDir + QStringLiteral("/wall.png");
        const QString notePath = homeDir + QStringLiteral("/notes.txt");
        const QString subDir = homeDir + QStringLiteral("/Wallpapers");
        const QString sockPath = tmp.filePath(QStringLiteral("pale-flintd.sock"));
        const QString cfgDir = tmp.filePath(QStringLiteral("cfg"));
        const QString stateDir = tmp.filePath(QStringLiteral("state"));
        QDir().mkpath(homeDir);
        QDir().mkpath(cfgDir + QStringLiteral("/pale-flint"));
        QDir().mkpath(stateDir + QStringLiteral("/pale-flint"));

        // Configure tablet profile so toolbar/close buttons use >=48px touch metrics.
        QFile cfgFile(cfgDir + QStringLiteral("/pale-flint/config.json"));
        QVERIFY(cfgFile.open(QIODevice::WriteOnly | QIODevice::Truncate));
        cfgFile.write("{\"profile\":\"tablet\"}\n");
        cfgFile.close();

        qputenv("HOME", homeDir.toUtf8());
        qputenv("XDG_CONFIG_HOME", cfgDir.toUtf8());
        qputenv("XDG_STATE_HOME", stateDir.toUtf8());
        qputenv("PALE_FLINTD_SOCK", sockPath.toUtf8());
        qputenv("PALE_FLINT_CHAMFER_FALLBACK", "1");

        QLocalServer server;
        QVERIFY(server.listen(sockPath));
        connect(&server, &QLocalServer::newConnection, &server, [&]() {
            QLocalSocket *client = server.nextPendingConnection();
            QVERIFY(client != nullptr);
            connect(client, &QLocalSocket::readyRead, client, [&, client]() {
                while (client->canReadLine()) {
                    const QByteArray line = client->readLine().trimmed();
                    const QJsonObject req = QJsonDocument::fromJson(line).object();
                    const int id = req.value(QStringLiteral("id")).toInt();
                    const QString method = req.value(QStringLiteral("method")).toString();

                    QJsonObject resp;
                    resp.insert(QStringLiteral("id"), id);
                    resp.insert(QStringLiteral("ok"), true);
                    QJsonObject data;
                    data.insert(QStringLiteral("ok"), true);

                    if (method == QStringLiteral("files.places")) {
                        data.insert(QStringLiteral("home"), homeDir);
                        data.insert(QStringLiteral("places"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("home")},
                                        {QStringLiteral("name"), QStringLiteral("Home")},
                                        {QStringLiteral("path"), homeDir},
                                        {QStringLiteral("exists"), true}}
                        });
                        data.insert(QStringLiteral("mounts"), QJsonArray{});
                        data.insert(QStringLiteral("trash"), QJsonObject{
                            {QStringLiteral("uri"), QStringLiteral("trash:///")},
                            {QStringLiteral("count"), 0},
                            {QStringLiteral("bytes"), 0}
                        });
                    } else if (method == QStringLiteral("files.remote.bookmarks_list")) {
                        data.insert(QStringLiteral("bookmarks"), QJsonArray{});
                    } else if (method == QStringLiteral("files.ssh_hosts")) {
                        data.insert(QStringLiteral("hosts"), QJsonArray{});
                    } else if (method == QStringLiteral("files.opencloud.status")) {
                        data.insert(QStringLiteral("syncState"), QJsonObject{{QStringLiteral("daemonRunning"), false}});
                        data.insert(QStringLiteral("account"), QJsonObject{{QStringLiteral("configured"), false}});
                    } else if (method == QStringLiteral("files.opencloud.spaces")) {
                        data.insert(QStringLiteral("drives"), QJsonArray{});
                    } else if (method == QStringLiteral("files.list")) {
                        const QString path = req.value(QStringLiteral("params")).toObject().value(QStringLiteral("path")).toString();
                        data.insert(QStringLiteral("path"), path);
                        data.insert(QStringLiteral("entries"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), subDir},
                                        {QStringLiteral("name"), QStringLiteral("Wallpapers")},
                                        {QStringLiteral("path"), subDir},
                                        {QStringLiteral("kind"), QStringLiteral("folder")},
                                        {QStringLiteral("isDir"), true}},
                            QJsonObject{{QStringLiteral("id"), notePath},
                                        {QStringLiteral("name"), QStringLiteral("notes.txt")},
                                        {QStringLiteral("path"), notePath},
                                        {QStringLiteral("kind"), QStringLiteral("doc")},
                                        {QStringLiteral("isDir"), false},
                                        {QStringLiteral("sizeBytes"), 128}},
                            QJsonObject{{QStringLiteral("id"), wallPath},
                                        {QStringLiteral("name"), QStringLiteral("wall.png")},
                                        {QStringLiteral("path"), wallPath},
                                        {QStringLiteral("kind"), QStringLiteral("image")},
                                        {QStringLiteral("isDir"), false},
                                        {QStringLiteral("sizeBytes"), 4096}}
                        });
                    } else if (method == QStringLiteral("files.preview")) {
                        data.insert(QStringLiteral("previewKind"), QStringLiteral("image"));
                        data.insert(QStringLiteral("imageFormat"), QStringLiteral("png"));
                        data.insert(QStringLiteral("imageWidth"), 1920);
                        data.insert(QStringLiteral("imageHeight"), 1080);
                    }

                    resp.insert(QStringLiteral("data"), data);
                    client->write(QJsonDocument(resp).toJson(QJsonDocument::Compact) + "\n");
                    client->flush();
                }
            });
        });

        QStringList qmlWarnings;
        g_capturedQmlWarnings = &qmlWarnings;
        g_prevHandler = qInstallMessageHandler(strictQmlMessageHandler);
        auto restoreHandler = qScopeGuard([]() {
            qInstallMessageHandler(g_prevHandler);
            g_capturedQmlWarnings = nullptr;
        });

        // Part A: Tablet sizing + sibling tab close non-overlap in normal Files mode.
        {
            AppHost normalHost(QStringLiteral("files"), homeDir, shellDir);
            QQmlApplicationEngine engine;
            engine.addImportPath(shellDir);
            engine.rootContext()->setContextProperty(QStringLiteral("AppHost"), &normalHost);
            engine.loadFromModule(QStringLiteral("PaleFlint.Native"), QStringLiteral("FilesMain"));
            QVERIFY2(!engine.rootObjects().isEmpty(), "Failed to load FilesMain.qml");

            QQuickWindow *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(win != nullptr);
            win->resize(1180, 780);
            win->show();
            QVERIFY(QTest::qWaitForWindowExposed(win, 2000));

            QObject *svc = win->findChild<QObject *>(QStringLiteral("nativeFilesService"));
            QVERIFY(svc != nullptr);
            QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);

            const QStringList btnNames = {
                QStringLiteral("filesNavBackBtn"),
                QStringLiteral("filesNavForwardBtn"),
                QStringLiteral("filesNavUpBtn"),
                QStringLiteral("filesSearchBtn"),
                QStringLiteral("filesSortBtn"),
                QStringLiteral("filesInspectorBtn"),
                QStringLiteral("filesInspectorCloseBtn"),
            };
            for (const QString &name : btnNames) {
                QQuickItem *btn = win->findChild<QQuickItem *>(name);
                QVERIFY2(btn != nullptr, qPrintable(QStringLiteral("Missing button: ") + name));
                QVERIFY2(btn->width() >= 48.0 && btn->height() >= 48.0,
                         qPrintable(QStringLiteral("%1 size %2x%3 < 48x48")
                                        .arg(name).arg(btn->width()).arg(btn->height())));
            }

            QQuickItem *newTabBtn = win->findChild<QQuickItem *>(QStringLiteral("filesNewTabBtn"));
            QVERIFY(newTabBtn != nullptr);
            QVERIFY(newTabBtn->width() >= 48.0);

            // Open second tab and verify tapping sibling close button closes tab cleanly.
            QVERIFY(QMetaObject::invokeMethod(svc, "openNewTab", Q_ARG(QVariant, QVariant(homeDir))));
            QCOMPARE(svc->property("tabs").toList().size(), 2);
            QQuickItem *closeBtn = nullptr;
            QTRY_VERIFY_WITH_TIMEOUT(
                (closeBtn = findQuickItemByObjectName(win->contentItem(), QStringLiteral("filesTabCloseBtn"))) != nullptr
                    && closeBtn->isVisible(),
                2000);
            QVERIFY(closeBtn->width() >= 36.0);
            const QPoint closePt = closeBtn->mapToScene(QPointF(closeBtn->width() * 0.5, closeBtn->height() * 0.5)).toPoint();
            QTest::mouseClick(win, Qt::LeftButton, Qt::NoModifier, closePt);
            QTRY_COMPARE_WITH_TIMEOUT(svc->property("tabs").toList().size(), 1, 2000);

            win->close();
        }

        // Part B: Picker mode (--pick-file --filter image) filtering & filePicked signal.
        {
            AppHost pickerHost(QStringLiteral("files"), homeDir, shellDir,
                               true, QStringLiteral("image"), QStringLiteral("壁紙画像を選択"));
            QCOMPARE(pickerHost.pickerMode(), true);
            QCOMPARE(pickerHost.pickerFilter(), QStringLiteral("image"));
            QCOMPARE(pickerHost.pickerTitle(), QStringLiteral("壁紙画像を選択"));

            QQmlApplicationEngine engine;
            engine.addImportPath(shellDir);
            engine.rootContext()->setContextProperty(QStringLiteral("AppHost"), &pickerHost);
            engine.loadFromModule(QStringLiteral("PaleFlint.Native"), QStringLiteral("FilesMain"));
            QVERIFY2(!engine.rootObjects().isEmpty(), "Failed to load FilesMain.qml in picker mode");

            QQuickWindow *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(win != nullptr);
            win->resize(1180, 780);
            win->show();
            QVERIFY(QTest::qWaitForWindowExposed(win, 2000));

            QObject *svc = win->findChild<QObject *>(QStringLiteral("nativeFilesService"));
            QQuickItem *view = win->findChild<QQuickItem *>(QStringLiteral("filesAppView"));
            QQuickItem *pickerHeader = win->findChild<QQuickItem *>(QStringLiteral("filesPickerHeader"));
            QQuickItem *tabBar = win->findChild<QQuickItem *>(QStringLiteral("filesTabBar"));
            QQuickItem *selectBtn = win->findChild<QQuickItem *>(QStringLiteral("filesPickerSelectBtn"));
            QVERIFY(svc != nullptr && view != nullptr && pickerHeader != nullptr && tabBar != nullptr && selectBtn != nullptr);

            QTRY_COMPARE_WITH_TIMEOUT(svc->property("currentUri").toString(), homeDir, 3000);
            QCOMPARE(pickerHeader->isVisible(), true);
            QCOMPARE(tabBar->isVisible(), false);
            QCOMPARE(selectBtn->isEnabled(), false);

            QSignalSpy pickedSpy(&pickerHost, &AppHost::pickFinished);

            // Non-matching doc item must NOT trigger filePicked or enable Select.
            const QVariantMap noteItem{{QStringLiteral("id"), notePath},
                                       {QStringLiteral("name"), QStringLiteral("notes.txt")},
                                       {QStringLiteral("path"), notePath},
                                       {QStringLiteral("kind"), QStringLiteral("doc")},
                                       {QStringLiteral("isDir"), false}};
            QVERIFY(QMetaObject::invokeMethod(svc, "focusItem", Q_ARG(QVariant, QVariant(noteItem))));
            QCOMPARE(selectBtn->isEnabled(), false);
            QVERIFY(QMetaObject::invokeMethod(view, "_activateItem", Q_ARG(QVariant, QVariant(noteItem))));
            QCOMPARE(pickedSpy.count(), 0);

            // Matching image item enables Select and emits filePicked -> AppHost::pickFinished.
            const QVariantMap imgItem{{QStringLiteral("id"), wallPath},
                                      {QStringLiteral("name"), QStringLiteral("wall.png")},
                                      {QStringLiteral("path"), wallPath},
                                      {QStringLiteral("kind"), QStringLiteral("image")},
                                      {QStringLiteral("isDir"), false}};
            QVERIFY(QMetaObject::invokeMethod(svc, "focusItem", Q_ARG(QVariant, QVariant(imgItem))));
            QTRY_COMPARE_WITH_TIMEOUT(selectBtn->isEnabled(), true, 1000);
            QVERIFY(QMetaObject::invokeMethod(view, "_activateItem", Q_ARG(QVariant, QVariant(imgItem))));
            QCOMPARE(pickedSpy.count(), 1);
            QCOMPARE(pickedSpy.at(0).at(0).toString(), wallPath);

            win->close();
        }

        QVERIFY2(qmlWarnings.isEmpty(),
                 qPrintable(QStringLiteral("Unexpected QML/JS warnings:\n") + qmlWarnings.join(QStringLiteral("\n"))));
    }

    void testClockCalendarMainLoadRoutingAndRpc() {
        const QString shellDir = resolveTestShellDir();
        QVERIFY2(!shellDir.isEmpty(), "PALE_FLINT_SHELL_DIR must point to shell/ directory");

        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString sockPath = tmp.filePath(QStringLiteral("pale-flintd.sock"));
        const QString cfgDir = tmp.filePath(QStringLiteral("cfg"));
        const QString stateDir = tmp.filePath(QStringLiteral("state"));
        QDir().mkpath(cfgDir + QStringLiteral("/pale-flint"));
        QDir().mkpath(stateDir + QStringLiteral("/pale-flint"));

        qputenv("HOME", tmp.path().toUtf8());
        qputenv("XDG_CONFIG_HOME", cfgDir.toUtf8());
        qputenv("XDG_STATE_HOME", stateDir.toUtf8());
        qputenv("PALE_FLINTD_SOCK", sockPath.toUtf8());
        qputenv("PALE_FLINT_CHAMFER_FALLBACK", "1");

        QStringList rpcMethods;
        QList<bool> standByStates;
        QLocalServer server;
        QVERIFY(server.listen(sockPath));
        connect(&server, &QLocalServer::newConnection, &server, [&]() {
            QLocalSocket *client = server.nextPendingConnection();
            QVERIFY(client != nullptr);
            connect(client, &QLocalSocket::readyRead, client, [client, &rpcMethods, &standByStates]() {
                while (client->canReadLine()) {
                    const QJsonObject req = QJsonDocument::fromJson(client->readLine().trimmed()).object();
                    const int id = req.value(QStringLiteral("id")).toInt();
                    const QString method = req.value(QStringLiteral("method")).toString();
                    rpcMethods.append(method);
                    if (method == QStringLiteral("clock.standby.setActive")) {
                        standByStates.append(req.value(QStringLiteral("params")).toObject().value(QStringLiteral("active")).toBool());
                    }
                    QJsonObject data;
                    if (method == QStringLiteral("clock.getStatus")) {
                        data.insert(QStringLiteral("capabilities"), QJsonObject{
                            {QStringLiteral("wakeFromSuspendSupported"), false},
                            {QStringLiteral("deviceProfile"), QStringLiteral("attopad")},
                            {QStringLiteral("onExternalPower"), true},
                            {QStringLiteral("chargingWakeLockEnabled"), true},
                            {QStringLiteral("sleepInhibitorActive"), true}
                        });
                        data.insert(QStringLiteral("activeTimers"), QJsonArray{});
                        data.insert(QStringLiteral("focus"), QJsonObject{
                            {QStringLiteral("phase"), QStringLiteral("idle")},
                            {QStringLiteral("workMin"), 25},
                            {QStringLiteral("cycleIndex"), 1},
                            {QStringLiteral("cycleTarget"), 4}
                        });
                        data.insert(QStringLiteral("stopwatch"), QJsonObject{
                            {QStringLiteral("running"), false},
                            {QStringLiteral("elapsedMs"), 0},
                            {QStringLiteral("activeLapMs"), 0},
                            {QStringLiteral("laps"), QJsonArray{}}
                        });
                    } else if (method == QStringLiteral("clock.world.list")) {
                        data.insert(QStringLiteral("cities"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("city_tokyo")},
                                        {QStringLiteral("tzid"), QStringLiteral("Asia/Tokyo")},
                                        {QStringLiteral("labelJa"), QStringLiteral("東京")},
                                        {QStringLiteral("labelEn"), QStringLiteral("Tokyo")}}
                        });
                    } else if (method == QStringLiteral("clock.alarm.list")) {
                        data.insert(QStringLiteral("alarms"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("alm_1")},
                                        {QStringLiteral("enabled"), true},
                                        {QStringLiteral("hour"), 7},
                                        {QStringLiteral("minute"), 0},
                                        {QStringLiteral("daysBitmask"), 62},
                                        {QStringLiteral("label"), QStringLiteral("Weekday Wake")},
                                        {QStringLiteral("skipJpHolidays"), true}}
                        });
                    } else if (method == QStringLiteral("calendar.source.list")) {
                        data.insert(QStringLiteral("sources"), QJsonArray{
                            QJsonObject{{QStringLiteral("id"), QStringLiteral("local-personal")},
                                        {QStringLiteral("name"), QStringLiteral("個人")},
                                        {QStringLiteral("colorToken"), QStringLiteral("sparkAmber")},
                                        {QStringLiteral("visible"), true}}
                        });
                    } else if (method == QStringLiteral("calendar.event.listRange")) {
                        data.insert(QStringLiteral("occurrences"), QJsonArray{
                            QJsonObject{{QStringLiteral("uid"), QStringLiteral("ev_1")},
                                        {QStringLiteral("sourceId"), QStringLiteral("local-personal")},
                                        {QStringLiteral("summary"), QStringLiteral("Wayland IPC Review")},
                                        {QStringLiteral("colorToken"), QStringLiteral("steelBlue")},
                                        {QStringLiteral("date"), QStringLiteral("2026-12-24")},
                                        {QStringLiteral("endDate"), QStringLiteral("2026-12-24")},
                                        {QStringLiteral("startTime"), QStringLiteral("14:00")},
                                        {QStringLiteral("endTime"), QStringLiteral("15:30")},
                                        {QStringLiteral("allDay"), false}}
                        });
                    }
                    QJsonObject resp;
                    resp.insert(QStringLiteral("id"), id);
                    resp.insert(QStringLiteral("ok"), true);
                    resp.insert(QStringLiteral("data"), data);
                    client->write(QJsonDocument(resp).toJson(QJsonDocument::Compact) + "\n");
                    client->flush();
                }
            });
        });

        QStringList qmlWarnings;
        g_capturedQmlWarnings = &qmlWarnings;
        g_prevHandler = qInstallMessageHandler(strictQmlMessageHandler);
        auto restoreHandler = qScopeGuard([]() {
            qInstallMessageHandler(g_prevHandler);
            g_capturedQmlWarnings = nullptr;
        });

        AppHost host(QStringLiteral("clockcalendar"), QStringLiteral("calendar/week?date=2026-12-24"), shellDir);
        QQmlApplicationEngine engine;
        engine.addImportPath(shellDir);
        engine.rootContext()->setContextProperty(QStringLiteral("AppHost"), &host);
        engine.loadFromModule(QStringLiteral("PaleFlint.Native"), QStringLiteral("ClockCalendarMain"));
        QVERIFY2(!engine.rootObjects().isEmpty(), "Failed to load ClockCalendarMain.qml");

        QQuickWindow *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(win != nullptr);
        win->resize(1184, 760);
        win->show();
        QVERIFY(QTest::qWaitForWindowExposed(win, 2000));

        QObject *svc = win->findChild<QObject *>(QStringLiteral("nativeClockCalendarService"));
        QQuickItem *view = win->findChild<QQuickItem *>(QStringLiteral("clockCalendarView"));
        QVERIFY(svc != nullptr && view != nullptr);

        QCOMPARE(view->property("activeTab").toString(), QStringLiteral("calendar"));
        QCOMPARE(view->property("calendarSubView").toString(), QStringLiteral("week"));
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("offlinePreview").toBool(), false, 3000);
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("events").toList().size(), 1, 3000);
        QTRY_COMPARE_WITH_TIMEOUT(svc->property("alarms").toList().size(), 1, 3000);

        host.dispatchCommand(QStringLiteral("open"), QStringLiteral("clock/standby"));
        QCOMPARE(view->property("standByActive").toBool(), true);
        host.dispatchCommand(QStringLiteral("open"), QStringLiteral("clock/alarms"));
        QCOMPARE(view->property("standByActive").toBool(), false);
        QCOMPARE(view->property("activeTab").toString(), QStringLiteral("alarms"));
        QTRY_VERIFY_WITH_TIMEOUT(rpcMethods.contains(QStringLiteral("clock.standby.setActive")), 3000);
        QTRY_VERIFY_WITH_TIMEOUT(standByStates.contains(true), 3000);
        QTRY_COMPARE_WITH_TIMEOUT(standByStates.last(), false, 3000);

        // .ics launch arg opens confirmation dialog instead of silently importing
        host.dispatchCommand(QStringLiteral("open"), QStringLiteral("ics:/tmp/test.ics"));
        QCOMPARE(view->property("activeDialog").toString(), QStringLiteral("ics"));
        QVERIFY(!rpcMethods.contains(QStringLiteral("calendar.ics.import")));

        // deleteAlarm sends clock.alarm.delete
        QVERIFY(QMetaObject::invokeMethod(svc, "deleteAlarm", Q_ARG(QVariant, QVariant(QStringLiteral("alm_1"))), Q_ARG(QVariant, QVariant())));
        QTRY_VERIFY_WITH_TIMEOUT(rpcMethods.contains(QStringLiteral("clock.alarm.delete")), 3000);

        win->close();
        QVERIFY2(qmlWarnings.isEmpty(),
                 qPrintable(QStringLiteral("Unexpected QML/JS warnings:\n") + qmlWarnings.join(QStringLiteral("\n"))));
    }

    void testClockCalendarOfflineHasNoFakeFixtures() {
        const QString shellDir = resolveTestShellDir();
        QVERIFY2(!shellDir.isEmpty(), "PALE_FLINT_SHELL_DIR must point to shell/ directory");

        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString cfgDir = tmp.filePath(QStringLiteral("cfg"));
        const QString stateDir = tmp.filePath(QStringLiteral("state"));
        QDir().mkpath(cfgDir + QStringLiteral("/pale-flint"));
        QDir().mkpath(stateDir + QStringLiteral("/pale-flint"));
        qputenv("HOME", tmp.path().toUtf8());
        qputenv("XDG_CONFIG_HOME", cfgDir.toUtf8());
        qputenv("XDG_STATE_HOME", stateDir.toUtf8());
        qputenv("PALE_FLINTD_SOCK", tmp.filePath(QStringLiteral("nonexistent.sock")).toUtf8());
        qunsetenv("PALE_FLINT_CLOCK_OFFLINE_PREVIEW");
        qputenv("PALE_FLINT_CHAMFER_FALLBACK", "1");

        AppHost host(QStringLiteral("clockcalendar"), QString(), shellDir);
        QQmlApplicationEngine engine;
        engine.addImportPath(shellDir);
        engine.rootContext()->setContextProperty(QStringLiteral("AppHost"), &host);
        engine.loadFromModule(QStringLiteral("PaleFlint.Native"), QStringLiteral("ClockCalendarMain"));
        QVERIFY2(!engine.rootObjects().isEmpty(), "Failed to load ClockCalendarMain.qml offline");

        QQuickWindow *win = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(win != nullptr);
        QObject *svc = win->findChild<QObject *>(QStringLiteral("nativeClockCalendarService"));
        QVERIFY(svc != nullptr);
        QCOMPARE(svc->property("offlinePreview").toBool(), false);
        QCOMPARE(svc->property("alarms").toList().size(), 0);
        QCOMPARE(svc->property("events").toList().size(), 0);
        QVERIFY(svc->property("nextAlarm").isNull() || !svc->property("nextAlarm").isValid());
        win->close();
    }
};

QTEST_MAIN(TestPaleFlintNative)
#include "tst_pale_flint_native.moc"
