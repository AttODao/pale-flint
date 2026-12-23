// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import core
import services

Item {
    width: 320
    height: 240

    IpcRouter {
        id: router
        socketEnabled: false

        property string lastPanelToggle: ""
        property string lastPanelOpenName: ""
        property string lastPanelOpenTab: ""
        property string lastNoteAppend: ""
        property int lastLockPeekSec: -1

        onPanelToggleRequested: function(name) { lastPanelToggle = name; }
        onPanelOpenRequested: function(name, tab) {
            lastPanelOpenName = name;
            lastPanelOpenTab = tab;
        }
        onNoteActionRequested: function(action, text) {
            if (action === "append") lastNoteAppend = text;
        }
        onLockPeekRequested: function(seconds) { lastLockPeekSec = seconds; }
    }

    DaemonClient {
        id: client
        enabled: false

        property string lastTopic: ""
        property var lastData: null

        onEventReceived: function(topic, data) {
            lastTopic = topic;
            lastData = data;
        }
    }

    QtObject {
        id: mockDaemon
        property bool connected: true
        property var calls: []
        signal eventReceived(string topic, var data)
        signal connectedChangedTo(bool isConnected)
        function call(method, params, cb) {
            calls.push({ method: method, params: params });
            if (typeof cb === "function") {
                cb(true, {});
            }
            return calls.length;
        }
    }

    SysmonService {
        id: sysmonSvc
        active: true
        dpmsOff: false
        daemonClient: mockDaemon
    }

    TailscaleService {
        id: tailscaleSvc
        daemonClient: mockDaemon
    }

    TestCase {
        name: "WaveP2DaemonIpc"

        function test_ipc_router_socket_message_dispatch() {
            const r1 = JSON.parse(router.handleSocketMessage(
                JSON.stringify({ target: "panel", action: "toggle", args: ["help"] })
            ));
            compare(r1.ok, true);
            compare(router.lastPanelToggle, "help");

            const r2 = JSON.parse(router.handleSocketMessage(
                JSON.stringify({ target: "panel", action: "open", args: ["control-center", "system"] })
            ));
            compare(r2.ok, true);
            compare(router.lastPanelOpenName, "control-center");
            compare(router.lastPanelOpenTab, "system");

            const r3 = JSON.parse(router.handleSocketMessage(
                JSON.stringify({ target: "note", action: "append", args: ["hello \"world\""] })
            ));
            compare(r3.ok, true);
            compare(router.lastNoteAppend, "hello \"world\"");

            const r4 = JSON.parse(router.handleSocketMessage(
                JSON.stringify({ target: "lock", action: "peek", args: ["8"] })
            ));
            compare(r4.ok, true);
            compare(router.lastLockPeekSec, 8);
        }

        function test_ipc_router_socket_message_errors() {
            const badJson = JSON.parse(router.handleSocketMessage("{not valid"));
            compare(badJson.ok, false);
            verify(badJson.error.length > 0);

            const missing = JSON.parse(router.handleSocketMessage(JSON.stringify({ target: "panel" })));
            compare(missing.ok, false);

            const unknown = JSON.parse(router.handleSocketMessage(
                JSON.stringify({ target: "nonexistent", action: "foo", args: [] })
            ));
            compare(unknown.ok, false);
        }

        function test_daemon_client_event_and_rpc_parsing() {
            client.lastTopic = "";
            client.lastData = null;

            client.handleLine(JSON.stringify({
                event: "sensor",
                data: { orientation: "right-up" }
            }));
            compare(client.lastTopic, "sensor");
            compare(client.lastData.orientation, "right-up");

            // Disconnected call fails cleanly via callback
            let cbOk = true;
            let cbErr = "";
            client.call("ping", {}, function(ok, data, err) {
                cbOk = ok;
                cbErr = err;
            });
            compare(cbOk, false);
            compare(cbErr, "not connected");
        }

        function test_services_consume_daemon_and_disable_polling() {
            // TailscaleService disables shouldPoll when daemon is connected
            compare(tailscaleSvc._daemonConnected, true);
            compare(tailscaleSvc.shouldPoll, false);

            // SysmonService applies daemon events directly
            mockDaemon.eventReceived("sysmon", {
                cpuPercent: 42,
                memPercent: 61,
                memUsedGiB: 9.8,
                memTotalGiB: 16.0,
                tempCelsius: 55
            });
            compare(sysmonSvc.cpuPercent, 42);
            compare(sysmonSvc.memPercent, 61);
            compare(sysmonSvc.tempCelsius, 55);
        }
    }
}
