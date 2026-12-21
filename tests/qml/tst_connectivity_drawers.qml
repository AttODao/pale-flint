import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 460
    height: 760

    QtObject {
        id: mockNet
        signal authRequired(string ssid)
        property bool scanning: false
        property string connectingSsid: ""
        property string lastError: ""
        property var wifiEntries: [
            { ssid: "HomeNet", name: "HomeNet", security: "WPA2", secured: true, signal: 90, active: true, connected: true, saved: true },
            { ssid: "SavedOffice", name: "SavedOffice", security: "WPA2", secured: true, signal: 70, active: false, connected: false, saved: true },
            { ssid: "NewSecured", name: "NewSecured", security: "WPA3", secured: true, signal: 55, active: false, connected: false, saved: false }
        ]
        property int scanCalls: 0
        property var connectCalls: []
        property var disconnectCalls: []
        property var forgetCalls: []

        function scan() { scanCalls++; }
        function connectWithPassword(ssid, pw) { connectCalls.push({ ssid: ssid, password: pw }); }
        function disconnectWifi(ssid) { disconnectCalls.push(ssid); }
        function forgetNetwork(ssid) { forgetCalls.push(ssid); }
        function reset() {
            scanCalls = 0;
            connectCalls = [];
            disconnectCalls = [];
            forgetCalls = [];
            lastError = "";
            connectingSsid = "";
            scanning = false;
        }
    }

    QtObject {
        id: mockBt
        property bool discovering: false
        property bool showUnnamedDevices: false
        property int hiddenUnnamedCount: 0
        property string busyAddress: ""
        property string lastError: ""
        property var devices: [
            { name: "Headphones", address: "AA:BB:CC:00:00:01", connected: true, paired: true },
            { name: "Keyboard", address: "AA:BB:CC:00:00:02", connected: false, paired: false }
        ]
        property int startCalls: 0
        property int stopCalls: 0
        property var pairCalls: []
        property var connectCalls: []
        property var disconnectCalls: []
        property var forgetCalls: []

        function startDiscovery() { startCalls++; discovering = true; }
        function stopDiscovery() { stopCalls++; discovering = false; }
        function pairAndConnect(dev) { pairCalls.push(dev.address); }
        function connectDevice(dev) { connectCalls.push(dev.address); }
        function disconnectDevice(dev) { disconnectCalls.push(dev.address); }
        function forgetDevice(dev) { forgetCalls.push(dev.address); }
        function reset() {
            startCalls = 0;
            stopCalls = 0;
            pairCalls = [];
            connectCalls = [];
            disconnectCalls = [];
            forgetCalls = [];
            discovering = false;
            showUnnamedDevices = false;
            hiddenUnnamedCount = 0;
            busyAddress = "";
            lastError = "";
            devices = [
                { name: "Headphones", address: "AA:BB:CC:00:00:01", connected: true, paired: true },
                { name: "Keyboard", address: "AA:BB:CC:00:00:02", connected: false, paired: false }
            ];
        }
    }

    Column {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 16

        WifiDrawer {
            id: wifiDrawer
            width: parent.width
            networkService: mockNet
            oskAutoService: mockOsk
        }

        BluetoothDrawer {
            id: btDrawer
            width: parent.width
            bluetoothService: mockBt
        }
    }

    QtObject {
        id: mockOsk
        property var focusCalls: []
        function setShellInputFocused(focused, source) {
            focusCalls.push({ focused: !!focused, source: String(source || "") });
        }
        function reset() {
            focusCalls = [];
        }
    }

    TestCase {
        name: "ConnectivityDrawersTests"
        when: windowShown

        function _findByObjectName(item, name) {
            if (!item) return null;
            if (item.objectName === name) return item;
            const kids = item.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = _findByObjectName(kids[i], name);
                if (found) return found;
            }
            return null;
        }

        function init() {
            Config.resetToDefaults();
            Config.loadConfigObject({ profile: "tablet" });
            Profile.hardwareInputAttached = false;
            mockNet.reset();
            mockBt.reset();
            mockOsk.reset();
            wifiDrawer.passwordPromptSsid = "";
            wifiDrawer.showPassword = false;
            wait(15);
            waitForItemPolished(root);
        }

        function test_wifi_scan_direct_connect_password_and_active_actions() {
            const scanBtn = _findByObjectName(wifiDrawer, "wifiScanBtn");
            verify(scanBtn !== null);
            mouseClick(scanBtn);
            compare(mockNet.scanCalls, 1);

            // Saved network connects directly without opening password box
            const savedRow = _findByObjectName(wifiDrawer, "wifiRow_1");
            verify(savedRow !== null);
            mouseClick(savedRow);
            compare(wifiDrawer.passwordPromptSsid, "");
            compare(mockNet.connectCalls.length, 1);
            compare(mockNet.connectCalls[0].ssid, "SavedOffice");
            compare(mockNet.connectCalls[0].password, "");

            // Unsaved secured network opens inline WPA password box and notifies OSK
            const newRow = _findByObjectName(wifiDrawer, "wifiRow_2");
            verify(newRow !== null);
            mouseClick(newRow);
            wait(20);
            compare(wifiDrawer.passwordPromptSsid, "NewSecured");
            waitForItemPolished(wifiDrawer);
            verify(mockOsk.focusCalls.length >= 1);
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].focused, true);
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].source, "wifi-drawer");

            const pwInput = _findByObjectName(wifiDrawer, "wifiPasswordInput");
            const showPwBtn = _findByObjectName(wifiDrawer, "wifiShowPwBtn");
            const connectBtn = _findByObjectName(wifiDrawer, "wifiConnectBtn");
            verify(pwInput !== null && showPwBtn !== null && connectBtn !== null);

            compare(pwInput.echoMode, TextInput.Password);
            mouseClick(showPwBtn);
            wait(10);
            compare(pwInput.echoMode, TextInput.Normal);

            pwInput.text = "secretpass123";
            mouseClick(connectBtn);
            wait(10);
            compare(mockNet.connectCalls.length, 2);
            compare(mockNet.connectCalls[1].ssid, "NewSecured");
            compare(mockNet.connectCalls[1].password, "secretpass123");
            compare(wifiDrawer.passwordPromptSsid, "");
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].focused, false);
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].source, "wifi-drawer");

            // Active network Disconnect & Forget buttons (PF-05: 2-tap forget confirm)
            const discBtn = _findByObjectName(wifiDrawer, "wifiDisconnectBtn_0");
            const forgetBtn = _findByObjectName(wifiDrawer, "wifiForgetBtn_0");
            verify(discBtn !== null && forgetBtn !== null);
            mouseClick(discBtn);
            compare(mockNet.disconnectCalls.length, 1);
            compare(mockNet.disconnectCalls[0], "HomeNet");
            mouseClick(forgetBtn);
            compare(mockNet.forgetCalls.length, 0);
            compare(wifiDrawer._confirmForgetSsid, "HomeNet");
            mouseClick(forgetBtn);
            compare(mockNet.forgetCalls.length, 1);
            compare(mockNet.forgetCalls[0], "HomeNet");
            compare(wifiDrawer._confirmForgetSsid, "");
        }

        function test_wifi_auth_required_auto_opens_password_prompt_and_saved_forget() {
            const pwInput = _findByObjectName(wifiDrawer, "wifiPasswordInput");
            const connectBtn = _findByObjectName(wifiDrawer, "wifiConnectBtn");
            verify(pwInput !== null && connectBtn !== null);

            mockNet.authRequired("SavedOffice");
            wait(20);
            waitForItemPolished(wifiDrawer);
            compare(wifiDrawer.passwordPromptSsid, "SavedOffice");
            compare(wifiDrawer.showPassword, false);
            compare(pwInput.text, "");
            compare(pwInput.activeFocus, true);
            verify(mockOsk.focusCalls.length >= 1);
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].focused, true);
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].source, "wifi-drawer");

            pwInput.text = "updatedpass";
            mouseClick(connectBtn);
            wait(10);
            compare(mockNet.connectCalls.length, 1);
            compare(mockNet.connectCalls[0].ssid, "SavedOffice");
            compare(mockNet.connectCalls[0].password, "updatedpass");
            compare(wifiDrawer.passwordPromptSsid, "");
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].focused, false);
            compare(mockOsk.focusCalls[mockOsk.focusCalls.length - 1].source, "wifi-drawer");

            const savedForgetBtn = _findByObjectName(wifiDrawer, "wifiForgetSavedBtn_1");
            verify(savedForgetBtn !== null);
            compare(savedForgetBtn.visible, true);
            mouseClick(savedForgetBtn);
            wait(10);
            compare(mockNet.forgetCalls.length, 0);
            compare(wifiDrawer._confirmForgetSsid, "SavedOffice");
            mouseClick(savedForgetBtn);
            wait(10);
            compare(mockNet.forgetCalls.length, 1);
            compare(mockNet.forgetCalls[0], "SavedOffice");
            compare(mockNet.connectCalls.length, 1);
        }

        function test_bluetooth_scan_pair_disconnect_and_forget() {
            const scanBtn = _findByObjectName(btDrawer, "btScanBtn");
            verify(scanBtn !== null);
            mouseClick(scanBtn);
            compare(mockBt.startCalls, 1);
            compare(mockBt.discovering, true);

            mouseClick(scanBtn);
            compare(mockBt.stopCalls, 1);
            compare(mockBt.discovering, false);

            // Connected device tap disconnects
            const connectedRow = _findByObjectName(btDrawer, "btRow_0");
            verify(connectedRow !== null);
            mouseClick(connectedRow);
            compare(mockBt.disconnectCalls.length, 1);
            compare(mockBt.disconnectCalls[0], "AA:BB:CC:00:00:01");

            // Forget button removes device after 2-tap confirm (PF-05)
            const forgetBtn = _findByObjectName(btDrawer, "btForgetBtn_0");
            verify(forgetBtn !== null);
            mouseClick(forgetBtn);
            compare(mockBt.forgetCalls.length, 0);
            compare(btDrawer._confirmForgetKey, "AA:BB:CC:00:00:01");
            mouseClick(forgetBtn);
            compare(mockBt.forgetCalls.length, 1);
            compare(mockBt.forgetCalls[0], "AA:BB:CC:00:00:01");
            compare(btDrawer._confirmForgetKey, "");

            // Unpaired device tap pairs & connects
            const unpairedRow = _findByObjectName(btDrawer, "btRow_1");
            verify(unpairedRow !== null);
            mouseClick(unpairedRow);
            compare(mockBt.pairCalls.length, 1);
            compare(mockBt.pairCalls[0], "AA:BB:CC:00:00:02");
        }

        function test_bluetooth_peripheral_icons_and_unnamed_toggle() {
            mockBt.devices = [
                { name: "Nothing Headphone (1)", address: "AA:BB:CC:00:00:10", connected: true, paired: true, icon: "audio-headphones" },
                { name: "Keychron K2", address: "AA:BB:CC:00:00:11", connected: false, paired: true, icon: "input-keyboard" },
                { name: "MX Master", address: "AA:BB:CC:00:00:12", connected: false, paired: false, icon: "input-mouse" },
                { name: "DualSense", address: "AA:BB:CC:00:00:13", connected: false, paired: false, icon: "input-gaming" },
                { name: "Pixel 9", address: "AA:BB:CC:00:00:14", connected: false, paired: false, icon: "phone" },
                { name: "Mystery Device", address: "AA:BB:CC:00:00:15", connected: false, paired: false, icon: "" }
            ];
            wait(20);
            waitForItemPolished(btDrawer);

            compare(_findByObjectName(btDrawer, "btIcon_0").text, "󰋋");
            compare(_findByObjectName(btDrawer, "btIcon_1").text, "󰌌");
            compare(_findByObjectName(btDrawer, "btIcon_2").text, "󰍽");
            compare(_findByObjectName(btDrawer, "btIcon_3").text, "󰊴");
            compare(_findByObjectName(btDrawer, "btIcon_4").text, "󰏲");
            compare(_findByObjectName(btDrawer, "btIcon_5").text, "󰂯");

            const toggleBtn = _findByObjectName(btDrawer, "btToggleUnnamedBtn");
            const toggleLabel = _findByObjectName(btDrawer, "btToggleUnnamedLabel");
            verify(toggleBtn !== null && toggleLabel !== null);
            compare(toggleBtn.visible, false);

            mockBt.hiddenUnnamedCount = 3;
            wait(20);
            waitForItemPolished(btDrawer);
            compare(toggleBtn.visible, true);
            compare(toggleLabel.text, "名前なしを表示 (+3)");

            mouseClick(toggleBtn);
            wait(20);
            compare(mockBt.showUnnamedDevices, true);
            compare(toggleLabel.text, "名前なしを隠す");

            // Remains visible while showUnnamedDevices is true even if hiddenUnnamedCount drops to 0
            mockBt.hiddenUnnamedCount = 0;
            wait(20);
            compare(toggleBtn.visible, true);
            compare(toggleLabel.text, "名前なしを隠す");

            mouseClick(toggleBtn);
            wait(20);
            compare(mockBt.showUnnamedDevices, false);
            compare(toggleBtn.visible, false);
        }
    }
}
