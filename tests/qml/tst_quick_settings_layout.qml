import QtQuick
import QtTest
import "../../shell/core"
import "../../shell/core/QuickSettingsLayoutModel.js" as QuickSettingsLayoutModel
import "../../shell/components"

Item {
    id: harness
    width: 420
    height: 900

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

    QtObject {
        id: mockIdle
        property bool inhibited: false
        function setInhibited(v) { inhibited = !!v; }
    }

    QtObject {
        id: mockPower
        property int powerProfile: 0
        property string powerProfileKey: "saver"
        property bool hasPerformanceProfile: true
        property int cycleCount: 0
        function cyclePowerProfile() {
            cycleCount += 1;
            powerProfile = (powerProfile + 1) % 3;
            powerProfileKey = powerProfile === 0 ? "saver" : (powerProfile === 2 ? "performance" : "balanced");
        }
    }

    QtObject {
        id: mockAudio
        property real volume: 0.6
        property real maxVolume: 1.5
        property bool muted: false
        property real sourceVolume: 0.4
        property bool sourceMuted: false
        property int muteToggles: 0
        property int micMuteToggles: 0
        property var appStreams: []
        property var sinkA: ({ description: "Built-in Speaker" })
        property var sinkB: ({ description: "USB Headphones" })
        property var sourceA: ({ description: "Built-in Mic" })
        property var sourceB: ({ description: "USB Mic" })
        property var defaultSink: sinkA
        property var defaultSource: sourceA
        property var sinks: [sinkA, sinkB]
        property var sources: [sourceA, sourceB]
        function setVolume(v) { volume = v; }
        function toggleMute() { muted = !muted; muteToggles += 1; }
        function toggleMicMute() { sourceMuted = !sourceMuted; micMuteToggles += 1; }
        function setDefaultSink(s) { defaultSink = s; }
        function setDefaultSource(s) { defaultSource = s; }
        function setSourceVolume(v, _show) { sourceVolume = v; }
    }

    QuickSlidersAndMixer {
        id: slidersMixer
        y: 260
        width: 360
        visible: true
        audioService: mockAudio
        mixerExpanded: true
        showAudioDetailsLink: true
    }

    SignalSpy {
        id: audioSubViewSpy
        target: slidersMixer
        signalName: "audioSubViewRequested"
    }

    QuickSettingsTileGrid {
        id: tileGrid
        y: 100
        visible: false
        width: 320
        networkService: mockNet
        displayModeService: mockDisplay
        idleService: mockIdle
        powerService: mockPower
        tailscaleConnected: true
        showWifiBluetoothExpand: true
        tiles: [
            { id: "wifi", isCustom: false, customName: "" },
            { id: "refreshRate", isCustom: false, customName: "" },
            { id: "windowed", isCustom: false, customName: "" },
            { id: "caffeine", isCustom: false, customName: "" },
            { id: "powerProfile", isCustom: false, customName: "" }
        ]
    }

    TestCase {
        name: "QuickSettingsLayout"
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
            mockIdle.inhibited = false;
            mockPower.powerProfile = 0;
            mockPower.powerProfileKey = "saver";
            mockPower.cycleCount = 0;
            mockAudio.volume = 0.6;
            mockAudio.maxVolume = 1.5;
            mockAudio.muted = false;
            mockAudio.sourceVolume = 0.4;
            mockAudio.sourceMuted = false;
            mockAudio.muteToggles = 0;
            mockAudio.micMuteToggles = 0;
            mockAudio.defaultSink = mockAudio.sinkA;
            mockAudio.defaultSource = mockAudio.sourceA;
            audioSubViewSpy.clear();
        }

        function test_default_order_appends_custom_tiles() {
            const res = QuickSettingsLayoutModel.resolveTileOrder([], { vpn: {}, desk: {} }, []);
            compare(res.length, QuickSettingsLayoutModel.DEFAULT_TILES.length + 2);
            compare(res[0].id, "wifi");
            compare(res[0].isCustom, false);
            const last = res[res.length - 1];
            compare(last.isCustom, true);
            compare(last.id, "custom:desk");
            compare(last.customName, "desk");

            const deskRes = QuickSettingsLayoutModel.resolveTileOrder(
                [],
                { vpn: {} },
                ["recorder"],
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            verify(deskRes.some(function(x) { return x.id === "custom:vpn"; }));
            verify(!deskRes.some(function(x) { return x.id === "recorder"; }));
        }

        function test_desktop_and_tablet_default_tile_sets() {
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("recorder") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("tailscale") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("dnd") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("caffeine") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("powerProfile") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("themeMode") === -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("rotationLock") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("windowed") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("caffeine") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("recorder") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("android") !== -1);
            verify(QuickSettingsLayoutModel.DEFAULT_TABLET_TILES.indexOf("themeMode") === -1);
            verify(QuickSettingsLayoutModel.KNOWN_BUILTINS.indexOf("dnd") !== -1);
            verify(QuickSettingsLayoutModel.KNOWN_BUILTINS.indexOf("caffeine") !== -1);
            verify(QuickSettingsLayoutModel.KNOWN_BUILTINS.indexOf("powerProfile") !== -1);
            verify(QuickSettingsLayoutModel.KNOWN_BUILTINS.indexOf("android") !== -1);
            verify(QuickSettingsLayoutModel.KNOWN_BUILTINS.indexOf("themeMode") === -1);
            compare(QuickSettingsLayoutModel.tileLabel("android"), "Android");
        }

        function test_configured_order_hidden_and_legacy_theme_mode_ignored() {
            const res = QuickSettingsLayoutModel.resolveTileOrder(
                ["bluetooth", "themeMode", "custom:vpn", "wifi", "unknownTile", "custom:missing", "wifi", "caffeine"],
                ["vpn"],
                ["wifi"]
            );
            compare(res.length, 3);
            compare(res[0].id, "bluetooth");
            compare(res[0].isCustom, false);
            compare(res[1].id, "custom:vpn");
            compare(res[1].isCustom, true);
            compare(res[1].customName, "vpn");
            compare(res[2].id, "caffeine");
            compare(res[2].isCustom, false);
        }

        function test_ipados_slot_resolution_and_helpers() {
            const defaultResolved = QuickSettingsLayoutModel.resolveTileOrder(
                [],
                { vpn: {} },
                [],
                QuickSettingsLayoutModel.DEFAULT_TABLET_TILES
            );
            const defSlots = QuickSettingsLayoutModel.resolveIpadosSlots(defaultResolved, true);
            compare(defSlots.slot2.id, "recorder");
            verify(!defSlots.stripTiles.some(function(x) { return x.id === "recorder"; }));
            verify(!defSlots.stripTiles.some(function(x) { return x.id === "wifi"; }));
            verify(defSlots.stripTiles.some(function(x) { return x.id === "custom:vpn"; }));

            const customResolved = QuickSettingsLayoutModel.resolveTileOrder(
                ["wifi", "bluetooth", "caffeine", "powerProfile", "extraDim"],
                {},
                []
            );
            const custSlots = QuickSettingsLayoutModel.resolveIpadosSlots(customResolved, false);
            compare(custSlots.slot2.id, "caffeine");
            compare(custSlots.stripTiles.length, 2);
            compare(custSlots.stripTiles[0].id, "powerProfile");
            compare(custSlots.stripTiles[1].id, "extraDim");

            compare(QuickSettingsLayoutModel.settingsPageForTile("wifi"), "network");
            compare(QuickSettingsLayoutModel.settingsPageForTile("nightlight"), "display");
            compare(QuickSettingsLayoutModel.settingsPageForTile("dnd"), "audio");
            compare(QuickSettingsLayoutModel.settingsPageForTile("windowed"), "tablet");
            compare(QuickSettingsLayoutModel.settingsPageForTile("caffeine"), "system");
            compare(QuickSettingsLayoutModel.settingsPageForTile("powerProfile"), "system");
            compare(QuickSettingsLayoutModel.settingsPageForTile("custom:vpn"), "");
            compare(QuickSettingsLayoutModel.settingsPageForSubView("audio"), "audio");
            compare(QuickSettingsLayoutModel.settingsPageForSubView("tailscale"), "network");
            compare(QuickSettingsLayoutModel.powerProfileLabelJa("saver"), "省電力");
            compare(QuickSettingsLayoutModel.powerProfileLabelJa("balanced"), "バランス");
            compare(QuickSettingsLayoutModel.powerProfileLabelJa("performance"), "高性能");
            compare(QuickSettingsLayoutModel.formatDurationJa(0), "");
            compare(QuickSettingsLayoutModel.formatDurationJa(2700), "45分");
            compare(QuickSettingsLayoutModel.formatDurationJa(8100), "2時間15分");
            compare(QuickSettingsLayoutModel.networkSubtitleJa("Disconnected"), "未接続");
            compare(QuickSettingsLayoutModel.bluetoothSubtitleJa("2 connected"), "2件接続");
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
            compare(QuickSettingsLayoutModel.tileLabel("caffeine"), "スリープ抑止");
            compare(QuickSettingsLayoutModel.tileLabel("powerProfile"), "電源プロファイル");
            compare(QuickSettingsLayoutModel.tileLabel("custom:vpn"), "vpn");
            verify(QuickSettingsLayoutModel.tileIcon("wifi").length > 0);
            verify(QuickSettingsLayoutModel.tileIcon("custom:vpn").length > 0);
        }

        function test_reorder_and_toggle_tile_visibility_helpers() {
            const movedDown = QuickSettingsLayoutModel.moveTile(["wifi", "bluetooth", "dnd"], 0, 1);
            compare(movedDown, ["bluetooth", "wifi", "dnd"]);

            const movedUp = QuickSettingsLayoutModel.moveTile(["wifi", "bluetooth", "dnd"], 2, -1);
            compare(movedUp, ["wifi", "dnd", "bluetooth"]);

            // Out-of-bounds moves are clamped/no-op without mutating input
            const src = ["wifi", "bluetooth"];
            const clampUp = QuickSettingsLayoutModel.moveTile(src, 0, -1);
            compare(clampUp, ["wifi", "bluetooth"]);
            compare(src, ["wifi", "bluetooth"]);
            const clampDown = QuickSettingsLayoutModel.moveTile(src, 1, 1);
            compare(clampDown, ["wifi", "bluetooth"]);
            const invalidIdx = QuickSettingsLayoutModel.moveTile(src, 9, -1);
            compare(invalidIdx, ["wifi", "bluetooth"]);

            // Active/hidden pool split with custom tiles and zero themeMode
            const active = QuickSettingsLayoutModel.effectiveActiveTileIds(
                ["wifi", "bluetooth", "themeMode"],
                { vpn: {} },
                ["dnd"],
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(active, ["wifi", "bluetooth"]);

            const hidden = QuickSettingsLayoutModel.hiddenTileIds(
                ["wifi", "bluetooth"],
                { vpn: {} },
                ["dnd"],
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            verify(hidden.indexOf("wifi") === -1);
            verify(hidden.indexOf("bluetooth") === -1);
            verify(hidden.indexOf("dnd") !== -1);
            verify(hidden.indexOf("caffeine") !== -1);
            verify(hidden.indexOf("custom:vpn") !== -1);
            verify(hidden.indexOf("themeMode") === -1);

            // Hide removes from active and adds to hidden
            const hideRes = QuickSettingsLayoutModel.toggleTileVisibility(
                ["wifi", "bluetooth", "dnd"],
                [],
                "bluetooth",
                false,
                { vpn: {} },
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(hideRes.tiles, ["wifi", "dnd"]);
            compare(hideRes.hiddenTiles, ["bluetooth"]);

            // Show removes from hidden and appends to active
            const showRes = QuickSettingsLayoutModel.toggleTileVisibility(
                hideRes.tiles,
                hideRes.hiddenTiles,
                "bluetooth",
                true,
                { vpn: {} },
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(showRes.tiles, ["wifi", "dnd", "bluetooth"]);
            compare(showRes.hiddenTiles, []);

            // Cannot hide the last remaining active tile
            const guardRes = QuickSettingsLayoutModel.toggleTileVisibility(
                ["wifi"],
                ["bluetooth"],
                "wifi",
                false,
                {},
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(guardRes.tiles, ["wifi"]);
            compare(guardRes.hiddenTiles, ["bluetooth"]);

            // Legacy themeMode cannot be toggled into active or hidden lists
            const themeRes = QuickSettingsLayoutModel.toggleTileVisibility(
                ["wifi", "bluetooth"],
                [],
                "themeMode",
                true,
                {},
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(themeRes.tiles, ["wifi", "bluetooth"]);
            compare(themeRes.hiddenTiles, []);

            // Custom tile toggle round-trip
            const customHide = QuickSettingsLayoutModel.toggleTileVisibility(
                ["wifi", "custom:vpn"],
                [],
                "custom:vpn",
                false,
                { vpn: {} },
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(customHide.tiles, ["wifi"]);
            compare(customHide.hiddenTiles, ["custom:vpn"]);

            const customShow = QuickSettingsLayoutModel.toggleTileVisibility(
                customHide.tiles,
                customHide.hiddenTiles,
                "custom:vpn",
                true,
                { vpn: {} },
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            compare(customShow.tiles, ["wifi", "custom:vpn"]);
            compare(customShow.hiddenTiles, []);

            // Default (empty configured list) expands defaults when hiding a tile
            const fromDefault = QuickSettingsLayoutModel.toggleTileVisibility(
                [],
                [],
                "wifi",
                false,
                {},
                QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES
            );
            verify(fromDefault.tiles.indexOf("wifi") === -1);
            compare(fromDefault.tiles.length, QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.length - 1);
            compare(fromDefault.hiddenTiles, ["wifi"]);
        }

        function test_quick_sliders_mute_overdrive_and_devices() {
            wait(10);
            waitForItemPolished(slidersMixer);

            const masterSlider = _findByObjectName(slidersMixer, "masterVolumeSlider");
            const muteIcon = _findByObjectName(slidersMixer, "masterMuteIconBtn");
            const muteReadout = _findByObjectName(slidersMixer, "masterMuteReadout");
            const detailsBtn = _findByObjectName(slidersMixer, "audioDetailsLinkBtn");
            const sinkRow1 = _findByObjectName(slidersMixer, "audioSinkRow_1");
            const micMute = _findByObjectName(slidersMixer, "micMuteBtn");
            const sourceRow1 = _findByObjectName(slidersMixer, "audioSourceRow_1");

            verify(masterSlider !== null);
            verify(muteIcon !== null);
            verify(muteReadout !== null);
            verify(detailsBtn !== null);
            verify(sinkRow1 !== null);
            verify(micMute !== null);
            verify(sourceRow1 !== null);

            fuzzyCompare(masterSlider.to, 1.5, 0.001);
            fuzzyCompare(masterSlider.markerRatio, 1.0 / 1.5, 0.001);

            mouseClick(muteIcon);
            compare(mockAudio.muted, true);
            fuzzyCompare(mockAudio.volume, 0.6, 0.001);

            // PF-11: masterMuteReadout is now a pure static readout (mute lives on masterMuteIconBtn).
            mouseClick(muteReadout);
            compare(mockAudio.muted, true);
            compare(mockAudio.muteToggles, 1);

            mouseClick(sinkRow1);
            compare(mockAudio.defaultSink, mockAudio.sinkB);

            mouseClick(micMute);
            compare(mockAudio.sourceMuted, true);
            compare(mockAudio.micMuteToggles, 1);

            mouseClick(sourceRow1);
            compare(mockAudio.defaultSource, mockAudio.sourceB);

            mouseClick(detailsBtn);
            compare(audioSubViewSpy.count, 1);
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

            const cafMeta = tileGrid._tileMeta("caffeine");
            compare(cafMeta.visible, true);
            compare(cafMeta.title, "スリープ抑止");
            compare(cafMeta.checked, false);
            cafMeta.onToggle(true);
            compare(mockIdle.inhibited, true);
            compare(tileGrid._tileMeta("caffeine").subtitle, "スリープ抑止中");

            const pp0 = tileGrid._tileMeta("powerProfile");
            compare(pp0.visible, true);
            compare(pp0.stateSteps, 3);
            compare(pp0.stateIndex, 0);
            compare(pp0.checked, false);
            verify(pp0.subtitle.indexOf("省電力") === 0);
            pp0.onToggle(true);
            compare(mockPower.cycleCount, 1);
            const pp1 = tileGrid._tileMeta("powerProfile");
            compare(pp1.stateIndex, 1);
            compare(pp1.checked, false);
            verify(pp1.subtitle.indexOf("バランス") === 0);
            pp1.onToggle(true);
            const pp2 = tileGrid._tileMeta("powerProfile");
            compare(pp2.stateIndex, 2);
            compare(pp2.checked, true);
            verify(pp2.subtitle.indexOf("高性能") === 0);

            const winMeta = tileGrid._tileMeta("windowed");
            compare(winMeta.title, QuickSettingsLayoutModel.tileLabel("windowed"));

            const themeMeta = tileGrid._tileMeta("themeMode");
            compare(themeMeta.onToggle, null);
            verify(QuickSettingsLayoutModel.DEFAULT_DESKTOP_TILES.indexOf("themeMode") === -1);

            const xhr = new XMLHttpRequest();
            xhr.open("GET", Qt.resolvedUrl("../../shell/surfaces/ControlCenter.qml"), false);
            xhr.send();
            const ccSrc = String(xhr.responseText || "");
            verify(ccSrc.indexOf("sensorService: root.sensorService") !== -1);
            verify(ccSrc.indexOf("convergenceService: root.convergenceService") !== -1);
            verify(ccSrc.indexOf("droidloomService: root.droidloomService") !== -1
                   || ccSrc.indexOf("androidService: root.androidService") !== -1);
            verify(ccSrc.indexOf("gameModeService: root.gameModeService") !== -1);
            verify(ccSrc.indexOf("property var sysmonService: null") !== -1);
            verify(ccSrc.indexOf("property var attosJobsService: null") !== -1);
            verify(ccSrc.indexOf("property var idleService: null") !== -1);
            verify(ccSrc.indexOf("property var mprisService: null") !== -1);
            verify(ccSrc.indexOf("QuickSlidersAndMixer {") !== -1);
            verify(ccSrc.indexOf("ConnectivitySubView {") !== -1);
            verify(ccSrc.indexOf("ConnectivityDrawers {") === -1);
            verify(ccSrc.indexOf("ccSystemTelemetry") !== -1);
            verify(ccSrc.indexOf("ccPowerProfileRow") !== -1);
            verify(ccSrc.indexOf("ccMprisCard") !== -1);
            verify(ccSrc.indexOf("ccAttosJobsSummary") !== -1);
            verify(ccSrc.indexOf("AUDIO OUTPUT") === -1);
            verify(ccSrc.indexOf("PeripheralBatteryStrip {") !== -1);
            verify(ccSrc.indexOf("ShadeFooterBar {") !== -1);
            verify(ccSrc.indexOf("Qt.Key_1") !== -1 && ccSrc.indexOf("Qt.Key_2") !== -1 && ccSrc.indexOf("Qt.Key_3") !== -1);
            verify(ccSrc.indexOf("readonly property bool nightlightEnabled") === -1);
        }
    }
}
