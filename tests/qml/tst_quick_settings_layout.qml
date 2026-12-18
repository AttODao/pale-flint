import QtQuick
import QtTest
import "../../shell/core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel

TestCase {
    name: "QuickSettingsLayout"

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
}
