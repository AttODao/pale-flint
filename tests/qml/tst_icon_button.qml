import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 300
    height: 300

    IconButton {
        id: btn
        anchors.centerIn: parent
        iconText: "✕"
        variant: "tonal"
        buttonSize: 36
    }

    SignalSpy {
        id: clickSpy
        target: btn
        signalName: "clicked"
    }

    TestCase {
        name: "IconButtonTests"
        when: windowShown

        function init() {
            Config.resetToDefaults();
            Profile.hardwareInputAttached = false;
            btn.variant = "tonal";
            btn.buttonSize = 36;
            clickSpy.clear();
            wait(10);
        }

        function test_tap_handler_emits_clicked_for_all_variants() {
            Config.loadConfigObject({ profile: "tablet" });
            wait(10);
            var variants = ["tonal", "accent", "ghost", "danger"];
            for (var i = 0; i < variants.length; i++) {
                btn.variant = variants[i];
                waitForItemPolished(btn);
                mouseClick(btn);
                compare(clickSpy.count, i + 1, "Variant failed: " + variants[i]);
            }
        }

        function test_respects_min_touch_target() {
            Config.loadConfigObject({ profile: "tablet" });
            btn.buttonSize = 24;
            wait(10);
            compare(btn.implicitWidth, 48);
            compare(btn.implicitHeight, 48);

            Config.loadConfigObject({ profile: "desktop" });
            btn.buttonSize = 24;
            wait(10);
            compare(btn.implicitWidth, 32);
            compare(btn.implicitHeight, 32);
        }

        function test_mineral_variant_colors() {
            btn.variant = "tonal";
            btn.active = false;
            compare(btn._fillColor.toString(), "#25292e");
            btn.variant = "accent";
            compare(btn._fillColor.toString(), "#e6e5e0");
            btn.variant = "tonal";
            btn.active = true;
            compare(btn._fillColor.toString(), "#e6e5e0");
        }
    }
}
