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
            btn.active = false;
            btn.iconColorOverride = "transparent";
            btn.buttonSize = 36;
            clickSpy.clear();
            wait(10);
        }

        function _srgbLin(c) {
            return c <= 0.03928 ? (c / 12.92) : Math.pow((c + 0.055) / 1.055, 2.4);
        }

        function _contrastRatio(c1, c2) {
            const l1 = 0.2126 * _srgbLin(c1.r) + 0.7152 * _srgbLin(c1.g) + 0.0722 * _srgbLin(c1.b);
            const l2 = 0.2126 * _srgbLin(c2.r) + 0.7152 * _srgbLin(c2.g) + 0.0722 * _srgbLin(c2.b);
            return (Math.max(l1, l2) + 0.05) / (Math.min(l1, l2) + 0.05);
        }

        function _readRelativeFile(relPath) {
            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl(relPath), false);
            xhr.send();
            return String(xhr.responseText || "");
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

        function test_icon_color_override_contrast_dark_and_light() {
            const glyph = findChild(btn, "iconButtonGlyph");
            verify(glyph !== null);

            // Default dark (architectural-mineral): ghost button uses chalkText, override uses inkOnChalk.
            Config.loadConfigObject({ theme: { preset: "architectural-mineral", mode: "dark" } });
            btn.variant = "ghost";
            btn.active = false;
            btn.iconColorOverride = "transparent";
            wait(10);
            compare(btn._iconColor.toString(), Theme.chalkText.toString());
            compare(glyph.color.toString(), Theme.chalkText.toString());

            btn.iconColorOverride = Theme.inkOnChalk;
            wait(10);
            compare(btn._iconColor.toString(), Theme.inkOnChalk.toString());
            compare(glyph.color.toString(), Theme.inkOnChalk.toString());
            verify(_contrastRatio(glyph.color, Theme.chalkSurface) >= 7.0,
                   "Dark selected-row IconButton contrast too low");

            // Light mode (monochrome light): chalkSurface is deep indigo, inkOnChalk is light off-white.
            Config.loadConfigObject({ theme: { preset: "monochrome", mode: "light" } });
            btn.iconColorOverride = Theme.inkOnChalk;
            wait(10);
            compare(btn._iconColor.toString(), Theme.inkOnChalk.toString());
            compare(glyph.color.toString(), Theme.inkOnChalk.toString());
            verify(_contrastRatio(glyph.color, Theme.chalkSurface) >= 7.0,
                   "Light selected-row IconButton contrast too low");

            // Verify Launcher.qml wires iconColorOverride on selected quickAppActionsRow & svcActionsRow buttons.
            const launcherSrc = _readRelativeFile("../../shell/surfaces/Launcher.qml");
            const overrideNeedle = 'iconColorOverride: rowItem.isSelected ? Theme.inkOnChalk : "transparent"';
            const matches = launcherSrc.split(overrideNeedle).length - 1;
            verify(matches >= 4, "Expected at least 4 IconButton iconColorOverride bindings in Launcher.qml, got " + matches);
            verify(launcherSrc.indexOf("color: rowItem.isSelected ? Theme.inkOnChalk : Theme.inkMuted") !== -1,
                   "Expected svcActionsRow scope text to use Theme.inkOnChalk when selected");
        }
    }
}
