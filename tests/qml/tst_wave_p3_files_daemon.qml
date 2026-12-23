// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import core
import services

Item {
    width: 320
    height: 240

    QtObject {
        id: mockDaemon
        property bool connected: true
        property var calls: []
        property var responses: ({})
        signal eventReceived(string topic, var data)
        signal connectedChangedTo(bool isConnected)

        function call(method, params, cb) {
            calls.push({ method: method, params: params });
            if (typeof cb === "function") {
                const resp = responses[method];
                if (resp !== undefined) {
                    cb(true, resp, "");
                } else {
                    cb(true, { ok: true }, "");
                }
            }
            return calls.length;
        }
    }

    FilesAppService {
        id: filesSvc
        active: false
        daemonClient: mockDaemon
    }

    TestCase {
        name: "WaveP3FilesDaemon"

        function init() {
            mockDaemon.calls = [];
            mockDaemon.responses = ({});
        }

        function test_files_list_and_places_route_via_daemon() {
            mockDaemon.responses = {
                "files.list": {
                    ok: true,
                    path: "/tmp/demo",
                    parent: "/tmp",
                    freeBytes: 1000,
                    totalBytes: 2000,
                    entries: [
                        { id: "/tmp/demo/a.txt", name: "a.txt", path: "/tmp/demo/a.txt", kind: "doc", sizeBytes: 42 }
                    ]
                },
                "files.places": {
                    ok: true,
                    places: [{ id: "home", name: "Home", path: "/home/alice", exists: true }],
                    mounts: [],
                    trash: { uri: "trash:///", path: "/home/alice/.local/share/Trash", count: 2, bytes: 128 }
                }
            };

            filesSvc.navigateTo("/tmp/demo", true);
            compare(filesSvc.entries.length, 1);
            compare(filesSvc.entries[0].name, "a.txt");
            compare(filesSvc.freeBytes, 1000);

            filesSvc.refreshPlaces();
            compare(filesSvc.places.length, 1);
            compare(filesSvc.trashSummary.count, 2);

            let sawList = false;
            let sawPlaces = false;
            for (let i = 0; i < mockDaemon.calls.length; i++) {
                if (mockDaemon.calls[i].method === "files.list") sawList = true;
                if (mockDaemon.calls[i].method === "files.places") sawPlaces = true;
            }
            verify(sawList);
            verify(sawPlaces);
        }

        function test_archive_list_and_streaming_job_events() {
            mockDaemon.responses = {
                "files.archive.list": {
                    ok: true,
                    archive: "/tmp/pkg.tar.zst",
                    format: "tar.zst",
                    inner: "",
                    packedBytes: 500,
                    unpackedBytes: 1500,
                    ratioPercent: 33,
                    entryCount: 1,
                    encrypted: false,
                    multiRoot: false,
                    entries: [{ id: "readme.md", name: "readme.md", innerPath: "readme.md", kind: "doc", sizeBytes: 1500 }]
                },
                "files.copy": { ok: true, jobId: "job_1" }
            };

            filesSvc.enterArchive("/tmp/pkg.tar.zst", "");
            compare(filesSvc.inArchive, true);
            compare(filesSvc.archiveInfo.format, "tar.zst");
            compare(filesSvc.entries.length, 1);

            filesSvc.startCopyOrMove("copy", ["/tmp/a.txt"], "/tmp/dst", "rename");
            verify(filesSvc.activeJobs.length >= 1);
            const jobId = filesSvc.activeJobs[0].id;
            mockDaemon.eventReceived("files.job", { jobId: jobId, op: "copy", event: "progress", percent: 55 });
            compare(filesSvc.activeJobs[0].percent, 55);
            mockDaemon.eventReceived("files.job", { jobId: jobId, op: "copy", event: "done", ok: true, percent: 100 });
            compare(filesSvc.activeJobs.length, 0);
            verify(filesSvc.recentJobs.length >= 1);
            compare(filesSvc.recentJobs[0].status, "done");
        }

        function test_opencloud_sync_state_push_event() {
            mockDaemon.eventReceived("files.sync_state", {
                daemonRunning: true,
                pid: 4242,
                account: {
                    configured: true,
                    online: true,
                    serverUrl: "https://cloud.attodao.cc",
                    user: "attodao",
                    quotaUsedBytes: 1024,
                    quotaTotalBytes: 4096,
                    syncMode: "selective"
                },
                activeJobs: [],
                recentJobs: []
            });
            compare(filesSvc.syncDaemonRunning, true);
            compare(filesSvc.syncDaemonPid, 4242);
            compare(filesSvc.opencloudAccount.online, true);
            compare(filesSvc.opencloudAccount.syncMode, "selective");
        }
    }
}
