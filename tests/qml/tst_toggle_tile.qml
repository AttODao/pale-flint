import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/components"

Item {
    id: root
    width: 320
    height: 160

    ToggleTile {
        id: tile
        anchors.centerIn: parent
        width: 220
        title: "Wi-Fi"
        subtitle: "Home"
        iconText: "󰤨"
        checked: false
        hasExpand: true
    }

    SignalSpy {
        id: toggledSpy
        target: tile
        signalName: "toggled"
    }

    SignalSpy {
        id: expandSpy
        target: tile
        signalName: "expandClicked"
    }

    SignalSpy {
        id: longPressSpy
        target: tile
        signalName: "longPressed"
    }

    TestCase {
        name: "ToggleTileTests"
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
            tile.checked = false;
            tile.autoToggle = true;
            tile.hasExpand = true;
            tile.stateSteps = 0;
            tile.stateIndex = -1;
            tile.focusHighlight = false;
            toggledSpy.clear();
            expandSpy.clear();
            longPressSpy.clear();
            wait(10);
            waitForItemPolished(tile);
        }

        function test_main_tap_toggles_without_expanding() {
            const mainArea = _findByObjectName(tile, "toggleTileMain");
            verify(mainArea !== null);

            mouseClick(mainArea);
            wait(10);
            compare(tile.checked, true);
            compare(toggledSpy.count, 1);
            compare(toggledSpy.signalArguments[0][0], true);
            compare(expandSpy.count, 0);

            mouseClick(mainArea);
            wait(10);
            compare(tile.checked, false);
            compare(toggledSpy.count, 2);
            compare(toggledSpy.signalArguments[1][0], false);
            compare(expandSpy.count, 0);
        }

        function test_expand_tap_emits_expand_without_toggling_and_tablet_width() {
            const expandArea = _findByObjectName(tile, "toggleTileExpand");
            verify(expandArea !== null);
            compare(expandArea.width, 48);

            mouseClick(expandArea);
            wait(10);
            compare(expandSpy.count, 1);
            compare(toggledSpy.count, 0);
            compare(tile.checked, false);
        }

        function test_controlled_mode_does_not_mutate_checked() {
            const mainArea = _findByObjectName(tile, "toggleTileMain");
            verify(mainArea !== null);

            tile.autoToggle = false;
            tile.checked = false;

            mouseClick(mainArea);
            wait(10);
            compare(tile.checked, false);
            compare(toggledSpy.count, 1);
            compare(toggledSpy.signalArguments[0][0], true);
        }

        function test_mineral_inlay_colors() {
            tile.checked = false;
            compare(tile._fillColor.toString(), "#25292e");
            tile.checked = true;
            compare(tile._fillColor.toString(), "#e6e5e0");
        }

        function test_long_press_emits_signal_and_multistate_bars() {
            const mainArea = _findByObjectName(tile, "toggleTileMain");
            const bars = _findByObjectName(tile, "toggleTileStateBars");
            verify(mainArea !== null);
            verify(bars !== null);
            compare(bars.visible, false);

            tile.stateSteps = 3;
            tile.stateIndex = 1;
            wait(10);
            compare(bars.visible, true);

            tile.focusHighlight = true;
            compare(tile._showFocusRing, true);

            mousePress(mainArea);
            tryVerify(function() { return longPressSpy.count === 1; }, 1500);
            mouseRelease(mainArea);
            wait(10);
            compare(longPressSpy.count, 1);
            compare(toggledSpy.count, 0);
        }
    }
}
