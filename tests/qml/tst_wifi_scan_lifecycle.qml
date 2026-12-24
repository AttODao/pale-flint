// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtTest
import Quickshell.Networking
import "../../shell/core"
import "../../shell/services"

Item {
    id: root
    width: 480
    height: 800

    Component {
        id: wifiDeviceComponent
        QtObject {
            property int type: DeviceType.Wifi
            property bool connected: false
            property bool scannerEnabled: false
            property var networks: ({ values: [] })
            property int enableTransitions: 0
            property int disableTransitions: 0
            onScannerEnabledChanged: {
                if (scannerEnabled) enableTransitions += 1;
                else disableTransitions += 1;
            }
        }
    }

    Component {
        id: networkServiceComponent
        NetworkService {}
    }

    TestCase {
        name: "WifiScanLifecycleTests"

        property var activeObjects: []

        function _readRelativeFile(path) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(path), false);
            xhr.send();
            return (xhr.status === 0 || xhr.status === 200) ? String(xhr.responseText || "") : "";
        }

        function _findChild(obj, name) {
            const list = (obj && obj.data) ? obj.data : [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] && list[i].objectName === name) {
                    return list[i];
                }
            }
            return null;
        }

        function _track(obj) {
            activeObjects.push(obj);
            return obj;
        }

        function _destroyTracked(obj) {
            const idx = activeObjects.indexOf(obj);
            if (idx >= 0) activeObjects.splice(idx, 1);
            if (obj && typeof obj.destroy === "function") {
                obj.destroy();
            }
        }

        function _createOverlaySurface(relPath) {
            const raw = _readRelativeFile(relPath);
            verify(raw.length > 0, "Failed to read " + relPath);
            verify(raw.indexOf("OverlayPanelWindow {") >= 0, relPath + " must inherit OverlayPanelWindow");
            const stripped = raw.replace(/^pragma\s+ComponentBehavior:\s*Bound\r?\n/, "");
            const withImport = "import \"../../tests/qml\"\n" + stripped;
            const patched = withImport.replace("OverlayPanelWindow {", "MockOverlayPanelWindow {");
            const obj = Qt.createQmlObject(patched, root, Qt.resolvedUrl(relPath));
            verify(obj !== null, "Failed to instantiate " + relPath);
            return _track(obj);
        }

        function _makeWifiDevice(initialScannerEnabled) {
            const dev = wifiDeviceComponent.createObject(root, {
                scannerEnabled: Boolean(initialScannerEnabled)
            });
            verify(dev !== null);
            return _track(dev);
        }

        function _makeNetworkService(initialLeaseMs) {
            const svc = networkServiceComponent.createObject(root);
            verify(svc !== null);
            if (initialLeaseMs !== undefined) {
                svc.scanLeaseMs = initialLeaseMs;
            }
            return _track(svc);
        }

        function init() {
            Config.resetToDefaults();
            Networking.wifiEnabled = true;
            Networking.wifiHardwareEnabled = true;
            Networking.devices = { values: [] };
        }

        function cleanup() {
            while (activeObjects.length > 0) {
                const obj = activeObjects.pop();
                if (obj && typeof obj.destroy === "function") {
                    obj.destroy();
                }
            }
            wait(5);
            Networking.devices = { values: [] };
            Networking.wifiEnabled = true;
        }

        function test_network_service_scan_stop_and_wifi_enabled_guard() {
            const dev = _makeWifiDevice(true);
            Networking.devices = { values: [dev] };

            const svc = _makeNetworkService();
            compare(svc.scanLeaseMs, 25000);
            compare(dev.scannerEnabled, false);
            const timer = _findChild(svc, "scanLeaseTimer");
            verify(timer !== null);
            compare(timer.interval, 25000);
            compare(timer.repeat, false);
            compare(timer.running, false);

            svc.setScanning(true);
            compare(dev.scannerEnabled, true);
            compare(timer.running, true);

            svc.setScanning(false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
            compare(svc.scanning, false);

            svc.scan();
            compare(dev.scannerEnabled, true);
            compare(timer.running, true);
            compare(svc.scanning, true);
            compare(svc._rescanProc.running, true);

            svc.stopScan();
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
            compare(svc.scanning, false);

            // wifiEnabled = false blocks setScanning(true) and scan()
            svc._rescanProc.running = false;
            Networking.wifiEnabled = false;
            svc.setScanning(true);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
            compare(svc.scanning, false);

            svc.scan();
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
            compare(svc.scanning, false);
            compare(svc._rescanProc.running, false);
        }

        function test_network_service_lease_expiry_and_wifi_off_stop_scan() {
            const dev = _makeWifiDevice(false);
            Networking.devices = { values: [dev] };

            const svc = _makeNetworkService(50);
            const timer = _findChild(svc, "scanLeaseTimer");
            verify(timer !== null);
            compare(timer.interval, 50);

            svc.scan();
            compare(dev.scannerEnabled, true);
            compare(timer.running, true);

            tryCompare(dev, "scannerEnabled", false, 500);
            compare(timer.running, false);
            compare(svc.scanning, false);

            // Disabling wifiEnabled while scanning immediately stops scan and lease timer
            svc.scanLeaseMs = 5000;
            svc.setScanning(true);
            compare(dev.scannerEnabled, true);
            compare(timer.running, true);

            Networking.wifiEnabled = false;
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
            compare(svc.scanning, false);
        }

        function test_network_service_device_swap_and_destruction_cleanup() {
            const devA = _makeWifiDevice(false);
            const devB = _makeWifiDevice(true);
            Networking.devices = { values: [devA] };

            const svc = _makeNetworkService(5000);
            const timer = _findChild(svc, "scanLeaseTimer");
            verify(timer !== null);

            svc.setScanning(true);
            compare(devA.scannerEnabled, true);
            compare(timer.running, true);

            // Swapping wifiDevice resets previous and new devices and stops timer
            Networking.devices = { values: [devB] };
            compare(devA.scannerEnabled, false);
            compare(devB.scannerEnabled, false);
            compare(timer.running, false);

            svc.setScanning(true);
            compare(devB.scannerEnabled, true);
            compare(timer.running, true);

            // Removing wifiDevice resets previous device and stops timer
            Networking.devices = { values: [] };
            compare(devB.scannerEnabled, false);
            compare(timer.running, false);

            // Re-attach and destroy service while scanning
            Networking.devices = { values: [devA] };
            svc.setScanning(true);
            compare(devA.scannerEnabled, true);
            compare(timer.running, true);

            _destroyTracked(svc);
            wait(5);
            compare(devA.scannerEnabled, false);
        }

        function test_control_center_wifi_subview_lifecycle() {
            const dev = _makeWifiDevice(false);
            Networking.devices = { values: [dev] };
            const svc = _makeNetworkService(5000);
            const timer = _findChild(svc, "scanLeaseTimer");
            verify(timer !== null);

            const cc = _createOverlaySurface("../../shell/surfaces/ControlCenter.qml");
            cc.networkService = svc;
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);

            // 1. open("network") enables scanning; close() disables immediately
            cc.open("network");
            compare(cc.active, true);
            compare(cc.activeTab, "main");
            compare(cc.activeSubView, "wifi");
            compare(cc.wifiDrawerScanning, true);
            compare(dev.scannerEnabled, true);
            compare(timer.running, true);

            cc.close();
            compare(cc.active, false);
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            // 2. dismissRequested (scrim / Escape) stops scanning immediately
            cc.open("wifi");
            compare(dev.scannerEnabled, true);
            cc.dismissRequested();
            compare(cc.active, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            // 3. Expanding wifi enables; collapsing wifi disables
            cc.open("main");
            compare(dev.scannerEnabled, false);
            cc._openSubView("wifi");
            compare(cc.wifiDrawerScanning, true);
            compare(dev.scannerEnabled, true);
            cc._closeSubView();
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            // 4. Switching from wifi sub-view to bluetooth disables wifi scanning
            cc._openSubView("wifi");
            compare(dev.scannerEnabled, true);
            cc._openSubView("bluetooth");
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            // 5. Switching activeTab away from "main" while wifi sub-view is open disables scanning
            cc._openSubView("wifi");
            compare(dev.scannerEnabled, true);
            cc.activeTab = "system";
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            cc.activeTab = "calendar";
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);

            cc.activeTab = "main";
            compare(cc.wifiDrawerScanning, true);
            compare(dev.scannerEnabled, true);

            // 6. Setting active = false directly stops scanning immediately
            cc.active = false;
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            // 7. Calling _openSubView("wifi") while closed does not leak scannerEnabled
            svc._rescanProc.running = false;
            cc._openSubView("wifi");
            compare(cc.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(svc._rescanProc.running, false);

            // 8. Re-binding networkService and destruction cleanup stop previous service
            cc.open("network");
            compare(dev.scannerEnabled, true);
            const svc2 = _makeNetworkService(5000);
            cc.networkService = svc2;
            compare(dev.scannerEnabled, true);
            compare(timer.running, false);
            const timer2 = _findChild(svc2, "scanLeaseTimer");
            verify(timer2 !== null);
            compare(timer2.running, true);

            cc.networkService = null;
            compare(dev.scannerEnabled, false);
            compare(timer2.running, false);

            cc.networkService = svc;
            compare(dev.scannerEnabled, true);
            _destroyTracked(cc);
            wait(5);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
        }

        function test_quick_settings_shade_wifi_subview_lifecycle() {
            const dev = _makeWifiDevice(false);
            Networking.devices = { values: [dev] };
            const svc = _makeNetworkService(5000);
            const timer = _findChild(svc, "scanLeaseTimer");
            verify(timer !== null);

            const qs = _createOverlaySurface("../../shell/surfaces/QuickSettingsShade.qml");
            qs.networkService = svc;
            compare(qs.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);

            qs.open();
            qs._openSubView("wifi");
            compare(qs.wifiDrawerScanning, true);
            compare(dev.scannerEnabled, true);
            compare(timer.running, true);

            qs._openSubView("bluetooth");
            compare(qs.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            qs._openSubView("wifi");
            compare(dev.scannerEnabled, true);
            qs._closeSubView();
            compare(qs.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            qs._openSubView("wifi");
            compare(dev.scannerEnabled, true);
            qs.close();
            compare(qs.wifiDrawerScanning, false);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            qs.open();
            qs._openSubView("wifi");
            compare(dev.scannerEnabled, true);
            qs.dismissRequested();
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);

            qs.open();
            qs._openSubView("wifi");
            compare(dev.scannerEnabled, true);
            _destroyTracked(qs);
            wait(5);
            compare(dev.scannerEnabled, false);
            compare(timer.running, false);
        }

        function test_no_surface_mutates_scanner_enabled_directly() {
            const ccSrc = _readRelativeFile("../../shell/surfaces/ControlCenter.qml");
            const qsSrc = _readRelativeFile("../../shell/surfaces/QuickSettingsShade.qml");
            const subSrc = _readRelativeFile("../../shell/components/ConnectivitySubView.qml");
            const drawerSrc = _readRelativeFile("../../shell/components/WifiDrawer.qml");
            const netSrc = _readRelativeFile("../../shell/services/NetworkService.qml");

            verify(ccSrc.indexOf("scannerEnabled") < 0);
            verify(qsSrc.indexOf("scannerEnabled") < 0);
            verify(subSrc.indexOf("scannerEnabled") < 0);
            verify(drawerSrc.indexOf("scannerEnabled") < 0);

            verify(ccSrc.indexOf("wifiDrawerScanning") >= 0);
            verify(qsSrc.indexOf("wifiDrawerScanning") >= 0);
            verify(netSrc.indexOf("scanLeaseMs: 25000") >= 0);
            verify(netSrc.indexOf("function setScanning(active)") >= 0);
            verify(netSrc.indexOf("function stopScan()") >= 0);
        }
    }
}
