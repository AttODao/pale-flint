import QtQuick
import QtTest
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
    }
}
