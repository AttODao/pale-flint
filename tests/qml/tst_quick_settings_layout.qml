import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../shell/components"

Item {
    id: harness
    width: 300
    height: 80

    property real boundVolume: 0.3
    property real lastMovedValue: -1

    PillSlider {
        id: slider
        width: 260
        height: 44
        value: harness.boundVolume
        onMoved: function(v) {
            harness.lastMovedValue = v;
        }
    }

    QtObject {
        id: mockNet
        property string iconText: "󰤨"
        property string statusText: "HomeNet"
        property bool wifiEnabled: true
        property int toggledTo: -1
        function setWifiEnabled(v) { toggledTo = v ? 1 : 0; wifiEnabled = !!v; }
    }

    QtObject {
        id: mockDisplay
        property bool available: true
        property int currentHz: 120
        property var availableRates: [60, 120]
        property int cycleCount: 0
        function cycleRefreshRate() { cycleCount += 1; }
    }

    QuickSettingsTileGrid {
        id: tileGrid
        y: 100
        visible: false
        width: 320
        networkService: mockNet
        displayModeService: mockDisplay
        tailscaleConnected: true
        showWifiBluetoothExpand: true
        tiles: [
            { id: "wifi", isCustom: false, customName: "" },
            { id: "refreshRate", isCustom: false, customName: "" },
            { id: "windowed", isCustom: false, customName: "" }
        ]
    }

    TestCase {
        name: "QuickSettingsLayout"
        when: windowShown

        function test_default_order_appends_custom_tiles() {
            const res = QuickSettingsLayoutModel.resolveTileOrder([], { vpn: {}, desk: {} }, []);
            compare(res.length, QuickSettingsLayoutModel.DEFAULT_TILES.length + 2);
            compare(res[0].id, "wifi");
            compare(res[0].isCustom, false);
            const last = res[res.length - 1];
            compare(last.isCustom, true);
            compare(last.id, "custom:desk");
            compare(last.customName, "desk");
        }

        function test_desktop_and_tablet_default_tile_sets() {
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("recorder") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("tailscale") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("rotationLock") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("windowed") !== -1);
        }

        function test_configured_order_and_hidden_filter() {
            const res = QuickSettingsLayoutModel.resolveTileOrder(
                ["bluetooth", "custom:vpn", "wifi", "unknownTile", "custom:missing", "wifi"],
                ["vpn"],
                ["wifi"]
            );
            compare(res.length, 2);
            compare(res[0].id, "bluetooth");
            compare(res[0].isCustom, false);
            compare(res[1].id, "custom:vpn");
            compare(res[1].isCustom, true);
            compare(res[1].customName, "vpn");
        }

        function test_hidden_custom_tile_and_labels() {
            const res = QuickSettingsLayoutModel.resolveTileOrder(
                ["wifi", "custom:vpn"],
                ["vpn"],
                ["custom:vpn"]
            );
            compare(res.length, 1);
            compare(res[0].id, "wifi");

            compare(QuickSettingsLayoutModel.tileLabel("wifi"), "Wi-Fi");
            compare(QuickSettingsLayoutModel.tileLabel("custom:vpn"), "vpn");
        }

        function test_pill_slider_preserves_value_binding_during_drag() {
            harness.boundVolume = 0.25;
            harness.lastMovedValue = -1;
            fuzzyCompare(slider.displayValue, 0.25, 0.001);

            mousePress(slider, 195, 22, Qt.LeftButton);
            verify(slider.dragging);
            verify(harness.lastMovedValue > 0.7);
            fuzzyCompare(slider.displayValue, harness.lastMovedValue, 0.001);

            mouseRelease(slider, 195, 22, Qt.LeftButton);
            verify(!slider.dragging);

            // External binding must still work after dragging!
            harness.boundVolume = 0.85;
            fuzzyCompare(slider.value, 0.85, 0.001);
            fuzzyCompare(slider.displayValue, 0.85, 0.001);
        }

        function test_tile_grid_descriptor_map_and_control_center_forwarding() {
            const wifiMeta = tileGrid._tileMeta("wifi");
            compare(wifiMeta.visible, true);
            compare(wifiMeta.title, QuickSettingsLayoutModel.tileLabel("wifi"));
            compare(wifiMeta.subtitle, "HomeNet");
            compare(wifiMeta.checked, true);
            compare(wifiMeta.hasExpand, true);
            wifiMeta.onToggle(false);
            compare(mockNet.toggledTo, 0);

            const hzMeta = tileGrid._tileMeta("refreshRate");
            compare(hzMeta.visible, true);
            compare(hzMeta.title, "120 Hz");
            compare(hzMeta.checked, true);
            hzMeta.onToggle(false);
            compare(mockDisplay.cycleCount, 1);

            const winMeta = tileGrid._tileMeta("windowed");
            compare(winMeta.title, QuickSettingsLayoutModel.tileLabel("windowed"));

            const themeMeta = tileGrid._tileMeta("themeMode");
            compare(themeMeta.visible, false);
            compare(themeMeta.onToggle, null);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("themeMode") === -1);

            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/ControlCenter.qml"), false);
            xhr.send();
            const ccSrc = String(xhr.responseText || "");
            verify(ccSrc.indexOf("sensorService: root.sensorService") !== -1);
            verify(ccSrc.indexOf("convergenceService: root.convergenceService") !== -1);
            verify(ccSrc.indexOf("droidloomService: root.droidloomService") !== -1);
            verify(ccSrc.indexOf("gameModeService: root.gameModeService") !== -1);
            verify(ccSrc.indexOf("QuickSlidersAndMixer {") !== -1);
            verify(ccSrc.indexOf("ConnectivityDrawers {") !== -1);
            verify(ccSrc.indexOf("PeripheralBatteryStrip {") !== -1);
            verify(ccSrc.indexOf("ShadeFooterBar {") !== -1);
            verify(ccSrc.indexOf("readonly property bool nightlightEnabled") === -1);
        }
    }
}
