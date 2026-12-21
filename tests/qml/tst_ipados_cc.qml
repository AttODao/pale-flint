import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../shell/components"

Item {
    id: root
    width: 600
    height: 600

    QtObject {
        id: mockAudio
        property real volume: 0.45
        property bool muted: false
        property var appStreams: []
        property real lastVolume: -1
        function setVolume(v) { lastVolume = v; volume = v; }
    }

    QtObject {
        id: mockBrightness
        property real brightness: 0.65
        property real lastBrightness: -1
        function setBrightness(v) { lastBrightness = v; brightness = v; }
    }

    QtObject {
        id: mockNetwork
        property bool wifiEnabled: true
        property string iconText: "󰤨"
        property int toggleCount: 0
        function setWifiEnabled(next) { wifiEnabled = next; toggleCount += 1; }
    }

    QtObject {
        id: mockBt
        property bool enabled: false
        property string iconText: "󰂯"
        property int toggleCount: 0
        function setEnabled(next) { enabled = next; toggleCount += 1; }
    }

    QtObject {
        id: mockNotif
        property bool dnd: false
        function setDnd(next) { dnd = next; }
    }

    QtObject {
        id: mockMpris
        property bool hasPlayer: true
        property bool isPlaying: false
        property string identity: "Player"
        property string trackTitle: "Track"
        property string trackArtist: "Artist"
        property string trackAlbum: ""
        property string trackArtUrl: ""
        property int prevCount: 0
        property int toggleCount: 0
        property int nextCount: 0
        function previous() { prevCount += 1; }
        function togglePlaying() { toggleCount += 1; isPlaying = !isPlaying; }
        function next() { nextCount += 1; }
    }

    QtObject {
        id: mockSensor
        property bool rotationLocked: false
        function setRotationLocked(next) { rotationLocked = next; }
    }

    QtObject {
        id: mockGameMode
        property bool active: false
        function toggle() { active = !active; }
    }

    QtObject {
        id: mockExtraDim
        property bool dimEnabled: false
        function toggle() { dimEnabled = !dimEnabled; }
    }

    QtObject {
        id: mockDisplayMode
        property bool available: true
        property var availableRates: [60, 120]
        property int currentHz: 60
        function cycleRefreshRate() { currentHz = (currentHz === 60) ? 120 : 60; }
    }

    QtObject {
        id: mockChargeLimit
        property bool supported: true
        property bool enabled: false
        function toggle() { enabled = !enabled; }
    }

    VerticalPillSlider {
        id: slider
        x: 20
        y: 20
        width: 68
        height: 152
        iconText: "󰃠"
        value: 0.5
    }

    SignalSpy {
        id: sliderMovedSpy
        target: slider
        signalName: "moved"
    }

    IpadosControlCenterGrid {
        id: ccGrid
        x: 120
        y: 20
        width: 392
        audioService: mockAudio
        brightnessService: mockBrightness
        networkService: mockNetwork
        bluetoothService: mockBt
        notificationService: mockNotif
        mprisService: mockMpris
        sensorService: mockSensor
        gameModeService: mockGameMode
        extraDimOverlay: mockExtraDim
        displayModeService: mockDisplayMode
        chargeLimitService: mockChargeLimit
    }

    SignalSpy {
        id: expandDrawerSpy
        target: ccGrid
        signalName: "expandDrawerRequested"
    }

    SignalSpy {
        id: tailscaleSpy
        target: ccGrid
        signalName: "tailscaleRequested"
    }

    SignalSpy {
        id: mixerSpy
        target: ccGrid
        signalName: "mixerToggleRequested"
    }

    TestCase {
        name: "IpadosControlCenter"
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
            Config.loadConfigObject({
                profile: "tablet",
                theme: { reducedMotion: true }
            });
            Profile.hardwareInputAttached = false;
            slider.from = 0.0;
            slider.to = 1.0;
            slider.value = 0.5;
            slider.dragging = false;
            slider.overshootPx = 0.0;
            sliderMovedSpy.clear();
            expandDrawerSpy.clear();
            tailscaleSpy.clear();
            mixerSpy.clear();
            mockNetwork.wifiEnabled = true;
            mockBt.enabled = false;
            mockNotif.dnd = false;
            mockMpris.prevCount = 0;
            mockMpris.toggleCount = 0;
            mockMpris.nextCount = 0;
            mockSensor.rotationLocked = false;
            mockGameMode.active = false;
            mockExtraDim.dimEnabled = false;
            mockDisplayMode.currentHz = 60;
            mockChargeLimit.enabled = false;
        }

        function test_layout_resolution_and_default_config() {
            compare(Config.quickSettings.layout, "auto");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("auto", true), "ipados");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("auto", false), "material");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("", true), "ipados");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("", false), "material");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("ipados", false), "ipados");
            compare(QuickSettingsLayoutModel.resolveLayoutMode("material", true), "material");
        }

        function test_vertical_pill_slider_value_clamping_and_overshoot() {
            compare(slider.implicitWidth, 68);
            compare(slider.implicitHeight, 152);
            compare(slider.maxOvershootPx, 6);

            slider.value = 1.5;
            compare(slider.normalizedValue, 1.0);
            slider.value = -0.3;
            compare(slider.normalizedValue, 0.0);
            slider.value = 0.25;
            compare(slider.normalizedValue, 0.25);

            // Drag near top -> close to 1.0.
            mousePress(slider, 34, 76);
            mouseMove(slider, 34, 0);
            verify(slider.dragValue >= 0.99);
            verify(sliderMovedSpy.count >= 1);

            // Over-drag above top clamps value to 1.0 and applies positive overshoot <= 6.
            mouseMove(slider, 34, -80);
            compare(slider.dragValue, 1.0);
            verify(slider.overshootPx > 0 && slider.overshootPx <= 6);

            // Over-drag below bottom clamps value to 0.0 and applies negative overshoot >= -6.
            mouseMove(slider, 34, 240);
            compare(slider.dragValue, 0.0);
            verify(slider.overshootPx < 0 && slider.overshootPx >= -6);

            mouseRelease(slider, 34, 240);
            compare(slider.dragging, false);
            compare(slider.overshootPx, 0);
        }

        function test_ipados_modules_and_single_screen_fit() {
            wait(10);
            waitForItemPolished(ccGrid);
            verify(ccGrid.implicitHeight <= 420, "IpadosControlCenterGrid should fit compactly without scrolling: " + ccGrid.implicitHeight);

            const requiredNames = [
                "ipadosConnModule",
                "ipadosWifiBtn",
                "ipadosWifiExpandBtn",
                "ipadosBtBtn",
                "ipadosBtExpandBtn",
                "ipadosTailscaleBtn",
                "ipadosDndBtn",
                "ipadosMediaCard",
                "ipadosMediaPrev",
                "ipadosMediaPlayPause",
                "ipadosMediaNext",
                "ipadosRotationLockTile",
                "ipadosNightlightTile",
                "ipadosThemeModeTile",
                "ipadosWindowedTile",
                "ipadosBrightnessSlider",
                "ipadosVolumeSlider",
                "ipadosMixerToggleBtn",
                "ipadosTileStrip",
                "ipadosStripGameMode",
                "ipadosStripExtraDim",
                "ipadosStripQuickNote",
                "ipadosStripDroidloom",
                "ipadosStripClipboard",
                "ipadosStripRefreshRate",
                "ipadosStripChargeLimit"
            ];
            for (let i = 0; i < requiredNames.length; i++) {
                verify(_findByObjectName(ccGrid, requiredNames[i]) !== null, "Missing " + requiredNames[i]);
            }

            // Connectivity toggles & drawer expand signals.
            mouseClick(_findByObjectName(ccGrid, "ipadosWifiBtn"));
            compare(mockNetwork.wifiEnabled, false);
            mouseClick(_findByObjectName(ccGrid, "ipadosWifiExpandBtn"));
            compare(expandDrawerSpy.count, 1);
            compare(expandDrawerSpy.signalArguments[0][0], "wifi");

            mouseClick(_findByObjectName(ccGrid, "ipadosBtBtn"));
            compare(mockBt.enabled, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosBtExpandBtn"));
            compare(expandDrawerSpy.count, 2);
            compare(expandDrawerSpy.signalArguments[1][0], "bluetooth");

            mouseClick(_findByObjectName(ccGrid, "ipadosTailscaleBtn"));
            compare(tailscaleSpy.count, 1);

            mouseClick(_findByObjectName(ccGrid, "ipadosDndBtn"));
            compare(mockNotif.dnd, true);

            // Media controls.
            mouseClick(_findByObjectName(ccGrid, "ipadosMediaPrev"));
            mouseClick(_findByObjectName(ccGrid, "ipadosMediaPlayPause"));
            mouseClick(_findByObjectName(ccGrid, "ipadosMediaNext"));
            compare(mockMpris.prevCount, 1);
            compare(mockMpris.toggleCount, 1);
            compare(mockMpris.nextCount, 1);

            // Quick tiles + mixer toggle + strip actions.
            mouseClick(_findByObjectName(ccGrid, "ipadosRotationLockTile"));
            compare(mockSensor.rotationLocked, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosMixerToggleBtn"));
            compare(mixerSpy.count, 1);
            mouseClick(_findByObjectName(ccGrid, "ipadosStripGameMode"));
            compare(mockGameMode.active, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosStripExtraDim"));
            compare(mockExtraDim.dimEnabled, true);
            mouseClick(_findByObjectName(ccGrid, "ipadosStripRefreshRate"));
            compare(mockDisplayMode.currentHz, 120);
            mouseClick(_findByObjectName(ccGrid, "ipadosStripChargeLimit"));
            compare(mockChargeLimit.enabled, true);

            // Dark-only mineral indicator must not toggle Theme.mode.
            const prevMode = Theme.mode;
            mouseClick(_findByObjectName(ccGrid, "ipadosThemeModeTile"));
            compare(Theme.mode, prevMode);
            compare(Theme.isDark, true);
        }
    }
}
